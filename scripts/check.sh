#!/usr/bin/env bash
# check.sh: the non-cloud definition of done for a ScholarChain checkout. Owner: infra-engineer
# (author). Runners: any agent, no permission prompt, no environment argument (docs/agents.md
# section 7). It needs no AWS credentials and makes no AWS call. Network use is limited to what sbt
# and terraform init fetch when their local caches are empty (a clean machine).
#
# Usage: scripts/check.sh [--skip-sbt] [--skip-terraform] [--help]
#   --skip-sbt        do not run `sbt check` (prints a SKIPPED marker; RESULT becomes INCOMPLETE)
#   --skip-terraform  do not run the Terraform gates (prints SKIPPED markers; RESULT becomes INCOMPLETE)
#
# Gates (greppable markers "[check] STEP n BEGIN|OK|FAIL|SKIPPED: ..."). Every gate runs even when an
# earlier one failed, so one run reports every failure:
#   0 preflight: repository root, Git revision and tree state, required tools
#   1 bash .claude/hooks/validate-agent-files.sh (agent constitution, hooks, settings, MCP posture)
#   2 JSON validity of .claude/settings.json and .mcp.json
#   3 bash -n on .claude/hooks/*.sh, scripts/*.sh, datasets/scripts/*.sh
#   3b bash -n and offline unit tests of scripts/lib/pipeline-gates.sh (run-bounded-pipeline.sh gates:
#     clean tree, jar revision, profile, input-set manifest) in temporary Git repositories under the
#     run's temporary directory (plan 8 adds the Spark runtime gates)
#   3c static infrastructure assertions (plan 8): create_before_destroy on the NAT data route table and
#     route (terraform test cannot see lifecycle), and the EMR Spark bootstrap script (bash -n, refusal
#     of bad arguments before any AWS call, SHA-512 and Scala 2.13 checks present)
#   4 bash datasets/scripts/validate-datasets.sh (manifest, schemas, sample checksums)
#   5 terraform fmt -check -recursive infra/terraform
#   6 terraform validate infra/terraform/bootstrap   (init -backend=false, temporary TF_DATA_DIR)
#   7 terraform validate infra/terraform/envs/dev    (init -backend=false, temporary TF_DATA_DIR)
#     Steps 6 and 7 then run `terraform test` when the root has tests/*.tftest.hcl (plan and
#     mocked-apply runs against a mock_provider, so still no credentials and no AWS call).
#   8 sbt -batch check (build.sbt alias: scalafmt checks, compile, Test/compile, every aggregated test
#     task including the AWS-free contract tests in tests/contracts, then markTestRun)
#   9 the Git working tree is unchanged during the run: a read-only content fingerprint (status, the
#     diff of tracked files against HEAD, and SHA-256 of untracked non-ignored files) taken at step 0
#     must equal the one taken at the end. It cannot tell this run's writes from a concurrent writer's.
#
# Terraform isolation: steps 6 and 7 never touch the S3 backend, never read backend.hcl, *.tfvars, or
# state, and never write the roots' real .terraform/ directories. Each root is initialized with
# -backend=false -lockfile=readonly into a temporary TF_DATA_DIR that is deleted on exit. When the
# root already has a provider cache (.terraform/providers, written by an earlier init), it is used
# read-only as -plugin-dir so no download happens; otherwise the providers pinned by the committed
# .terraform.lock.hcl are downloaded from the registry into the temporary directory.
#
# Exit status: 0 every gate passed; 1 at least one gate failed; 2 usage error; 3 no gate failed but
# at least one was skipped (INCOMPLETE is not the definition of done).
#
# Required environment variables: none. Optional (positive integers, seconds):
#   SCHOLARCHAIN_CHECK_SBT_TIMEOUT_SECONDS (default 3600, max 7200)
#   SCHOLARCHAIN_CHECK_TF_TIMEOUT_SECONDS  (per terraform command, default 600, max 1800)

set -Eeuo pipefail
IFS=$'\n\t'

readonly SCRIPT_NAME="check"
readonly DEFAULT_SBT_TIMEOUT_SECONDS=3600
readonly MAX_SBT_TIMEOUT_SECONDS=7200
readonly DEFAULT_TF_TIMEOUT_SECONDS=600
readonly MAX_TF_TIMEOUT_SECONDS=1800
readonly SHORT_TIMEOUT_SECONDS=300
readonly KILL_GRACE_SECONDS=30
readonly TF_ROOTS=("infra/terraform/bootstrap" "infra/terraform/envs/dev")

marker() { printf '[%s] %s\n' "$SCRIPT_NAME" "$*"; }
step_begin() { marker "STEP $1 BEGIN: $2"; }
usage() {
  printf 'usage: scripts/check.sh [--skip-sbt] [--skip-terraform] [--help]\n'
}
die_usage() {
  usage >&2
  printf '[%s] FAIL: %s\n' "$SCRIPT_NAME" "$*" >&2
  exit 2
}
on_error() {
  printf '[%s] FAIL: unexpected error at line %s (exit %s)\n' "$SCRIPT_NAME" "$1" "$2" >&2
}
trap 'on_error "$LINENO" "$?"' ERR

WORK_DIR=""
cleanup_work_dir() {
  if [[ -n "$WORK_DIR" && -d "$WORK_DIR" ]]; then rm -rf -- "$WORK_DIR"; fi
}
trap cleanup_work_dir EXIT

# ---- Arguments ----------------------------------------------------------------------------------------

SKIP_SBT=0
SKIP_TF=0
while (($# > 0)); do
  case "$1" in
    --skip-sbt) SKIP_SBT=1 ;;
    --skip-terraform) SKIP_TF=1 ;;
    -h | --help)
      usage
      exit 0
      ;;
    *) die_usage "unknown argument: $1 (check.sh takes no environment argument)" ;;
  esac
  shift
done

bounded_int() {
  # bounded_int <name> <value> <max>: positive integer no larger than max.
  [[ "$2" =~ ^[1-9][0-9]*$ ]] && (($2 <= $3)) || die_usage "$1 must be an integer in 1..$3 (got '$2')"
}
SBT_TIMEOUT_SECONDS="${SCHOLARCHAIN_CHECK_SBT_TIMEOUT_SECONDS:-$DEFAULT_SBT_TIMEOUT_SECONDS}"
TF_TIMEOUT_SECONDS="${SCHOLARCHAIN_CHECK_TF_TIMEOUT_SECONDS:-$DEFAULT_TF_TIMEOUT_SECONDS}"
bounded_int SCHOLARCHAIN_CHECK_SBT_TIMEOUT_SECONDS "$SBT_TIMEOUT_SECONDS" "$MAX_SBT_TIMEOUT_SECONDS"
bounded_int SCHOLARCHAIN_CHECK_TF_TIMEOUT_SECONDS "$TF_TIMEOUT_SECONDS" "$MAX_TF_TIMEOUT_SECONDS"

# ---- Gate bookkeeping ---------------------------------------------------------------------------------

declare -a STEP_IDS=()
declare -A STEP_STATUS=()
declare -A STEP_DESC=()
FAILED_STEPS=""
SKIPPED_STEPS=""

record() {
  # record <n> <OK|FAIL|SKIPPED> <desc> [reason]
  local n="$1" status="$2" desc="$3" reason="${4:-}"
  STEP_IDS+=("$n")
  STEP_STATUS[$n]="$status"
  STEP_DESC[$n]="$desc"
  case "$status" in
    OK) marker "STEP $n OK: $desc" ;;
    FAIL)
      marker "STEP $n FAIL: $desc${reason:+ ($reason)}"
      FAILED_STEPS="${FAILED_STEPS:+$FAILED_STEPS,}$n"
      ;;
    SKIPPED)
      marker "STEP $n SKIPPED: $desc${reason:+ ($reason)}"
      SKIPPED_STEPS="${SKIPPED_STEPS:+$SKIPPED_STEPS,}$n"
      ;;
  esac
}

run_gate() {
  # run_gate <n> <desc> <command...>: the command runs with errexit suspended (|| context), so a
  # gate function must return its own status. Output is never hidden.
  local n="$1" desc="$2" rc=0
  shift 2
  step_begin "$n" "$desc"
  "$@" || rc=$?
  if ((rc == 0)); then
    record "$n" OK "$desc"
  elif ((rc == 124)); then
    record "$n" FAIL "$desc" "timed out"
  else
    record "$n" FAIL "$desc" "exit $rc"
  fi
}

skip_gate() {
  step_begin "$1" "$2"
  record "$1" SKIPPED "$2" "$3"
}

fail_gate() {
  step_begin "$1" "$2"
  record "$1" FAIL "$2" "$3"
}

native_path() {
  # Windows-native tools (terraform.exe) need C:/... paths under Git Bash; identity elsewhere.
  if command -v cygpath >/dev/null 2>&1; then cygpath -m -- "$1"; else printf '%s' "$1"; fi
}

have() { command -v "$1" >/dev/null 2>&1; }

# ---- Step 0: preflight --------------------------------------------------------------------------------

step_begin 0 "preflight: repository root, revision, tools"
REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd -- "$REPO_ROOT"
preflight_rc=0
for f in .claude/hooks/validate-agent-files.sh datasets/scripts/validate-datasets.sh build.sbt; do
  [[ -f "$f" ]] || {
    marker "MISSING file=$f"
    preflight_rc=1
  }
done
for tool in git timeout sha256sum; do
  if ! have "$tool"; then
    marker "TOOL-MISSING tool=$tool (required; install it and rerun)"
    preflight_rc=1
  fi
done

PYTHON=()
for cand in python3 python; do
  if have "$cand" && "$cand" -I -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)' >/dev/null 2>&1; then
    PYTHON=("$cand")
    break
  fi
done
if ((${#PYTHON[@]} == 0)) && have py && py -3 -I -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)' >/dev/null 2>&1; then
  PYTHON=(py -3)
fi
if ((${#PYTHON[@]} == 0)); then
  marker "TOOL-MISSING tool=python (Python 3.8+ needed for steps 1, 2, and 4)"
else
  marker "TOOL python=$(
    IFS=' '
    printf '%s' "${PYTHON[*]}"
  )"
fi
if have terraform; then
  marker "TOOL terraform=$(terraform version -no-color 2>/dev/null | head -n 1 || true)"
else
  marker "TOOL-MISSING tool=terraform (steps 5-7 fail unless --skip-terraform)"
fi
if have sbt; then
  marker "TOOL sbt=$(command -v sbt)"
else
  marker "TOOL-MISSING tool=sbt (step 8 fails unless --skip-sbt)"
fi

tree_fingerprint() {
  # Read-only content fingerprint of the working tree relative to HEAD: status lines, the binary diff
  # of tracked files, and the SHA-256 of every untracked, non-ignored file. Writes nothing to .git.
  local f sum
  {
    git status --porcelain --untracked-files=all || return 1
    git diff HEAD --binary --no-color --no-ext-diff || return 1
    while IFS= read -r -d '' f; do
      sum="$(sha256sum -- "$f")" || return 1
      printf '%s\n' "$sum"
    done < <(git ls-files -z --others --exclude-standard)
  } | sha256sum
}

GIT_SHA="unknown"
TREE_BEFORE=""
TREE_BEFORE_FP=""
TREE_BEFORE_OK=0
if have git && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  GIT_SHA="$(git rev-parse HEAD 2>/dev/null || printf 'unknown')"
  if TREE_BEFORE="$(git status --porcelain --untracked-files=normal)" && TREE_BEFORE_FP="$(tree_fingerprint)"; then
    TREE_BEFORE_OK=1
    if [[ -n "$TREE_BEFORE" ]]; then
      marker "REVISION git_sha=$GIT_SHA tree=DIRTY (results describe the working tree, not the commit)"
    else
      marker "REVISION git_sha=$GIT_SHA tree=clean"
    fi
  fi
else
  marker "REVISION git_sha=unknown (not a Git work tree)"
  preflight_rc=1
fi
WORK_DIR="$(mktemp -d)"
if ((preflight_rc == 0)); then record 0 OK "preflight"; else record 0 FAIL "preflight" "see markers above"; fi

# ---- Step 1: agent constitution validator ---------------------------------------------------------------

gate_agent_files() {
  timeout -k "$KILL_GRACE_SECONDS" "$SHORT_TIMEOUT_SECONDS" bash .claude/hooks/validate-agent-files.sh </dev/null
}
run_gate 1 "bash .claude/hooks/validate-agent-files.sh" gate_agent_files

# ---- Step 2: JSON configuration -------------------------------------------------------------------------

gate_json() {
  local rc=0 f
  if ((${#PYTHON[@]} == 0)); then
    marker "JSON no Python 3.8+ interpreter found; cannot parse JSON"
    return 1
  fi
  for f in .claude/settings.json .mcp.json; do
    if [[ ! -f "$f" ]]; then
      marker "JSON-FAIL file=$f (missing)"
      rc=1
    elif "${PYTHON[@]}" -I -c 'import json, sys
with open(sys.argv[1], encoding="utf-8") as fh:
    json.load(fh)' "$f"; then
      marker "JSON-OK file=$f"
    else
      marker "JSON-FAIL file=$f"
      rc=1
    fi
  done
  return "$rc"
}
run_gate 2 "JSON validity of .claude/settings.json and .mcp.json" gate_json

# ---- Step 3: shell syntax -------------------------------------------------------------------------------

gate_bash_syntax() {
  local rc=0 dir f n
  shopt -s nullglob
  for dir in .claude/hooks scripts datasets/scripts; do
    n=0
    for f in "$dir"/*.sh; do
      n=$((n + 1))
      if bash -n "$f"; then
        marker "SYNTAX-OK file=$f"
      else
        marker "SYNTAX-FAIL file=$f"
        rc=1
      fi
    done
    if ((n == 0)); then
      marker "SYNTAX-FAIL dir=$dir (no *.sh files found; wrong repository root?)"
      rc=1
    fi
  done
  shopt -u nullglob
  return "$rc"
}
run_gate 3 "bash -n on .claude/hooks/*.sh scripts/*.sh datasets/scripts/*.sh" gate_bash_syntax

# ---- Step 3b: pipeline gate tests (scripts/lib/pipeline-gates.sh) -------------------------------------
# Offline unit tests for the run-bounded-pipeline.sh gates (Phase 15 S1, D3, item 5). They build
# throwaway Git repositories and manifests under WORK_DIR (outside the repository) and make no AWS
# call. errexit is suspended here (run_gate), so every result is checked explicitly.

pg_tests() {
  local lib="$1" t="$2" pass=0 fail=0 out rc base h2 h3 h4 side branch m
  # shellcheck source=lib/pipeline-gates.sh
  source "$lib" || return 1
  # Hermetic Git: ignore the user's global and system configuration (this runs in a subshell).
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  pg_expect() { # <name> <expected> <actual>
    if [[ "$2" == "$3" ]]; then
      pass=$((pass + 1))
      marker "PG-OK $1"
    else
      fail=$((fail + 1))
      marker "PG-FAIL $1 (expected '$2', got '$3')"
    fi
  }
  gc() { git -c user.name=check -c user.email=check@example.invalid -c commit.gpgsign=false -c core.autocrlf=false "$@"; }
  pg_status_rc() { pg_blocking_status >/dev/null && printf 0 || printf '%s' "$?"; }
  pg_jar() { # <uri> <head>: prints "<rc>:<output first line>"
    local o r=0
    o="$(pg_jar_revision "$1" "$2")" || r=$?
    printf '%s:%s' "$r" "${o%%$'\n'*}"
  }
  mkdir -p "$t/repo" "$t/is" && cd -- "$t/repo" || return 1
  gc init -q . || return 1
  mkdir -p modules reports/deployments experiments/results experiments/phase-15 docs/agent-runs docs/other
  printf 'a\n' >modules/a.txt
  printf 'r\n' >reports/deployments/r.txt
  gc add -A && gc commit -q -m base || return 1
  base="$(git rev-parse HEAD)"
  branch="$(git symbolic-ref --short HEAD)"

  # S1 clean tree
  pg_expect "tree: clean" 0 "$(pg_status_rc)"
  mkdir -p experiments/results/x
  printf 'n\n' >reports/deployments/new.txt
  printf 'y\n' >experiments/results/x/y.txt
  printf 'r2\n' >reports/deployments/r.txt
  pg_expect "tree: untracked and modified run outputs allowed" 0 "$(pg_status_rc)"
  printf 'o\n' >reports/other.txt
  pg_expect "tree: untracked reports/other.txt blocks" 1 "$(pg_status_rc)"
  rm -f reports/other.txt
  printf 'p\n' >experiments/phase-15/p.txt
  pg_expect "tree: untracked experiments/phase-15 blocks" 1 "$(pg_status_rc)"
  rm -f experiments/phase-15/p.txt
  printf 'a2\n' >modules/a.txt
  pg_expect "tree: modified modules file blocks" 1 "$(pg_status_rc)"
  gc checkout -q -- modules/a.txt reports/deployments/r.txt
  rm -f reports/deployments/r.txt
  pg_expect "tree: deleted run record blocks" 1 "$(pg_status_rc)"
  gc checkout -q -- reports/deployments/r.txt
  printf 's\n' >reports/deployments/staged.txt
  gc add reports/deployments/staged.txt
  pg_expect "tree: staged-added run record blocks" 1 "$(pg_status_rc)"
  gc rm -q --cached reports/deployments/staged.txt
  rm -rf reports/deployments/staged.txt reports/deployments/new.txt experiments/results/x
  pg_expect "tree: clean again" 0 "$(pg_status_rc)"

  # S1 jar revision
  pg_expect "jar: HEAD full SHA" "0:$base" "$(pg_jar "s3://b/hadoop/$base/h.jar" "$base")"
  pg_expect "jar: HEAD short SHA" "0:$base" "$(pg_jar "s3://b/hadoop/${base:0:12}/h.jar" "$base")"
  printf 'p\n' >experiments/phase-15/p.txt
  printf 'x\n' >reports/x.txt
  printf 'h\n' >docs/agent-runs/h.md
  gc add -A && gc commit -q -m evidence || return 1
  h2="$(git rev-parse HEAD)"
  pg_expect "jar: ancestor, evidence-only diff" "0:$base" "$(pg_jar "s3://b/hadoop/$base/h.jar" "$h2")"
  pg_expect "jar: ancestor short SHA" "0:$base" "$(pg_jar "s3://b/hadoop/${base:0:12}/h.jar" "$h2")"
  printf 'o\n' >docs/other/o.md
  gc add -A && gc commit -q -m docs || return 1
  h3="$(git rev-parse HEAD)"
  pg_expect "jar: diff touches docs/other refused" 1 "$(pg_jar "s3://b/hadoop/$h2/h.jar" "$h3" | cut -d: -f1)"
  printf 'a3\n' >modules/a.txt
  gc add -A && gc commit -q -m code || return 1
  h4="$(git rev-parse HEAD)"
  pg_expect "jar: diff touches modules refused" 1 "$(pg_jar "s3://b/hadoop/$h3/h.jar" "$h4" | cut -d: -f1)"
  gc checkout -q -b side "$base" || return 1
  printf 's\n' >experiments/side.txt
  gc add -A && gc commit -q -m side || return 1
  side="$(git rev-parse HEAD)"
  gc checkout -q "$branch" || return 1
  pg_expect "jar: non-ancestor refused" 1 "$(pg_jar "s3://b/hadoop/$side/h.jar" "$h4" | cut -d: -f1)"
  pg_expect "jar: unknown SHA refused" 1 "$(pg_jar "s3://b/hadoop/$(printf 'f%.0s' {1..40})/h.jar" "$h4" | cut -d: -f1)"
  pg_expect "jar: no SHA segment refused" 1 "$(pg_jar "s3://b/hadoop/latest/h.jar" "$h4" | cut -d: -f1)"
  pg_expect "jar: two SHA segments refused" 1 "$(pg_jar "s3://b/$base/$h4/h.jar" "$h4" | cut -d: -f1)"
  # Plan 8: input-set manifests (datasets/input-sets/) are never packaged, so a later manifest commit
  # keeps the jar valid; any other datasets/ path still forces a rebuild.
  local h5 h6
  mkdir -p datasets/input-sets datasets/scripts
  printf 'snapshot\ts1\n' >datasets/input-sets/dblp-real-10k.tsv
  gc add -A && gc commit -q -m input-set || return 1
  h5="$(git rev-parse HEAD)"
  pg_expect "jar: diff touches only datasets/input-sets accepted" "0:$h4" "$(pg_jar "s3://b/hadoop/$h4/h.jar" "$h5")"
  printf 'x\n' >datasets/scripts/x.sh
  gc add -A && gc commit -q -m dataset-script || return 1
  h6="$(git rev-parse HEAD)"
  pg_expect "jar: diff touches datasets/scripts refused" 1 "$(pg_jar "s3://b/hadoop/$h5/h.jar" "$h6" | cut -d: -f1)"
  pg_expect "jar: build.sbt packages no datasets/ path (manifests cannot change jar bytes)" 0 \
    "$(grep -c 'datasets' "$REPO_ROOT/build.sbt")"

  # D3 profile
  pg_expect "profile: default unchanged" "2 2 4 0" "$(pg_profile_values default)"
  pg_expect "profile: burst capped" "24 8 48 600" "$(pg_profile_values burst)"
  rc=0
  pg_profile_values Burst >/dev/null || rc=$?
  pg_expect "profile: unknown refused" 1 "$rc"

  # Item 5 input-set manifests
  local sha k="samples/dblp-bounded/manifest_version=1"
  sha="$(printf 'a%.0s' {1..64})"
  pg_manifest() { # <name> <lines...>: writes $t/is/<name>.tsv
    local n="$1"
    shift
    printf '%s\n' "$@" >"$t/is/$n.tsv"
  }
  pg_is_rc() { pg_parse_input_set "$t/is/$1.tsv" >/dev/null && printf 0 || printf '%s' "$?"; }
  pg_manifest ok "# bounded DBLP extract" "snapshot	dblp-bounded-v1" "dblp-xml	$k/p1.xml	100	$sha" \
    "dblp-xml	$k/p2.xml	200	$sha" "dblp-dtd	$k/dblp.dtd	10	$sha" "source	samples/openalex/manifest_version=1/w.jsonl	5	$sha"
  pg_expect "input set: valid manifest" 0 "$(pg_is_rc ok)"
  pg_parse_input_set "$t/is/ok.tsv" >/dev/null
  pg_expect "input set: parsed fields" "dblp-bounded-v1 2 $k/dblp.dtd 1 4 315" \
    "$PG_IS_SNAPSHOT ${#PG_IS_DBLP_KEYS[@]} $PG_IS_DTD_KEY ${#PG_IS_SOURCE_KEYS[@]} ${#PG_IS_ENTRIES[@]} $PG_IS_TOTAL_BYTES"
  pg_manifest twodirs "snapshot	s1" "dblp-xml	$k/p1.xml	1	$sha" "dblp-xml	samples/other/p2.xml	1	$sha" \
    "dblp-dtd	$k/dblp.dtd	1	$sha" "source	$k/s.jsonl	1	$sha"
  pg_expect "input set: dblp-xml in two directories refused" 1 "$(pg_is_rc twodirs)"
  pg_manifest raw "snapshot	s1" "dblp-xml	raw/dblp/p1.xml	1	$sha" "dblp-dtd	$k/dblp.dtd	1	$sha" "source	$k/s.jsonl	1	$sha"
  pg_expect "input set: key outside samples/ refused" 1 "$(pg_is_rc raw)"
  pg_manifest dots "snapshot	s1" "dblp-xml	samples/../raw/p1.xml	1	$sha" "dblp-dtd	$k/dblp.dtd	1	$sha" "source	$k/s.jsonl	1	$sha"
  pg_expect "input set: dot-dot key refused" 1 "$(pg_is_rc dots)"
  pg_manifest big "snapshot	s1" "dblp-xml	$k/p1.xml	600000000	$sha" "dblp-dtd	$k/dblp.dtd	1	$sha" "source	$k/s.jsonl	1	$sha"
  pg_expect "input set: over the byte cap refused" 1 "$(pg_is_rc big)"
  pg_manifest nodtd "snapshot	s1" "dblp-xml	$k/p1.xml	1	$sha" "source	$k/s.jsonl	1	$sha"
  pg_expect "input set: missing dtd refused" 1 "$(pg_is_rc nodtd)"
  pg_manifest twosnap "snapshot	s1" "snapshot	s2" "dblp-xml	$k/p1.xml	1	$sha" "dblp-dtd	$k/dblp.dtd	1	$sha" "source	$k/s.jsonl	1	$sha"
  pg_expect "input set: two snapshot lines refused" 1 "$(pg_is_rc twosnap)"
  pg_manifest badsha "snapshot	s1" "dblp-xml	$k/p1.xml	1	ABC" "dblp-dtd	$k/dblp.dtd	1	$sha" "source	$k/s.jsonl	1	$sha"
  pg_expect "input set: bad sha256 refused" 1 "$(pg_is_rc badsha)"
  pg_manifest kind "snapshot	s1" "dblp-xml	$k/p1.xml	1	$sha" "dblp-dtd	$k/dblp.dtd	1	$sha" "raw	$k/s.jsonl	1	$sha"
  pg_expect "input set: unknown kind refused" 1 "$(pg_is_rc kind)"
  pg_manifest dup "snapshot	s1" "dblp-xml	$k/p1.xml	1	$sha" "dblp-dtd	$k/dblp.dtd	1	$sha" "source	$k/p1.xml	1	$sha"
  pg_expect "input set: duplicate key refused" 1 "$(pg_is_rc dup)"
  pg_expect "input set: missing file refused" 1 "$(pg_is_rc absent)"

  # Repair F2: non-canonical keys (Hadoop would read a different object than the size check)
  pg_manifest dotseg "snapshot	s1" "dblp-xml	samples/dblp/./big.xml	1	$sha" "dblp-dtd	$k/dblp.dtd	1	$sha" "source	$k/s.jsonl	1	$sha"
  pg_expect "input set: '.' segment refused" 1 "$(pg_is_rc dotseg)"
  pg_manifest emptyseg "snapshot	s1" "dblp-xml	samples/dblp//big.xml	1	$sha" "dblp-dtd	$k/dblp.dtd	1	$sha" "source	$k/s.jsonl	1	$sha"
  pg_expect "input set: empty segment refused" 1 "$(pg_is_rc emptyseg)"
  pg_manifest dotsrc "snapshot	s1" "dblp-xml	$k/p1.xml	1	$sha" "dblp-dtd	$k/dblp.dtd	1	$sha" "source	samples/./x/s.jsonl	1	$sha"
  pg_expect "input set: '.' segment in a source key refused" 1 "$(pg_is_rc dotsrc)"
  rc=0
  pg_key_is_canonical "samples/a/b.xml" || rc=$?
  pg_expect "key: canonical accepted" 0 "$rc"

  # Repair F3c: manifest-driven glob and size checks
  pg_parse_input_set "$t/is/ok.tsv" >/dev/null
  pg_expect "glob: two dblp-xml objects" "s3://bk/$k/{p1.xml,p2.xml}" "$(pg_input_set_dblp_glob bk)"
  pg_manifest one "snapshot	s1" "dblp-xml	$k/only.xml	7	$sha" "dblp-dtd	$k/dblp.dtd	1	$sha" "source	$k/s.jsonl	1	$sha"
  pg_parse_input_set "$t/is/one.tsv" >/dev/null
  pg_expect "glob: one dblp-xml object, no braces" "s3://bk/$k/only.xml" "$(pg_input_set_dblp_glob bk)"
  pg_expect "size: manifest bytes for a listed key" 7 "$(pg_input_set_expected_bytes "$k/only.xml")"
  rc=0
  pg_input_set_expected_bytes "$k/unlisted.xml" >/dev/null || rc=$?
  pg_expect "size: unlisted key refused" 1 "$rc"
  rc=0
  pg_size_matches "7	\"etag\"" 7 || rc=$?
  pg_expect "size: exact match accepted" 0 "$rc"
  rc=0
  pg_size_matches "8	\"etag\"" 7 || rc=$?
  pg_expect "size: mismatch refused" 1 "$rc"
  rc=0
  pg_size_matches "None" 7 || rc=$?
  pg_expect "size: non-numeric length refused" 1 "$rc"

  # Repair F3c: cooldown step wiring
  pg_expect "steps: hadoop default budget" 2 "$(pg_max_steps 2 0)"
  pg_expect "steps: hadoop burst budget +1" 3 "$(pg_max_steps 2 600)"
  pg_expect "steps: spark burst budget +1" 2 "$(pg_max_steps 1 600)"
  pg_expect "cooldown: step JSON" '{"Jar":"command-runner.jar","Args":["sleep","600"]}' "$(pg_cooldown_step_json 600 1800)"
  rc=0
  pg_cooldown_step_json 901 3600 >/dev/null || rc=$?
  pg_expect "cooldown: above cap refused" 1 "$rc"
  rc=0
  pg_cooldown_step_json 600 600 >/dev/null || rc=$?
  pg_expect "cooldown: not below step timeout refused" 1 "$rc"
  rc=0
  pg_cooldown_step_json 0 1800 >/dev/null || rc=$?
  pg_expect "cooldown: zero refused" 1 "$rc"

  # Repair F1: a run record is never overwritten
  local rec="$t/repo/reports/deployments/phase-15/exp-b.txt"
  rc=0
  pg_record_target_ok "$rec" || rc=$?
  pg_expect "record: new path accepted" 0 "$rc"
  mkdir -p "$(dirname -- "$rec")"
  printf 'status=FAILED\n' | pg_write_new_file "$rec"
  pg_expect "record: first write" "status=FAILED" "$(cat "$rec")"
  rc=0
  pg_record_target_ok "$rec" || rc=$?
  pg_expect "record: existing path refused up front" 1 "$rc"
  rc=0
  printf 'status=COMPLETED\n' | pg_write_new_file "$rec" 2>/dev/null || rc=$?
  pg_expect "record: noclobber write refused" 1 "$rc"
  pg_expect "record: earlier FAILED record intact" "status=FAILED" "$(cat "$rec")"

  # Phase 15 repair: step IDs only from key-anchored StepId, StepIds, and step Id values; account ID
  # never in a record
  local hist out acct="123456789012"
  hist='{"events":[{"type":"TaskScheduled","taskScheduledEventDetails":{"parameters":"{\"Args\":[\"s3://scholarchain-dev-samples-123456789012/samples/dblp/x.xml\"]}"}}]}'
  pg_expect "step ids: bucket name s-<12 digits> yields no step ID" "" "$(printf '%s' "$hist" | pg_extract_step_ids)"
  hist='{"events":[{"input":"s3://scholarchain-dev-samples-123456789012/a"},{"output":"{\"StepId\":\"s-0A1B2C3D4E5F6\",\"State\":\"FAILED\"}"},{"output":"{\"StepId\":\"s-0A1B2C3D4E5F6\"}"}]}'
  pg_expect "step ids: escaped StepId kept, bucket ignored, deduplicated" "s-0A1B2C3D4E5F6" "$(printf '%s' "$hist" | pg_extract_step_ids)"
  out='{"steps":[{"Jar":"s3://scholarchain-dev-artifacts-123456789012/artifacts/h.jar"}],"stepResults":[{"StepId":"s-AAAA1111BBBB2","State":"COMPLETED"},{"StepId":"s-CCCC3333DDDD4","State":"COMPLETED"}]}'
  pg_expect "step ids: execution output keeps both real IDs in order" "s-AAAA1111BBBB2,s-CCCC3333DDDD4" \
    "$(printf '%s' "$out" | pg_extract_step_ids | paste -sd, -)"
  pg_expect "redact: account replaced everywhere" "steps=s-xxxxxxxx9012 output=s3://b-xxxxxxxx9012/k sha=$sha" \
    "$(printf 'steps=s-%s output=s3://b-%s/k sha=%s\n' "$acct" "$acct" "$sha" | pg_redact_account "$acct")"
  rc=0
  printf 'x\n' | pg_redact_account "12345" >/dev/null || rc=$?
  pg_expect "redact: malformed account refused" 1 "$rc"

  # Repair F1: failed and timed-out steps (realistic get-execution-history shapes: escaped JSON in
  # TaskSubmitted output, TaskSucceeded output, TaskScheduled parameters, and TaskFailed cause)
  hist='{"events":[{"type":"TaskSubmitted","taskSubmittedEventDetails":{"output":"{\"StepIds\":[\"s-AAAA1111AAAA1\"],\"SdkHttpMetadata\":{\"HttpStatusCode\":200}}"}},{"type":"TaskSucceeded","taskSucceededEventDetails":{"output":"{\"StepId\":\"s-AAAA1111AAAA1\",\"State\":\"COMPLETED\"}"}},{"type":"TaskSucceeded","taskSucceededEventDetails":{"output":"{\"StepId\":\"s-BBBB2222BBBB2\",\"State\":\"COMPLETED\"}"}},{"type":"TaskScheduled","taskScheduledEventDetails":{"parameters":"{\"ClusterId\":\"j-ABCDEFGH1234\",\"Step\":{\"Name\":\"x\",\"HadoopJarStep\":{\"Args\":[\"s3://scholarchain-dev-samples-123456789012/samples/a.xml\"]}}}"}},{"type":"TaskSubmitted","taskSubmittedEventDetails":{"output":"{\"StepIds\":[\"s-CCCC3333CCCC3\"]}"}},{"type":"TaskFailed","taskFailedEventDetails":{"error":"States.TaskFailed","cause":"{\"Id\":\"s-CCCC3333CCCC3\",\"Name\":\"scholarchain-dev-source\",\"Status\":{\"State\":\"FAILED\"}}"}}]}'
  pg_expect "step ids: failed third step kept from StepIds and Id, in order" "s-AAAA1111AAAA1,s-BBBB2222BBBB2,s-CCCC3333CCCC3" \
    "$(printf '%s' "$hist" | pg_extract_step_ids | paste -sd, -)"
  hist='{"events":[{"type":"TaskSubmitted","taskSubmittedEventDetails":{"output":"{\"StepIds\":[\"s-DDDD4444DDDD4\"]}"}},{"type":"TaskTimedOut","taskTimedOutEventDetails":{"error":"States.Timeout"}}]}'
  pg_expect "step ids: timed-out step kept from TaskSubmitted StepIds" "s-DDDD4444DDDD4" "$(printf '%s' "$hist" | pg_extract_step_ids)"
  hist='{"events":[{"output":"{\"Clusters\":[{\"Id\":\"j-ABCDEFGH1234\",\"Name\":\"scholarchain-dev-pipeline-x\"}]}"},{"parameters":"{\"Args\":[\"s3://scholarchain-dev-samples-123456789012/k\",\"s-NOTANID12345\"]}"}]}'
  pg_expect "step ids: cluster Id, bucket name, and bare s- text yield nothing" "" "$(printf '%s' "$hist" | pg_extract_step_ids)"

  # Repair F2b: run-bounded-pipeline.sh must use these functions (wiring, not only the library)
  local rbp="$REPO_ROOT/scripts/run-bounded-pipeline.sh" wr ln_redact ln_write
  pg_expect "wiring: extract_step_ids delegates to pg_extract_step_ids" 1 "$(grep -cxF 'extract_step_ids() { pg_extract_step_ids; }' "$rbp")"
  pg_expect "wiring: no bare s- step-ID grep in the script" 0 "$(grep -cF "grep -oE 's-" "$rbp")"
  pg_expect "wiring: step IDs extracted from history and from output" 2 "$(grep -cF '| extract_step_ids)' "$rbp")"
  wr="$(awk '/^write_record\(\) \{/ { f = 1 } f { print } f && /^}/ { exit }' "$rbp")"
  ln_redact="$(printf '%s\n' "$wr" | grep -nF 'pg_redact_account "$account" <"$WORK_DIR/run-record.raw" >"$WORK_DIR/run-record.txt"' | cut -d: -f1)"
  ln_write="$(printf '%s\n' "$wr" | grep -nF 'pg_write_new_file "$RECORD_FILE" <"$WORK_DIR/run-record.txt"' | cut -d: -f1)"
  pg_expect "wiring: write_record redacts before its noclobber write" "yes" \
    "$([[ -n "$ln_redact" && -n "$ln_write" && "$ln_redact" -lt "$ln_write" ]] && echo yes || echo no)"
  pg_expect "wiring: write_record never writes the raw record" 0 "$(printf '%s\n' "$wr" | grep -cE 'pg_write_new_file[^<]*<"\$WORK_DIR/run-record\.raw"')"
  pg_expect "wiring: describe-cluster error kept and printed account-redacted" "0 1" \
    "$(grep -c '2>/dev/null || echo UNKNOWN' "$rbp") $(grep -c 'describe-cluster.err" | tr .* | pg_redact_account "\$account"' "$rbp")"
  pg_expect "wiring: tree, jar, and record-path gates called" "1 1 1" \
    "$(grep -c 'pg_blocking_status)' "$rbp") $(grep -c 'pg_jar_revision "\$JAR_URI"' "$rbp") $(grep -c 'pg_record_target_ok "' "$rbp")"

  # Plan 8: Spark runtime on EMR (scala213 bootstrap distribution, or the previous emr path)
  pg_expect "spark runtime: unset is scala213" "scala213" "$(pg_spark_runtime "")"
  pg_expect "spark runtime: emr kept" "emr" "$(pg_spark_runtime emr)"
  rc=0
  pg_spark_runtime Scala213 >/dev/null || rc=$?
  pg_expect "spark runtime: unknown refused" 1 "$rc"
  pg_expect "spark submit: emr arguments unchanged" \
    "spark-submit,--deploy-mode,cluster,--conf,spark.sql.shuffle.partitions=4,--conf,spark.dynamicAllocation.maxExecutors=4" \
    "$(pg_spark_submit_args emr 4 | paste -sd, -)"
  pg_expect "spark submit: scala213 wrapper, fixed bounded executors" \
    "/opt/scholarchain/bin/spark-submit-scala213,--deploy-mode,cluster,--conf,spark.sql.shuffle.partitions=48,--conf,spark.dynamicAllocation.enabled=false,--num-executors,4,--executor-cores,2,--executor-memory,3g,--driver-memory,2g" \
    "$(pg_spark_submit_args scala213 48 | paste -sd, -)"
  rc=0
  pg_spark_submit_args scala213 65 >/dev/null || rc=$?
  pg_expect "spark submit: shuffle partitions above the cap refused" 1 "$rc"
  rc=0
  pg_spark_submit_args local 4 >/dev/null || rc=$?
  pg_expect "spark submit: unknown runtime refused" 1 "$rc"
  local dist="s3://scholarchain-dev-artifacts-123456789012/artifacts/spark-dist/spark-3.5.8-bin-hadoop3-scala2.13.tgz"
  printf '{"States":{"CreateClusterSparkScala213":{"Parameters":{"BootstrapActions":[{"ScriptBootstrapAction":{"Args":["%s","x","us-east-1"]}}]}}}}' "$dist" >"$t/def-ok.json"
  printf '{"States":{"CreateCluster":{},"SparkBootstrapNotConfigured":{}}}' >"$t/def-off.json"
  rc=0
  pg_definition_has_spark_bootstrap "$t/def-ok.json" "$dist" || rc=$?
  pg_expect "definition: bootstrap state with this tarball accepted" 0 "$rc"
  rc=0
  pg_definition_has_spark_bootstrap "$t/def-off.json" "$dist" || rc=$?
  pg_expect "definition: no bootstrap state refused" 1 "$rc"
  rc=0
  pg_definition_has_spark_bootstrap "$t/def-ok.json" "${dist%.tgz}-other.tgz" || rc=$?
  pg_expect "definition: other tarball refused" 1 "$rc"
  rc=0
  pg_definition_has_spark_bootstrap "$t/def-ok.json" "s3://b-123/artifacts/hadoop/x.tgz" || rc=$?
  pg_expect "definition: dist outside artifacts/spark-dist refused" 1 "$rc"
  pg_expect "bootstrap uri: same bucket, fixed key" "s3://scholarchain-dev-artifacts-123456789012/artifacts/spark-dist/bootstrap-spark-scala213.sh" \
    "$(pg_spark_bootstrap_uri "$dist")"
  pg_expect "wiring: spark-submit prefix from pg_spark_submit_args" 1 "$(grep -cF 'pg_spark_submit_args "$SPARK_RUNTIME" "$SHUFFLE_PARTITIONS"' "$rbp")"
  pg_expect "wiring: definition and tarball preflight called" "1 1" \
    "$(grep -cF 'pg_definition_has_spark_bootstrap "$WORK_DIR/definition.json" "$SPARK_DIST_URI"' "$rbp") $(grep -cF 's3_head "$SPARK_DIST_URI"' "$rbp")"
  pg_expect "wiring: execution input carries sparkScala213Bootstrap" 1 "$(grep -cF '"sparkScala213Bootstrap":%s}' "$rbp")"
  pg_expect "wiring: no hardcoded EMR spark-submit array left" 0 "$(grep -cE '^    "spark-submit" "--deploy-mode"' "$rbp")"
  # A-real fix: k-core round bound raised from 20 to 200 (bounded) and passed to PartB.
  pg_expect "kcore: bounded max rounds 200" 1 "$(grep -cx 'readonly SPARK_KCORE_MAX_ROUNDS=200' "$rbp")"
  pg_expect "kcore: passed as --kcore-max-rounds" 1 "$(grep -cF '"--kcore-max-rounds" "$SPARK_KCORE_MAX_ROUNDS"' "$rbp")"

  m="PG-RESULT pass=$pass fail=$fail"
  marker "$m"
  ((fail == 0 && pass > 0))
}

gate_pipeline_gates() {
  local lib="$REPO_ROOT/scripts/lib/pipeline-gates.sh"
  [[ -f "$lib" ]] || {
    marker "PG-FAIL missing scripts/lib/pipeline-gates.sh"
    return 1
  }
  if bash -n "$lib"; then marker "SYNTAX-OK file=scripts/lib/pipeline-gates.sh"; else
    marker "SYNTAX-FAIL file=scripts/lib/pipeline-gates.sh"
    return 1
  fi
  (pg_tests "$lib" "$WORK_DIR/pipeline-gates")
}
run_gate 3b "pipeline gate tests (scripts/lib/pipeline-gates.sh; temporary Git repositories)" gate_pipeline_gates

# ---- Step 3c: static infrastructure assertions (Phase 15 plan 8) -----------------------------------------
# Facts terraform test cannot see: lifecycle meta-arguments (the NAT toggle destroy order) and the EMR
# bootstrap script, which runs only on EMR nodes. The bootstrap script is checked with bash -n and with
# argument refusals that exit before any AWS call (bad arguments are rejected first by design).

tf_block_has() { # <file> <exact resource header line> <fixed string>: 0 when the block contains it
  awk -v hdr="$2" '$0 == hdr { f = 1 } f { print } f && /^}/ { exit }' "$1" | grep -qF "$3"
}

gate_infra_static() {
  local net="infra/terraform/modules/network/main.tf" boot="infra/terraform/modules/workflow/files/bootstrap-spark-scala213.sh"
  local rc=0 r out code sha
  for r in 'resource "aws_route_table" "data" {' 'resource "aws_route" "data_nat_egress" {'; do
    if tf_block_has "$net" "$r" "create_before_destroy = true"; then
      marker "STATIC-OK create_before_destroy in $r"
    else
      marker "STATIC-FAIL missing create_before_destroy = true in $r ($net)"
      rc=1
    fi
  done
  if [[ -f "$boot" ]] && bash -n "$boot"; then marker "SYNTAX-OK file=$boot"; else
    marker "SYNTAX-FAIL file=$boot"
    return 1
  fi
  sha="$(printf 'a%.0s' {1..128})"
  for r in "none" "uri" "sha" "region"; do
    code=0
    case "$r" in
      none) out="$(bash "$boot" </dev/null 2>&1)" || code=$? ;;
      uri) out="$(bash "$boot" "s3://b-1/raw/spark.tgz" "$sha" us-east-1 </dev/null 2>&1)" || code=$? ;;
      sha) out="$(bash "$boot" "s3://bk1/artifacts/spark-dist/s.tgz" "ABC" us-east-1 </dev/null 2>&1)" || code=$? ;;
      region) out="$(bash "$boot" "s3://bk1/artifacts/spark-dist/s.tgz" "$sha" "us east" </dev/null 2>&1)" || code=$? ;;
    esac
    if ((code == 1)) && [[ "$out" == *"FAIL:"* && "$out" != *"STEP 1 BEGIN"* ]]; then
      marker "STATIC-OK bootstrap refuses bad arguments ($r) before any download"
    else
      marker "STATIC-FAIL bootstrap did not refuse bad arguments ($r): exit $code"
      rc=1
    fi
  done
  if grep -qF 'sha512sum -c --status' "$boot" && grep -qF 'jars/scala-library-2.13.*.jar' "$boot"; then
    marker "STATIC-OK bootstrap verifies SHA-512 and the Scala 2.13 layout"
  else
    marker "STATIC-FAIL bootstrap lost its SHA-512 or Scala 2.13 check"
    rc=1
  fi
  return "$rc"
}
run_gate 3c "static infrastructure assertions (NAT destroy order, EMR Spark bootstrap script)" gate_infra_static

# ---- Step 4: datasets -------------------------------------------------------------------------------------

gate_datasets() {
  timeout -k "$KILL_GRACE_SECONDS" "$SHORT_TIMEOUT_SECONDS" bash datasets/scripts/validate-datasets.sh </dev/null
}
run_gate 4 "bash datasets/scripts/validate-datasets.sh" gate_datasets

# ---- Steps 5-7: Terraform -----------------------------------------------------------------------------------

export TF_IN_AUTOMATION=1
export TF_INPUT=0
export CHECKPOINT_DISABLE=1

gate_tf_fmt() {
  timeout -k "$KILL_GRACE_SECONDS" "$TF_TIMEOUT_SECONDS" terraform fmt -check -recursive -diff -no-color infra/terraform
}

gate_tf_validate() {
  # gate_tf_validate <root relative to the repository>
  local rel="$1" data_dir cache rc=0
  local -a init_args=(init -backend=false -input=false -no-color -lockfile=readonly)
  [[ -d "$rel" ]] || {
    marker "TF-FAIL root=$rel (directory missing)"
    return 1
  }
  [[ -f "$rel/.terraform.lock.hcl" ]] || {
    marker "TF-FAIL root=$rel (committed .terraform.lock.hcl missing)"
    return 1
  }
  data_dir="$(mktemp -d "$WORK_DIR/tfdata.XXXXXX")"
  cache="$REPO_ROOT/$rel/.terraform/providers"
  if [[ -d "$cache" ]]; then
    marker "TF-PROVIDERS root=$rel source=local-cache (read-only -plugin-dir; no download)"
    (cd -- "$rel" && TF_DATA_DIR="$(native_path "$data_dir")" timeout -k "$KILL_GRACE_SECONDS" "$TF_TIMEOUT_SECONDS" \
      terraform "${init_args[@]}" "-plugin-dir=$(native_path "$cache")") || rc=$?
    if ((rc != 0)); then
      marker "TF-PROVIDERS root=$rel local cache did not satisfy the lock file (exit $rc); retrying from the registry"
      rm -rf -- "$data_dir"
      data_dir="$(mktemp -d "$WORK_DIR/tfdata.XXXXXX")"
      rc=0
      (cd -- "$rel" && TF_DATA_DIR="$(native_path "$data_dir")" timeout -k "$KILL_GRACE_SECONDS" "$TF_TIMEOUT_SECONDS" \
        terraform "${init_args[@]}") || rc=$?
    fi
  else
    marker "TF-PROVIDERS root=$rel source=registry (no local cache; downloads the providers pinned by the lock file)"
    (cd -- "$rel" && TF_DATA_DIR="$(native_path "$data_dir")" timeout -k "$KILL_GRACE_SECONDS" "$TF_TIMEOUT_SECONDS" \
      terraform "${init_args[@]}") || rc=$?
  fi
  if ((rc != 0)); then
    marker "TF-FAIL root=$rel step=init exit=$rc"
    return "$rc"
  fi
  (cd -- "$rel" && TF_DATA_DIR="$(native_path "$data_dir")" timeout -k "$KILL_GRACE_SECONDS" "$TF_TIMEOUT_SECONDS" \
    terraform validate -no-color) || rc=$?
  if ((rc != 0)); then
    marker "TF-FAIL root=$rel step=validate exit=$rc"
    return "$rc"
  fi
  # terraform test, only when the root has tests/*.tftest.hcl. The tests run plan and mocked-apply
  # runs against a mock_provider: no credentials, no AWS call, no backend; test state is in memory.
  if compgen -G "$rel/tests/*.tftest.hcl" >/dev/null; then
    (cd -- "$rel" && TF_DATA_DIR="$(native_path "$data_dir")" timeout -k "$KILL_GRACE_SECONDS" "$TF_TIMEOUT_SECONDS" \
      terraform test -no-color) || rc=$?
    if ((rc != 0)); then
      marker "TF-FAIL root=$rel step=test exit=$rc"
      return "$rc"
    fi
    marker "TF-TEST root=$rel status=PASS"
  else
    marker "TF-TEST root=$rel status=NONE (no tests/*.tftest.hcl)"
  fi
  return 0
}

if ((SKIP_TF)); then
  skip_gate 5 "terraform fmt -check -recursive infra/terraform" "--skip-terraform"
  n=6
  for root in "${TF_ROOTS[@]}"; do
    skip_gate "$n" "terraform validate $root" "--skip-terraform"
    n=$((n + 1))
  done
elif ! have terraform; then
  fail_gate 5 "terraform fmt -check -recursive infra/terraform" "terraform not found on PATH"
  n=6
  for root in "${TF_ROOTS[@]}"; do
    fail_gate "$n" "terraform validate $root" "terraform not found on PATH"
    n=$((n + 1))
  done
else
  run_gate 5 "terraform fmt -check -recursive infra/terraform" gate_tf_fmt
  n=6
  for root in "${TF_ROOTS[@]}"; do
    run_gate "$n" "terraform validate $root (init -backend=false, temporary TF_DATA_DIR; terraform test if tests/ exists)" gate_tf_validate "$root"
    n=$((n + 1))
  done
fi

# ---- Step 8: sbt check ------------------------------------------------------------------------------------

gate_sbt() {
  timeout -k "$KILL_GRACE_SECONDS" "$SBT_TIMEOUT_SECONDS" sbt -batch check </dev/null
}
if ((SKIP_SBT)); then
  skip_gate 8 "sbt -batch check" "--skip-sbt"
elif ! have sbt; then
  fail_gate 8 "sbt -batch check" "sbt not found on PATH"
else
  run_gate 8 "sbt -batch check (timeout ${SBT_TIMEOUT_SECONDS}s)" gate_sbt
fi

# ---- Step 9: tree unchanged ----------------------------------------------------------------------------------

gate_tree_unchanged() {
  local after
  ((TREE_BEFORE_OK)) || {
    marker "TREE no baseline (Git status unavailable at preflight)"
    return 1
  }
  after="$(tree_fingerprint)" || return 1
  if [[ "$after" != "$TREE_BEFORE_FP" ]]; then
    marker "TREE changed during the run (by this run or by another writer working concurrently); git status --short follows"
    git status --short
    return 1
  fi
  return 0
}
run_gate 9 "Git working tree unchanged by this run" gate_tree_unchanged

# ---- Result -------------------------------------------------------------------------------------------------

for n in "${STEP_IDS[@]}"; do
  marker "SUMMARY step=$n status=${STEP_STATUS[$n]} gate=${STEP_DESC[$n]}"
done
if [[ -n "$FAILED_STEPS" ]]; then
  marker "RESULT status=FAIL git_sha=$GIT_SHA failed=$FAILED_STEPS skipped=${SKIPPED_STEPS:-none}"
  exit 1
fi
if [[ -n "$SKIPPED_STEPS" ]]; then
  marker "RESULT status=INCOMPLETE git_sha=$GIT_SHA failed=none skipped=$SKIPPED_STEPS (not the definition of done)"
  exit 3
fi
marker "RESULT status=OK git_sha=$GIT_SHA failed=none skipped=none"
exit 0

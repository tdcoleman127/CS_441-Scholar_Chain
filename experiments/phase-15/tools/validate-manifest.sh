#!/usr/bin/env bash
# validate-manifest.sh: check experiment manifests with the SAME parser and step-2 validation that
# scripts/run-experiment.sh uses, without running anything, creating a run directory, or calling AWS.
# Owner: experiment-engineer. Offline and read-only (it writes only a temp file that it removes).
#
# Usage (from the repository root):
#   bash experiments/phase-15/tools/validate-manifest.sh [--allow-untracked] [--template] <manifest.json>...
#
#   --allow-untracked  Report, instead of refusing, a manifest, load-tests entrypoint, or metric_queries
#                      file that Git does not track yet. run-experiment.sh refuses those (exit 3) until
#                      they are committed, so a pass with this flag is "valid once committed".
#   --template         For manifests whose run values are filled AFTER the run: replace every
#                      FILL-AFTER-RUN value with a syntactically valid dummy first (pipeline_run_id ->
#                      run:v1:<64 zeros>, metrics window -> 2000-01-01T00:00:00Z..01:00:00Z,
#                      dataset_snapshot -> template). This checks everything else. The real manifest is
#                      still refused by run-experiment.sh until the values are filled.
#
# How it stays identical to run-experiment.sh: it does not copy the parser. It extracts, at run time,
# (a) everything before "# ---- Step 0" (constants, helpers, the strict flat-JSON parser, the path
# functions) and (b) the block from 'step_begin 2 "parse and validate the manifest"' to
# 'step_ok 2 "manifest valid"', and runs them in a child bash with MANIFEST_REL set. If either marker
# is missing, it fails closed (exit 2): the runner's layout changed and this tool must be reviewed.
# Step 0 location checks are re-implemented below (inside experiments/, not results/, .json, no
# symlink); step 1 (clean tree) and steps 3+ (credentials, run) are not part of manifest validity.
#
# Output: one line per manifest, "[validate] RESULT <path> status=VALID|INVALID exit=<n> mode=...".
# Exit status: 0 every manifest valid; 1 at least one invalid; 2 usage or extraction failure.

set -Eeuo pipefail
IFS=$'\n\t'

readonly RUNNER="scripts/run-experiment.sh"
allow_untracked=0
template=0
manifests=()
for a in "$@"; do
  case "$a" in
    --allow-untracked) allow_untracked=1 ;;
    --template) template=1 ;;
    -*)
      printf '[validate] FAIL: unknown option %s\n' "$a" >&2
      exit 2
      ;;
    *) manifests+=("$a") ;;
  esac
done
if ((${#manifests[@]} == 0)); then
  printf 'usage: bash experiments/phase-15/tools/validate-manifest.sh [--allow-untracked] [--template] <manifest.json>...\n' >&2
  exit 2
fi

ROOT="$(git rev-parse --show-toplevel)"
cd -- "$ROOT"
[[ -f "$RUNNER" ]] || {
  printf '[validate] FAIL: %s not found\n' "$RUNNER" >&2
  exit 2
}

TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT

# (a) prelude: everything before Step 0
prelude_end="$(grep -n -m1 '^# ---- Step 0' "$RUNNER" | cut -d: -f1 || true)"
# (b) step 2 block
s2_begin="$(grep -n -m1 '^step_begin 2 "parse and validate the manifest"' "$RUNNER" | cut -d: -f1 || true)"
s2_end="$(grep -n -m1 '^step_ok 2 "manifest valid"' "$RUNNER" | cut -d: -f1 || true)"
if [[ -z "$prelude_end" || -z "$s2_begin" || -z "$s2_end" ]] || ((s2_end <= s2_begin)); then
  printf '[validate] FAIL: %s layout changed (Step 0 or step 2 markers not found); review this tool\n' "$RUNNER" >&2
  exit 2
fi
sed -n "1,$((prelude_end - 1))p" "$RUNNER" >"$TMP/prelude.sh"
sed -n "${s2_begin},${s2_end}p" "$RUNNER" >"$TMP/step2.sh"

fill_template() { # src dst
  sed -E \
    -e 's#"pipeline_run_id"([[:space:]]*:[[:space:]]*)"[^"]*FILL-AFTER-RUN[^"]*"#"pipeline_run_id"\1"run:v1:0000000000000000000000000000000000000000000000000000000000000000"#' \
    -e 's#"metrics_start_utc"([[:space:]]*:[[:space:]]*)"FILL-AFTER-RUN"#"metrics_start_utc"\1"2000-01-01T00:00:00Z"#' \
    -e 's#"metrics_end_utc"([[:space:]]*:[[:space:]]*)"FILL-AFTER-RUN"#"metrics_end_utc"\1"2000-01-01T01:00:00Z"#' \
    -e 's#"dataset_snapshot"([[:space:]]*:[[:space:]]*)"FILL-AFTER-RUN"#"dataset_snapshot"\1"template"#' \
    "$1" >"$2"
}

overall=0
for m in "${manifests[@]}"; do
  mode="exact"
  ((template)) && mode="template"
  ((allow_untracked)) && mode="$mode+allow-untracked"
  rc=0
  (
    # Step 0 equivalents (location), as run-experiment.sh checks them.
    [[ -f "$m" && ! -L "$m" ]] || {
      printf '[validate] FAIL: manifest not found or is a symlink: %s\n' "$m" >&2
      exit 3
    }
    case "${m,,}" in
      experiments/results/*)
        printf '[validate] FAIL: manifests under experiments/results/ are refused\n' >&2
        exit 3
        ;;
      experiments/*.json) ;;
      *)
        printf '[validate] FAIL: manifest must be a .json path under experiments/ (repository-relative): %s\n' "$m" >&2
        exit 3
        ;;
    esac
    if ! git ls-files --error-unmatch -- "$m" >/dev/null 2>&1; then
      if ((allow_untracked)); then
        printf '[validate] NOTE untracked manifest %s (run-experiment.sh refuses it until committed)\n' "$m"
      else
        printf '[validate] FAIL: manifest is not tracked by Git: %s\n' "$m" >&2
        exit 3
      fi
    fi
    target="$m"
    if ((template)); then
      target="$TMP/template-$$.json"
      fill_template "$m" "$target"
      n_fill="$(grep -c 'FILL-AFTER-RUN' "$target" || true)"
      if [[ "$n_fill" != "0" ]]; then
        printf '[validate] FAIL: FILL-AFTER-RUN remains in a key the template mode does not fill\n' >&2
        exit 2
      fi
    fi
    {
      cat "$TMP/prelude.sh"
      printf '\nREPO_ROOT="$(canon_path "%s")"\n' "$ROOT"
      printf 'MANIFEST_REL="%s"\n' "$target"
      if ((allow_untracked)); then
        # Untracked load-tests entrypoints and metric_queries files are reported, not refused.
        # The runner calls git with stdout and stderr sent to /dev/null, so the note goes to fd 3.
        printf '%s\n' 'exec 3>&1'
        printf '%s\n' 'git() { if [[ "$1" == "ls-files" ]]; then if command git "$@"; then return 0; fi; printf "[validate] NOTE untracked: %s (run-experiment.sh refuses it until committed)\n" "${!#}" >&3; return 0; fi; command git "$@"; }'
      fi
      cat "$TMP/step2.sh"
    } >"$TMP/check.sh"
    bash "$TMP/check.sh"
  ) || rc=$?
  if ((rc == 0)); then
    printf '[validate] RESULT %s status=VALID exit=0 mode=%s\n' "$m" "$mode"
  else
    printf '[validate] RESULT %s status=INVALID exit=%s mode=%s\n' "$m" "$rc" "$mode"
    overall=1
  fi
done
exit "$overall"

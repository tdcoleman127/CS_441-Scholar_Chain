# shellcheck shell=bash
# scripts/lib/pipeline-gates.sh: offline gates for scripts/run-bounded-pipeline.sh (Phase 15).
# Owner: infra-engineer. SOURCED ONLY: it defines constants and functions and runs nothing at top
# level, makes no AWS call, and writes nothing except mktemp files it deletes. It is never executed
# directly. scripts/check.sh gate 3b sources it and tests every function in temporary Git
# repositories (law 2).
#
#   pg_blocking_status        clean-tree gate (S1): which porcelain entries block a run
#   pg_jar_revision           jar-SHA gate (S1): HEAD, or an ancestor whose diff to HEAD touches only
#                             experiments/**, reports/**, docs/agent-runs/**, datasets/input-sets/**
#   pg_profile_values         pipeline profile (D3): default | burst
#   pg_parse_input_set        input-set manifest parser (item 5)
#   pg_spark_runtime          Spark runtime on EMR (plan 8): scala213 (default) | emr
#   pg_spark_submit_args      the spark-submit prefix of a Spark step for that runtime
#   pg_definition_has_spark_bootstrap  the deployed definition carries the bootstrap path and tarball
#
# Every function fails closed: anything it does not recognize is a refusal.

# ---- S1: clean tree ---------------------------------------------------------------------------------
# Run outputs that may be present during a run: pipeline run records and experiment raw results.
# Only untracked ("??") or modified (" M", "M ", "MM") entries under these prefixes are ignored.
# Deleted, added (staged), renamed, copied, type-changed, and conflicted entries always block.
readonly PG_DIRTY_ALLOWED_PREFIXES=("reports/deployments/" "experiments/results/")

# Prints each blocking entry as "<XY> <path>" and returns 1 if there is any; 0 when the tree is clean
# apart from allowed entries; 2 when git status fails. Run from inside the repository.
pg_blocking_status() {
  local tmp code path p allowed rc=0 i=0
  local -a entries=()
  tmp="$(mktemp)" || return 2
  if ! git status --porcelain=v1 -z --untracked-files=all >"$tmp"; then
    rm -f -- "$tmp"
    return 2
  fi
  mapfile -d '' -t entries <"$tmp"
  rm -f -- "$tmp"
  while ((i < ${#entries[@]})); do
    code="${entries[$i]:0:2}"
    path="${entries[$i]:3}"
    i=$((i + 1))
    case "$code" in
      R? | ?R | C? | ?C)
        # -z format: the source path follows as its own field. Both paths block.
        printf '%s %s <- %s\n' "$code" "$path" "${entries[$i]:-}"
        i=$((i + 1))
        rc=1
        continue
        ;;
    esac
    allowed=0
    case "$code" in
      '??' | ' M' | 'M ' | 'MM')
        for p in "${PG_DIRTY_ALLOWED_PREFIXES[@]}"; do
          if [[ "$path" == "$p"?* && "$path" != *..* ]]; then allowed=1; fi
        done
        ;;
    esac
    if ((allowed == 0)); then
      printf '%s %s\n' "$code" "$path"
      rc=1
    fi
  done
  return "$rc"
}

# ---- S1: jar revision -------------------------------------------------------------------------------
# Paths a commit after the jar's commit may touch without a rebuild: none of them is packaged.
# Plan 8: datasets/input-sets/ (input-set manifests, read by run-bounded-pipeline.sh from HEAD, never
# packaged: build.sbt references no datasets/ path). Only that subdirectory; the rest of datasets/
# (scripts, samples, schemas) still forces a rebuild, fail closed.
readonly PG_JAR_DIFF_ALLOWED_PREFIXES=("experiments/" "reports/" "docs/agent-runs/" "datasets/input-sets/")

# pg_jar_revision <jar s3 uri> <HEAD full sha>
# Prints the full SHA of the commit the jar was built from. The URI must carry exactly one SHA path
# segment (40 hex, or the 12-hex short form). Accepted: HEAD itself; or a commit that is an ancestor
# of HEAD and whose `git diff --name-only --no-renames <jar> HEAD` lists only allowed prefixes.
# Prints the reason and returns 1 on any refusal.
pg_jar_revision() {
  local uri="$1" head="$2" seg found="" full changed path p ok
  local -a parts=()
  [[ "$head" =~ ^[0-9a-f]{40}$ ]] || {
    printf 'HEAD is not a full SHA: %s\n' "$head"
    return 1
  }
  IFS=/ read -r -a parts <<<"${uri#s3://}"
  for seg in "${parts[@]:1}"; do
    if [[ "$seg" =~ ^[0-9a-f]{40}$ || "$seg" =~ ^[0-9a-f]{12}$ ]]; then
      if [[ -n "$found" && "$found" != "$seg" ]]; then
        printf 'jar URI carries more than one SHA segment: %s\n' "$uri"
        return 1
      fi
      found="$seg"
    fi
  done
  [[ -n "$found" ]] || {
    printf 'jar URI carries no 40- or 12-hex SHA path segment: %s\n' "$uri"
    return 1
  }
  if [[ "$found" == "$head" || "$found" == "${head:0:12}" ]]; then
    printf '%s\n' "$head"
    return 0
  fi
  full="$(git rev-parse --verify --quiet "${found}^{commit}" 2>/dev/null)" || {
    printf 'jar SHA %s is not a unique commit in this repository\n' "$found"
    return 1
  }
  [[ "$full" =~ ^[0-9a-f]{40}$ && "$full" == "$found"* ]] || {
    printf 'jar SHA %s resolved to an unexpected object %s\n' "$found" "$full"
    return 1
  }
  git merge-base --is-ancestor "$full" "$head" 2>/dev/null || {
    printf 'jar commit %s is not an ancestor of HEAD %s\n' "$full" "$head"
    return 1
  }
  changed="$(git -c core.quotePath=true diff --no-ext-diff --no-renames --name-only "$full" "$head")" || {
    printf 'cannot diff %s..%s\n' "$full" "$head"
    return 1
  }
  while IFS= read -r path; do
    [[ -n "$path" ]] || continue
    ok=0
    for p in "${PG_JAR_DIFF_ALLOWED_PREFIXES[@]}"; do
      if [[ "$path" == "$p"?* && "$path" != *..* && "$path" != \"* ]]; then ok=1; fi
    done
    if ((ok == 0)); then
      printf 'commits after the jar commit %s touch a packaged path: %s (rebuild and re-upload the jar)\n' \
        "${full:0:12}" "$path"
      return 1
    fi
  done <<<"$changed"
  printf '%s\n' "$full"
}

# ---- D3: pipeline profile ---------------------------------------------------------------------------
# default: the fixed smoke sizes (unchanged). burst: more reducers and partitions so YARN has pending
# work for EMR managed scaling, then one cooldown step (command-runner.jar sleep) so scale-in can be
# observed before TerminateCluster. Thresholds (oversize, max block, iterations, depths) never change.
readonly PG_DEFAULT_REDUCERS=2
readonly PG_DEFAULT_EXPORT_PARTITIONS=2
readonly PG_DEFAULT_SHUFFLE_PARTITIONS=4
readonly PG_BURST_REDUCERS=24
readonly PG_BURST_EXPORT_PARTITIONS=8
readonly PG_BURST_SHUFFLE_PARTITIONS=48
readonly PG_BURST_COOLDOWN_SECONDS=600
# Hard caps: raising one needs a script change, review, and human approval.
readonly PG_CAP_REDUCERS=32
readonly PG_CAP_EXPORT_PARTITIONS=16
readonly PG_CAP_SHUFFLE_PARTITIONS=64
readonly PG_CAP_COOLDOWN_SECONDS=900

# pg_profile_values <profile>: prints "reducers export_partitions shuffle_partitions cooldown_seconds"
# (cooldown 0 = no cooldown step). Returns 1 for an unknown profile or a value above its cap.
pg_profile_values() {
  local r e s c
  case "$1" in
    default)
      r=$PG_DEFAULT_REDUCERS e=$PG_DEFAULT_EXPORT_PARTITIONS s=$PG_DEFAULT_SHUFFLE_PARTITIONS c=0
      ;;
    burst)
      r=$PG_BURST_REDUCERS e=$PG_BURST_EXPORT_PARTITIONS s=$PG_BURST_SHUFFLE_PARTITIONS c=$PG_BURST_COOLDOWN_SECONDS
      ;;
    *) return 1 ;;
  esac
  ((r >= 1 && r <= PG_CAP_REDUCERS && e >= 1 && e <= PG_CAP_EXPORT_PARTITIONS)) || return 1
  ((s >= 1 && s <= PG_CAP_SHUFFLE_PARTITIONS && c >= 0 && c <= PG_CAP_COOLDOWN_SECONDS)) || return 1
  printf '%s %s %s %s\n' "$r" "$e" "$s" "$c"
}

# ---- Item 5: input-set manifests --------------------------------------------------------------------
# Manifest: datasets/input-sets/<name>.tsv (dataset-engineer writes it; committed, so the run's HEAD
# pins it). Tab-separated; blank lines and lines starting with # are ignored. Lines:
#   snapshot  <snapshot id>                                  exactly one
#   dblp-xml  <key>  <bytes>  <sha256 hex>                    1..8, all in one directory
#   dblp-dtd  <key>  <bytes>  <sha256 hex>                    exactly one
#   source    <key>  <bytes>  <sha256 hex>                    1..8
# <key> is an object key in the sample bucket under samples/ (never the raw bucket). Total bytes are
# capped at PG_INPUT_SET_MAX_BYTES (bounded runs only).
readonly PG_INPUT_SET_MAX_BYTES=536870912 # 512 MiB
readonly PG_INPUT_SET_NAME_RE='^[a-z0-9][a-z0-9-]{0,47}$'
readonly PG_INPUT_SET_KEY_RE='^samples/[A-Za-z0-9._=/-]+/[A-Za-z0-9._=-]+$'

# pg_key_is_canonical <key>: 0 when no segment is empty, "." or ".." (and no leading or trailing /).
pg_key_is_canonical() {
  local seg
  local -a segs=()
  [[ -n "$1" && "$1" != /* && "$1" != */ ]] || return 1
  IFS=/ read -r -a segs <<<"$1"
  for seg in "${segs[@]}"; do
    [[ -n "$seg" && "$seg" != "." && "$seg" != ".." ]] || return 1
  done
}

# Outputs (globals) after pg_parse_input_set <file> returns 0.
PG_IS_SNAPSHOT=""
PG_IS_DTD_KEY=""
PG_IS_DBLP_KEYS=()
PG_IS_SOURCE_KEYS=()
PG_IS_ENTRIES=() # "<key> <bytes> <sha256>" for every object
PG_IS_TOTAL_BYTES=0

# Prints the first problem and returns 1 on any malformed or out-of-bound manifest.
pg_parse_input_set() {
  local file="$1" line kind key bytes sha extra n=0 dir="" d
  local -a f=()
  PG_IS_SNAPSHOT="" PG_IS_DTD_KEY="" PG_IS_DBLP_KEYS=() PG_IS_SOURCE_KEYS=() PG_IS_ENTRIES=() PG_IS_TOTAL_BYTES=0
  [[ -f "$file" ]] || {
    printf 'input-set manifest not found: %s\n' "$file"
    return 1
  }
  while IFS= read -r line || [[ -n "$line" ]]; do
    n=$((n + 1))
    line="${line%$'\r'}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    IFS=$'\t' read -r -a f <<<"$line"
    kind="${f[0]:-}"
    if [[ "$kind" == "snapshot" ]]; then
      [[ ${#f[@]} -eq 2 && -z "$PG_IS_SNAPSHOT" ]] || {
        printf 'line %s: need exactly one "snapshot<TAB><id>" line\n' "$n"
        return 1
      }
      [[ "${f[1]}" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ && "${f[1]}" != *..* ]] || {
        printf 'line %s: invalid snapshot ID\n' "$n"
        return 1
      }
      PG_IS_SNAPSHOT="${f[1]}"
      continue
    fi
    [[ ${#f[@]} -eq 4 ]] || {
      printf 'line %s: expected 4 tab-separated fields\n' "$n"
      return 1
    }
    key="${f[1]}" bytes="${f[2]}" sha="${f[3]}"
    [[ "$key" =~ $PG_INPUT_SET_KEY_RE && "$key" != *..* ]] || {
      printf 'line %s: key must be under samples/ with safe characters: %s\n' "$n" "$key"
      return 1
    }
    # Repair F2: the size check uses the literal key, but Hadoop normalizes paths, so a "." or empty
    # segment would size-check one object and read another. Refuse every non-canonical key.
    pg_key_is_canonical "$key" || {
      printf 'line %s: key has an empty, "." or ".." segment: %s\n' "$n" "$key"
      return 1
    }
    [[ "$bytes" =~ ^[1-9][0-9]{0,11}$ ]] || {
      printf 'line %s: invalid byte count\n' "$n"
      return 1
    }
    [[ "$sha" =~ ^[0-9a-f]{64}$ ]] || {
      printf 'line %s: invalid sha256\n' "$n"
      return 1
    }
    case "$kind" in
      dblp-xml)
        d="${key%/*}"
        [[ -z "$dir" || "$dir" == "$d" ]] || {
          printf 'line %s: every dblp-xml object must be in one directory\n' "$n"
          return 1
        }
        dir="$d"
        PG_IS_DBLP_KEYS+=("$key")
        ;;
      dblp-dtd)
        [[ -z "$PG_IS_DTD_KEY" ]] || {
          printf 'line %s: more than one dblp-dtd line\n' "$n"
          return 1
        }
        PG_IS_DTD_KEY="$key"
        ;;
      source) PG_IS_SOURCE_KEYS+=("$key") ;;
      *)
        printf 'line %s: unknown kind %s\n' "$n" "$kind"
        return 1
        ;;
    esac
    extra=" "
    for d in "${PG_IS_ENTRIES[@]}"; do
      [[ "${d%% *}" != "$key" ]] || {
        printf 'line %s: duplicate key %s\n' "$n" "$key"
        return 1
      }
    done
    PG_IS_ENTRIES+=("$key$extra$bytes$extra$sha")
    PG_IS_TOTAL_BYTES=$((PG_IS_TOTAL_BYTES + bytes))
  done <"$file"
  [[ -n "$PG_IS_SNAPSHOT" && -n "$PG_IS_DTD_KEY" ]] || {
    printf 'manifest needs one snapshot line and one dblp-dtd line\n'
    return 1
  }
  ((${#PG_IS_DBLP_KEYS[@]} >= 1 && ${#PG_IS_DBLP_KEYS[@]} <= 8)) || {
    printf 'manifest needs 1..8 dblp-xml lines\n'
    return 1
  }
  ((${#PG_IS_SOURCE_KEYS[@]} >= 1 && ${#PG_IS_SOURCE_KEYS[@]} <= 8)) || {
    printf 'manifest needs 1..8 source lines\n'
    return 1
  }
  ((PG_IS_TOTAL_BYTES <= PG_INPUT_SET_MAX_BYTES)) || {
    printf 'input set totals %s bytes, over the cap %s\n' "$PG_IS_TOTAL_BYTES" "$PG_INPUT_SET_MAX_BYTES"
    return 1
  }
}

# pg_input_set_dblp_glob <bucket>: the DblpPipelineMain input argument for the parsed manifest: the
# single object URI, or <dir>/{a,b,...} (Hadoop brace glob; names hold no comma or brace by the key
# rule). Run after pg_parse_input_set.
pg_input_set_dblp_glob() {
  local bucket="$1" k dir names=""
  ((${#PG_IS_DBLP_KEYS[@]} >= 1)) || return 1
  dir="${PG_IS_DBLP_KEYS[0]%/*}"
  if ((${#PG_IS_DBLP_KEYS[@]} == 1)); then
    printf 's3://%s/%s\n' "$bucket" "${PG_IS_DBLP_KEYS[0]}"
    return 0
  fi
  for k in "${PG_IS_DBLP_KEYS[@]}"; do
    [[ "${k%/*}" == "$dir" ]] || return 1
    names+="${names:+,}${k##*/}"
  done
  printf 's3://%s/%s/{%s}\n' "$bucket" "$dir" "$names"
}

# pg_input_set_expected_bytes <key>: prints the manifest byte count for <key>; 1 if not listed.
pg_input_set_expected_bytes() {
  local e k b
  for e in "${PG_IS_ENTRIES[@]}"; do
    IFS=' ' read -r k b _ <<<"$e"
    if [[ "$k" == "$1" ]]; then
      printf '%s\n' "$b"
      return 0
    fi
  done
  return 1
}

# pg_size_matches <head-object "ContentLength<TAB>ETag"> <expected bytes>: 0 only on an exact match.
pg_size_matches() {
  local len="${1%%$'\t'*}"
  [[ "$len" =~ ^[0-9]+$ && "$2" =~ ^[0-9]+$ && "$len" == "$2" ]]
}

# ---- D3: cooldown step wiring -----------------------------------------------------------------------
# pg_max_steps <stage base max> <cooldown seconds>: the stage's step budget (+1 for a cooldown step).
pg_max_steps() {
  [[ "$1" =~ ^[1-9]$ && "$2" =~ ^[0-9]+$ ]] || return 1
  if (($2 > 0)); then printf '%s\n' $(($1 + 1)); else printf '%s\n' "$1"; fi
}

# pg_cooldown_step_json <cooldown seconds> <step timeout seconds>: the HadoopJarStep JSON of the
# cooldown step. Refuses 0, a value above PG_CAP_COOLDOWN_SECONDS, or one not below the step timeout.
pg_cooldown_step_json() {
  [[ "$1" =~ ^[1-9][0-9]*$ && "$2" =~ ^[1-9][0-9]*$ ]] || return 1
  (($1 <= PG_CAP_COOLDOWN_SECONDS && $1 < $2)) || return 1
  printf '{"Jar":"command-runner.jar","Args":["sleep","%s"]}\n' "$1"
}

# ---- Plan 8: Spark runtime on EMR ---------------------------------------------------------------------
# EMR 7.14's Spark is Scala 2.12; the sparkAnalytics jar is Scala 3 (Scala 2.13 standard library).
#   scala213 (default)  the Apache Spark Scala 2.13 distribution that the EMR bootstrap action installs
#                       (infra/terraform/modules/workflow/files/bootstrap-spark-scala213.sh), run through
#                       its wrapper on EMR's YARN, Hadoop, and EMRFS. Fixed executors, no dynamic
#                       allocation (EMR's spark-defaults are not read by this distribution).
#   emr                 EMR's own spark-submit (the pre-plan-8 path, unchanged; Scala 2.12, so the Scala 3
#                       jar is not expected to run; kept as a switch for comparison only).
readonly PG_SPARK213_SUBMIT="/opt/scholarchain/bin/spark-submit-scala213"
readonly PG_SPARK213_NUM_EXECUTORS=4 # same bound as the emr path's spark.dynamicAllocation.maxExecutors=4
readonly PG_SPARK213_EXECUTOR_CORES=2
readonly PG_SPARK213_EXECUTOR_MEMORY="3g"
readonly PG_SPARK213_DRIVER_MEMORY="2g"
readonly PG_SPARK_DIST_URI_RE='^s3://[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/artifacts/spark-dist/[A-Za-z0-9._-]+\.tgz$'
readonly PG_SPARK_BOOTSTRAP_STATE="CreateClusterSparkScala213"
readonly PG_SPARK_BOOTSTRAP_KEY="artifacts/spark-dist/bootstrap-spark-scala213.sh"

# pg_spark_runtime <value or empty>: prints scala213 (also for empty) or emr; returns 1 otherwise.
pg_spark_runtime() {
  case "${1:-scala213}" in
    scala213 | emr) printf '%s\n' "${1:-scala213}" ;;
    *) return 1 ;;
  esac
}

# pg_spark_submit_args <runtime> <shuffle partitions>: prints the spark-submit prefix of a Spark step,
# one argument per line (the caller appends --files, --class, the jar, and the job arguments). The emr
# lines are exactly the pre-plan-8 arguments.
pg_spark_submit_args() {
  [[ "$2" =~ ^[1-9][0-9]*$ ]] || return 1
  (($2 <= PG_CAP_SHUFFLE_PARTITIONS)) || return 1
  case "$1" in
    emr)
      printf '%s\n' "spark-submit" "--deploy-mode" "cluster" \
        "--conf" "spark.sql.shuffle.partitions=$2" "--conf" "spark.dynamicAllocation.maxExecutors=4"
      ;;
    scala213)
      printf '%s\n' "$PG_SPARK213_SUBMIT" "--deploy-mode" "cluster" \
        "--conf" "spark.sql.shuffle.partitions=$2" "--conf" "spark.dynamicAllocation.enabled=false" \
        "--num-executors" "$PG_SPARK213_NUM_EXECUTORS" "--executor-cores" "$PG_SPARK213_EXECUTOR_CORES" \
        "--executor-memory" "$PG_SPARK213_EXECUTOR_MEMORY" "--driver-memory" "$PG_SPARK213_DRIVER_MEMORY"
      ;;
    *) return 1 ;;
  esac
}

# pg_definition_has_spark_bootstrap <definition json file> <dist uri>: 0 only when the deployed state
# machine definition has the CreateClusterSparkScala213 state and passes exactly this tarball URI.
pg_definition_has_spark_bootstrap() {
  [[ -f "$1" && "$2" =~ $PG_SPARK_DIST_URI_RE ]] || return 1
  grep -qF "\"$PG_SPARK_BOOTSTRAP_STATE\"" "$1" || return 1
  grep -qF "\"$2\"" "$1"
}

# pg_spark_bootstrap_uri <dist uri>: the bootstrap script URI in the same bucket (fixed key, written by
# Terraform).
pg_spark_bootstrap_uri() {
  [[ "$1" =~ $PG_SPARK_DIST_URI_RE ]] || return 1
  local rest="${1#s3://}"
  printf 's3://%s/%s\n' "${rest%%/*}" "$PG_SPARK_BOOTSTRAP_KEY"
}

# ---- Repair F1: never overwrite a run record ----------------------------------------------------------
# Untracked run records under reports/deployments/ no longer block a run (S1), so a reused record path
# could truncate an earlier, uncommitted record (for example a FAILED one). Refuse an existing path up
# front, and write with noclobber so a file created in between is not overwritten either.

# pg_record_target_ok <path>: 0 when nothing exists at <path> (file, directory, or symlink).
pg_record_target_ok() {
  [[ -n "$1" && ! -e "$1" && ! -L "$1" ]]
}

# pg_write_new_file <path>: copies stdin to <path> only if <path> does not exist yet (noclobber).
pg_write_new_file() {
  (
    set -o noclobber
    cat >"$1"
  )
}

# ---- Phase 15 repair: step IDs and account redaction ------------------------------------------------
# Run A's FAILED record listed "s-<12-digit account ID>" as a step ID: the old pattern s-[A-Z0-9]{8,24}
# matched inside the bucket name scholarchain-dev-samples-<account> in the execution history.
# Step IDs are taken only from key-anchored values, never from bare text:
#   "StepId":"s-..."      the AddStep ResultSelector (modules/workflow/main.tf), successful steps only
#   "StepIds":["s-",...]  the AddJobFlowSteps response (TaskSubmitted output), every submitted step
#   "Id":"s-..."          the DescribeStep payload (TaskFailed cause of a failed step)
# A step that timed out (States.Timeout) carries no ID in its failure event; its TaskSubmitted
# "StepIds" still lists it. In execution history these sit inside escaped JSON strings (\"Id\":\"s-..\"),
# in the execution output they are plain; both are matched. Step IDs are s- plus uppercase letters and
# digits, so a lowercase bucket name such as scholarchain-dev-samples-<account> can never match, and
# the key anchors keep any other s- text out.

# pg_extract_step_ids: stdin is execution output or history JSON; prints unique step IDs in order of
# first appearance.
pg_extract_step_ids() {
  local id_val='\\*"(StepId|Id)\\*"[[:space:]]*:[[:space:]]*\\*"s-[A-Z0-9]{8,24}\\*"'
  local ids_arr='\\*"StepIds\\*"[[:space:]]*:[[:space:]]*\[[^]]*\]'
  grep -oE "$id_val|$ids_arr" | grep -oE 's-[A-Z0-9]{8,24}' | awk '!seen[$0]++' || true
}

# pg_redact_account <12-digit account>: copies stdin to stdout with every occurrence of the account ID
# replaced by xxxxxxxx<last4> (the plan.sh convention). Returns 1 for a malformed account, or if the
# account would still appear in the output.
pg_redact_account() {
  local account="$1" out
  [[ "$account" =~ ^[0-9]{12}$ ]] || return 1
  out="$(sed "s/$account/xxxxxxxx${account:8:4}/g")" || return 1
  if [[ "$out" == *"$account"* ]]; then return 1; fi
  printf '%s\n' "$out"
}

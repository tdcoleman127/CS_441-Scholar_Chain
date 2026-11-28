#!/usr/bin/env bash
# recovery-probe.sh: Phase 15 Experiment F (worker termination and recovery) client-side observer.
# Owner: experiment-engineer. Design: experiments/phase-15/F-failure/plan.yaml (F4_recovery_task_stop).
#
# This script never stops, starts, or changes anything. The HUMAN stops the running API task with
# `aws ecs stop-task` in a second terminal while this script observes:
#   - GET /healthz through the ALB once per second (no API key needed; Router.scala:136-141 serves it
#     without authorization), one CSV row per poll;
#   - read-only ECS samples every --ecs-interval seconds (describe-services counts, list-tasks IDs) with
#     the read-only profile that run-experiment.sh sets in AWS_PROFILE;
#   - at the end, read-only describe-tasks for every task ID seen (created, started, stopping, stopped,
#     stopped reason) and the last 10 service events, before and after.
#
# Usage:
#   bash load-tests/recovery-probe.sh dev --baseline=<s> --wait-outage=<s> --stable=<polls> --max-poll=<s> --ecs-interval=<s>
#       Normally started by scripts/run-experiment.sh <manifest>. Polling starts after a /healthz 200
#       preflight. After --baseline seconds it prints "ARMED" (the human stops the task then). It stops
#       when --stable consecutive 200 polls follow an outage (RECOVERED_STABLE), when no non-200 poll is
#       seen within --wait-outage seconds after ARMED (NO_OUTAGE), or at --max-poll seconds of polling in
#       total (NOT_RECOVERED_AT_CAP). --max-poll is capped at 600 (10 minutes).
#   bash load-tests/recovery-probe.sh --summarize <run-dir>
#       Re-derive the summary on stdout from health.csv, recovery-window.txt, ecs-samples.csv, and
#       ecs-tasks.txt; it must equal summary.txt byte for byte.
#   bash load-tests/recovery-probe.sh --self-test
#       Offline: no network, no AWS. Checks the helpers and the derivation against the committed fixture
#       load-tests/fixtures/recovery-probe-selftest/ (hand-computed expected values).
#
# Outputs in $SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR (raw unless noted):
#   health.csv            utc,seq,http_status,curl_exit,latency_ms  (000 = no HTTP response)
#   ecs-samples.csv       utc,desired,running,pending,task_ids,aws_exit  (task IDs only, ';'-joined)
#   ecs-tasks.txt         task_id, last_status, created_at, started_at, stopping_at, stopped_at,
#                         stopped_reason (tab-separated; AWS timestamps as the CLI printed them)
#   ecs-events-before.txt, ecs-events-after.txt   last 10 service events (created_at TAB message)
#   recovery-window.txt   parameters, poll start, ARMED time, poll end, end_reason
#   summary.txt           derived by the summarize function below
# Account IDs: task ARNs are reduced to their task ID before writing; every AWS text output also has
# 12-digit numbers in ARN context (":<12 digits>:") replaced by ":<account-redacted>:".
# Definitions (summary): client downtime = first 200 after the outage minus first non-200 poll (upper
# bound: minus the last 200 before it); ECS replacement = new task startedAt minus old task stoppingAt.
# Poll resolution is about 1 s, so client times carry about +/- 1 s plus any recorded poll gap.
# Differences against the old task's stoppingAt can be negative or small (for example the ALB starts
# draining the target, deregistration delay 15 s, around the stop request); they are printed as signed
# milliseconds, never clamped. client_downtime ends at the FIRST 200 after the outage; later flaps are
# counted separately (non200_after_recovery).
# Required environment (names only): SCHOLARCHAIN_SMOKE_BASE_URL, SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR,
#   SCHOLARCHAIN_AWS_REGION or AWS_REGION; AWS_PROFILE (the read-only profile, set by run-experiment.sh).
# Exit status: 0 RECOVERED_STABLE; 1 self-test failed; 2 usage or configuration refusal; 3 precondition
# refusal (outputs exist, /healthz not 200); 4 NO_OUTAGE, NOT_RECOVERED_AT_CAP, or INTERRUPTED (all
# outputs and the summary are still written; the run is kept and reported).
# Tools: bash 5, curl, date, sleep, timeout, sed, sort, aws (read-only calls only).

set -Eeuo pipefail
IFS=$'\n\t'
export LC_ALL=C TZ=UTC

readonly SCRIPT_NAME="recovery-probe"
readonly APPROVED_ENVIRONMENTS=("dev")
readonly HARD_MAX_POLL_SECONDS=600
readonly POLL_TIMEOUT_SECONDS=2
readonly AWS_TIMEOUT_SECONDS=25
readonly PREFLIGHT_TIMEOUT_SECONDS=10
readonly SUMMARY_BUDGET_SECONDS=10
# Worst-case time outside --max-poll, phase by phase (review-14 finding 5). Each AWS call is bounded by
# timeout AWS_TIMEOUT_SECONDS; an ECS sample is two calls (describe-services, list-tasks).
#   preflight GET /healthz                       PREFLIGHT_TIMEOUT_SECONDS      10
#   service events before                        1 x AWS_TIMEOUT_SECONDS        25
#   overrun of the last poll past the cap        POLL_TIMEOUT_SECONDS + 1        3
#   draining an ECS sample in flight at the end  2 x AWS_TIMEOUT_SECONDS        50
#   final ECS sample                             2 x AWS_TIMEOUT_SECONDS        50
#   describe-tasks                               1 x AWS_TIMEOUT_SECONDS        25
#   service events after                         1 x AWS_TIMEOUT_SECONDS        25
#   summary derivation (a few GNU date calls)    SUMMARY_BUDGET_SECONDS         10
#   total                                                                      198
# So the worst case is max_poll + 198 s; with --max-poll=600 that is 798 s, inside the manifest's
# max_duration_seconds 900 (102 s of slack before run-experiment.sh's timeout).
readonly FINISH_MARGIN_SECONDS=$((PREFLIGHT_TIMEOUT_SECONDS + AWS_TIMEOUT_SECONDS + POLL_TIMEOUT_SECONDS + 1 +
  2 * AWS_TIMEOUT_SECONDS + 2 * AWS_TIMEOUT_SECONDS + AWS_TIMEOUT_SECONDS + AWS_TIMEOUT_SECONDS + SUMMARY_BUDGET_SECONDS))
readonly HEALTH_HEADER="utc,seq,http_status,curl_exit,latency_ms"
readonly ECS_HEADER="utc,desired,running,pending,task_ids,aws_exit"
readonly TASKS_HEADER=$'task_id\tlast_status\tcreated_at\tstarted_at\tstopping_at\tstopped_at\tstopped_reason'
readonly HEALTH_RE='^([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z),([0-9]{1,6}),([0-9]{3}),([0-9]{1,3}),([0-9]{1,9}\.[0-9]{3})$'
readonly ECS_RE='^([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z),([0-9]{1,4}|n/a),([0-9]{1,4}|n/a),([0-9]{1,4}|n/a),([0-9a-f;]+|none),([0-9]{1,3})$' # ERE bounds stop at 255, so no {1,2000}
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly FIXTURE_DIR="$SCRIPT_DIR/fixtures/recovery-probe-selftest"

STOP_FILE=""
SAMPLER_PID=""
marker() { printf '[%s] %s\n' "$SCRIPT_NAME" "$*"; }
die() {
  local code="$1"
  shift
  printf '[%s] FAIL: %s\n' "$SCRIPT_NAME" "$*" >&2
  exit "$code"
}
cleanup() {
  if [[ -n "$STOP_FILE" ]]; then printf 'stop\n' >"$STOP_FILE" 2>/dev/null || true; fi
  if [[ -n "$SAMPLER_PID" ]]; then wait "$SAMPLER_PID" 2>/dev/null || true; fi
  if [[ -n "$STOP_FILE" ]]; then rm -f -- "$STOP_FILE"; fi
}
trap cleanup EXIT

# ---- Pure helpers (each sets REPLY; covered by --self-test) -------------------------------------------

now_us() {
  local t="${EPOCHREALTIME:-}"
  if [[ -n "$t" ]]; then REPLY="${t/[.,]/}"; else REPLY="$(date -u +%s%6N)"; fi
}
fmt_utc_us() { printf -v REPLY '%(%Y-%m-%dT%H:%M:%S)T.%03dZ' "$(($1 / 1000000))" "$((($1 % 1000000) / 1000))"; }
fmt_utc_ms() { printf -v REPLY '%(%Y-%m-%dT%H:%M:%S)T.%03dZ' "$(($1 / 1000))" "$(($1 % 1000))"; }
curl_time_to_ms3() {
  local t="$1" i f us
  if [[ "$t" =~ ^([0-9]{1,6})([.,]([0-9]+))?$ ]]; then
    i="${BASH_REMATCH[1]}"
    f="${BASH_REMATCH[3]:-0}000000"
    us=$((10#$i * 1000000 + 10#${f:0:6}))
    printf -v REPLY '%d.%03d' "$((us / 1000))" "$((us % 1000))"
  else
    REPLY="0.000"
  fi
}
# "YYYY-MM-DDTHH:MM:SS.mmmZ" -> epoch milliseconds, pure bash (days-from-civil), or -1.
utc_ms_to_epoch_ms() {
  if ! [[ "$1" =~ ^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}):([0-9]{2})\.([0-9]{3})Z$ ]]; then
    REPLY=-1
    return
  fi
  local y=$((10#${BASH_REMATCH[1]})) m=$((10#${BASH_REMATCH[2]})) d=$((10#${BASH_REMATCH[3]}))
  local hh=$((10#${BASH_REMATCH[4]})) mi=$((10#${BASH_REMATCH[5]})) ss=$((10#${BASH_REMATCH[6]})) ms=$((10#${BASH_REMATCH[7]}))
  ((m <= 2)) && y=$((y - 1))
  local era=$((y / 400)) yoe doy doe mp
  yoe=$((y - era * 400))
  if ((m > 2)); then mp=$((m - 3)); else mp=$((m + 9)); fi
  doy=$(((153 * mp + 2) / 5 + d - 1))
  doe=$((yoe * 365 + yoe / 4 - yoe / 100 + doy))
  local days=$((era * 146097 + doe - 719468))
  REPLY=$((((days * 24 + hh) * 60 + mi) * 60 * 1000 + ss * 1000 + ms))
}
# Any ISO-8601 timestamp the AWS CLI prints (offset or Z, fractional seconds) -> epoch ms, or -1 for
# None / empty / unparseable. Uses GNU date (a few calls per summary).
iso_to_epoch_ms() {
  local t="$1" out
  if [[ -z "$t" || "$t" == "None" || "$t" == "none" || "$t" == "n/a" ]]; then
    REPLY=-1
    return
  fi
  [[ "$t" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}[T\ ][0-9:.]+(Z|[+-][0-9]{2}:?[0-9]{2})?$ ]] || {
    REPLY=-1
    return
  }
  if out="$(date -u -d "$t" +%s%3N 2>/dev/null)" && [[ "$out" =~ ^[0-9]+$ ]]; then REPLY="$out"; else REPLY=-1; fi
}
# Task ARN or ID -> task ID (last path segment), lower-case hex only, or empty.
task_id_of() {
  local id="${1##*/}"
  id="${id,,}"
  if [[ "$id" =~ ^[0-9a-f]{8,64}$ ]]; then REPLY="$id"; else REPLY=""; fi
}
# Redact 12-digit account numbers in ARN context (stdin -> stdout).
# Same contexts as run-experiment.sh's fallback redaction (review-14 finding 6): ":<12>:" (ARNs; applied
# twice so adjacent matches are both caught), "<12>.dkr.ecr." (ECR image URIs in task or event text), and
# "scholarchain-...-<12>" (bucket names). Every AWS-derived file this script writes passes through it.
redact_stream() {
  sed -E 's/:[0-9]{12}:/:<account-redacted>:/g; s/:[0-9]{12}:/:<account-redacted>:/g; s/(^|[^0-9])[0-9]{12}(\.dkr\.ecr\.)/\1<account-redacted>\2/g; s/(scholarchain-[a-z0-9-]*-)[0-9]{12}([^0-9]|$)/\1<account-redacted>\2/g'
}
ms_or_na() { # a_ms b_ms -> REPLY = b - a, or n/a if either is -1
  if (($1 < 0 || $2 < 0)); then REPLY="n/a"; else REPLY=$(($2 - $1)); fi
}

# ---- Derivation -> summary (stdout) ---------------------------------------------------------------------

summarize() { # run_dir
  local dir="$1" line k v first
  local hcsv="$dir/health.csv" win="$dir/recovery-window.txt" ecs="$dir/ecs-samples.csv" tasks="$dir/ecs-tasks.txt"
  local f
  for f in "$hcsv" "$win" "$ecs" "$tasks"; do
    [[ -f "$f" && ! -L "$f" ]] || {
      printf '[%s] FAIL: summarize: missing %s\n' "$SCRIPT_NAME" "$f" >&2
      return 2
    }
  done
  local -A W=()
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ "$line" == *=* ]] || continue
    W[${line%%=*}]="${line#*=}"
  done <"$win"
  for k in end_reason poll_start_utc poll_end_utc stable_polls; do
    [[ -n "${W[$k]:-}" ]] || {
      printf '[%s] FAIL: summarize: recovery-window.txt lacks %s\n' "$SCRIPT_NAME" "$k" >&2
      return 2
    }
  done

  # health.csv
  local total=0 ok=0 non=0 bad=0 prev_ms=-1 gap_max=0 t_ms
  local last_ok_before="" first_non="" first_ok_after="" after_flaps=0 trailing_ok=0
  local -A ost=()
  first=1
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if ((first)); then
      first=0
      [[ "$line" == "$HEALTH_HEADER" ]] || {
        printf '[%s] FAIL: summarize: health.csv header is not "%s"\n' "$SCRIPT_NAME" "$HEALTH_HEADER" >&2
        return 2
      }
      continue
    fi
    [[ -n "$line" ]] || continue
    if ! [[ "$line" =~ $HEALTH_RE ]]; then
      bad=$((bad + 1))
      continue
    fi
    local ts="${BASH_REMATCH[1]}" st="${BASH_REMATCH[3]}"
    utc_ms_to_epoch_ms "$ts"
    t_ms="$REPLY"
    total=$((total + 1))
    if ((prev_ms >= 0 && t_ms - prev_ms > gap_max)); then gap_max=$((t_ms - prev_ms)); fi
    prev_ms="$t_ms"
    if [[ "$st" == "200" ]]; then
      ok=$((ok + 1))
      trailing_ok=$((trailing_ok + 1))
      if [[ -z "$first_non" ]]; then
        last_ok_before="$ts"
      elif [[ -z "$first_ok_after" ]]; then
        first_ok_after="$ts"
      fi
    else
      non=$((non + 1))
      trailing_ok=0
      if [[ -z "$first_non" ]]; then
        first_non="$ts"
        ost[$st]=$((${ost[$st]:-0} + 1))
      elif [[ -z "$first_ok_after" ]]; then
        ost[$st]=$((${ost[$st]:-0} + 1))
      else
        after_flaps=$((after_flaps + 1))
      fi
    fi
  done <"$hcsv"
  if ((first)); then
    printf '[%s] FAIL: summarize: health.csv is empty (no header)\n' "$SCRIPT_NAME" >&2
    return 2
  fi
  local ost_line="" key
  if ((${#ost[@]} > 0)); then
    while IFS= read -r key; do ost_line+="${ost_line:+,}$key:${ost[$key]}"; done < <(printf '%s\n' "${!ost[@]}" | sort)
  else
    ost_line="none"
  fi
  local e_last=-1 e_non=-1 e_after=-1
  if [[ -n "$last_ok_before" ]]; then
    utc_ms_to_epoch_ms "$last_ok_before"
    e_last="$REPLY"
  fi
  if [[ -n "$first_non" ]]; then
    utc_ms_to_epoch_ms "$first_non"
    e_non="$REPLY"
  fi
  if [[ -n "$first_ok_after" ]]; then
    utc_ms_to_epoch_ms "$first_ok_after"
    e_after="$REPLY"
  fi
  local stable="no"
  [[ -n "$first_ok_after" ]] && ((trailing_ok >= 10#${W[stable_polls]})) && stable="yes"

  # ecs-samples.csv
  local s_ok=0 s_fail=0 s_bad=0 dmin="" dmax="" rmin="" rmax="" initial="" first_seen_new=""
  local -A seen_new=()
  local new_order=""
  first=1
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if ((first)); then
      first=0
      [[ "$line" == "$ECS_HEADER" ]] || {
        printf '[%s] FAIL: summarize: ecs-samples.csv header is not "%s"\n' "$SCRIPT_NAME" "$ECS_HEADER" >&2
        return 2
      }
      continue
    fi
    [[ -n "$line" ]] || continue
    if ! [[ "$line" =~ $ECS_RE ]]; then
      s_bad=$((s_bad + 1))
      continue
    fi
    local sts="${BASH_REMATCH[1]}" sd="${BASH_REMATCH[2]}" sr="${BASH_REMATCH[3]}" sids="${BASH_REMATCH[5]}" sx="${BASH_REMATCH[6]}"
    if [[ "$sx" != "0" || "$sd" == "n/a" || "$sr" == "n/a" ]]; then
      s_fail=$((s_fail + 1))
      continue
    fi
    s_ok=$((s_ok + 1))
    if [[ -z "$dmin" ]] || ((sd < dmin)); then dmin="$sd"; fi
    if [[ -z "$dmax" ]] || ((sd > dmax)); then dmax="$sd"; fi
    if [[ -z "$rmin" ]] || ((sr < rmin)); then rmin="$sr"; fi
    if [[ -z "$rmax" ]] || ((sr > rmax)); then rmax="$sr"; fi
    if [[ -z "$initial" ]]; then
      initial="$sids"
      continue
    fi
    local id
    IFS=';' read -r -a _ids <<<"$sids"
    for id in "${_ids[@]}"; do
      [[ "$id" != "none" && -n "$id" ]] || continue
      [[ ";$initial;" == *";$id;"* ]] && continue
      if [[ -z "${seen_new[$id]:-}" ]]; then
        seen_new[$id]="$sts"
        new_order+="${new_order:+;}$id"
        [[ -n "$first_seen_new" ]] || first_seen_new="$sts"
      fi
    done
  done <"$ecs"

  # ecs-tasks.txt
  local -A T_CREATED=() T_STARTED=() T_STOPPING=() T_STOPPED=() T_REASON=() T_STATUS=()
  first=1
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if ((first)); then
      first=0
      [[ "$line" == "$TASKS_HEADER" ]] || {
        printf '[%s] FAIL: summarize: ecs-tasks.txt header is not the expected tab-separated header\n' "$SCRIPT_NAME" >&2
        return 2
      }
      continue
    fi
    [[ -n "$line" ]] || continue
    local tid tst tcr tsa tsg tsd trs
    IFS=$'\t' read -r tid tst tcr tsa tsg tsd trs <<<"$line"
    [[ "$tid" =~ ^[0-9a-f]{8,64}$ ]] || continue
    T_STATUS[$tid]="$tst"
    iso_to_epoch_ms "$tcr"
    T_CREATED[$tid]="$REPLY"
    iso_to_epoch_ms "$tsa"
    T_STARTED[$tid]="$REPLY"
    iso_to_epoch_ms "$tsg"
    T_STOPPING[$tid]="$REPLY"
    iso_to_epoch_ms "$tsd"
    T_STOPPED[$tid]="$REPLY"
    T_REASON[$tid]="${trs:-None}"
  done <"$tasks"
  local old="" new="" id
  IFS=';' read -r -a _ids <<<"$initial"
  for id in "${_ids[@]}"; do
    if [[ -n "${T_STOPPING[$id]:-}" ]] && ((T_STOPPING[$id] >= 0)); then
      old="$id"
      break
    fi
  done
  local best=-1
  IFS=';' read -r -a _ids <<<"$new_order"
  for id in "${_ids[@]}"; do
    [[ -n "$id" ]] || continue
    if [[ -n "${T_CREATED[$id]:-}" ]] && ((T_CREATED[$id] >= 0)) && ((best < 0 || T_CREATED[$id] < best)); then
      best="${T_CREATED[$id]}"
      new="$id"
    fi
  done
  [[ -n "$new" || -z "$new_order" ]] || new="${new_order%%;*}"
  local o_stopping=-1 o_stopped=-1 n_created=-1 n_started=-1
  if [[ -n "$old" ]]; then
    o_stopping="${T_STOPPING[$old]}"
    o_stopped="${T_STOPPED[$old]:--1}"
  fi
  if [[ -n "$new" ]]; then
    n_created="${T_CREATED[$new]:--1}"
    n_started="${T_STARTED[$new]:--1}"
  fi
  fmt_or_na() { if (($1 < 0)); then REPLY="n/a"; else fmt_utc_ms "$1"; fi; }

  printf 'schema=scholarchain-recovery-probe-summary/v1\n'
  printf 'derivation=load-tests/recovery-probe.sh summarize (health.csv, recovery-window.txt, ecs-samples.csv, ecs-tasks.txt)\n'
  printf 'end_reason=%s\n' "${W[end_reason]}"
  printf 'poll_start_utc=%s\n' "${W[poll_start_utc]}"
  printf 'armed_utc=%s\n' "${W[armed_utc]:-n/a}"
  printf 'poll_end_utc=%s\n' "${W[poll_end_utc]}"
  printf 'polls_total=%s\n' "$total"
  printf 'polls_200=%s\n' "$ok"
  printf 'polls_non200=%s\n' "$non"
  printf 'rows_malformed=%s\n' "$bad"
  printf 'poll_gap_max_ms=%s\n' "$gap_max"
  printf 'last_200_before_outage_utc=%s\n' "${last_ok_before:-n/a}"
  printf 'first_non200_utc=%s\n' "${first_non:-n/a}"
  printf 'first_200_after_outage_utc=%s\n' "${first_ok_after:-n/a}"
  printf 'outage_statuses=%s\n' "$ost_line"
  ms_or_na "$e_non" "$e_after"
  printf 'client_downtime_ms=%s\n' "$REPLY"
  ms_or_na "$e_last" "$e_after"
  printf 'client_downtime_upper_bound_ms=%s\n' "$REPLY"
  printf 'non200_after_recovery=%s\n' "$after_flaps"
  printf 'stable_after_recovery=%s (trailing 200 polls %s, required %s)\n' "$stable" "$trailing_ok" "${W[stable_polls]}"
  printf 'ecs_samples_ok=%s\n' "$s_ok"
  printf 'ecs_samples_failed=%s\n' "$s_fail"
  printf 'ecs_samples_malformed=%s\n' "$s_bad"
  printf 'ecs_desired_min_max=%s/%s\n' "${dmin:-n/a}" "${dmax:-n/a}"
  printf 'ecs_running_min_max=%s/%s\n' "${rmin:-n/a}" "${rmax:-n/a}"
  printf 'ecs_initial_task_ids=%s\n' "${initial:-n/a}"
  printf 'ecs_replacement_task_ids=%s\n' "${new_order:-none}"
  printf 'ecs_replacement_first_seen_utc=%s\n' "${first_seen_new:-n/a}"
  printf 'old_task_id=%s\n' "${old:-n/a}"
  fmt_or_na "$o_stopping"
  printf 'old_task_stopping_utc=%s\n' "$REPLY"
  fmt_or_na "$o_stopped"
  printf 'old_task_stopped_utc=%s\n' "$REPLY"
  printf 'old_task_stopped_reason=%s\n' "${T_REASON[${old:-x}]:-n/a}"
  printf 'new_task_id=%s\n' "${new:-n/a}"
  printf 'new_task_last_status=%s\n' "${T_STATUS[${new:-x}]:-n/a}"
  fmt_or_na "$n_created"
  printf 'new_task_created_utc=%s\n' "$REPLY"
  fmt_or_na "$n_started"
  printf 'new_task_started_utc=%s\n' "$REPLY"
  ms_or_na "$o_stopping" "$e_non"
  printf 'stop_to_first_non200_ms=%s\n' "$REPLY"
  ms_or_na "$o_stopping" "$n_started"
  printf 'ecs_stop_to_new_task_started_ms=%s\n' "$REPLY"
  ms_or_na "$n_started" "$e_after"
  printf 'new_task_started_to_healthz_200_ms=%s\n' "$REPLY"
  ms_or_na "$o_stopping" "$e_after"
  printf 'ecs_stop_to_healthz_200_ms=%s\n' "$REPLY"
}

# ---- Self-test (offline) ------------------------------------------------------------------------------------

self_test() {
  local fails=0 checks=0 got rc tmp
  expect_eq() {
    checks=$((checks + 1))
    if [[ "$2" == "$3" ]]; then
      marker "SELF-TEST PASS $1 = $3"
    else
      marker "SELF-TEST FAIL $1 expected=$2 actual=$3"
      fails=$((fails + 1))
    fi
  }
  utc_ms_to_epoch_ms "2026-01-01T00:00:00.123Z"
  expect_eq epoch_2026 1767225600123 "$REPLY"
  utc_ms_to_epoch_ms "2024-02-29T23:59:59.999Z"
  expect_eq epoch_leap_day 1709251199999 "$REPLY"
  utc_ms_to_epoch_ms "1970-01-01T00:00:00.000Z"
  expect_eq epoch_zero 0 "$REPLY"
  utc_ms_to_epoch_ms "2026-11-27T07:11:54.859Z"
  expect_eq epoch_d_c10_start 1795763514859 "$REPLY"
  utc_ms_to_epoch_ms "garbage"
  expect_eq epoch_bad -1 "$REPLY"
  fmt_utc_ms 1767225600123
  expect_eq fmt_utc_ms 2026-01-01T00:00:00.123Z "$REPLY"
  iso_to_epoch_ms "2025-12-31T18:00:02.400000-06:00"
  expect_eq iso_offset 1767225602400 "$REPLY"
  iso_to_epoch_ms "2026-01-01T00:00:02.400Z"
  expect_eq iso_z 1767225602400 "$REPLY"
  iso_to_epoch_ms "None"
  expect_eq iso_none -1 "$REPLY"
  iso_to_epoch_ms "\$(id)"
  expect_eq iso_refuses_non_timestamp -1 "$REPLY"
  task_id_of "arn:aws:ecs:us-east-1:000000000000:task/scholarchain-dev/0123456789abcdef0123456789abcdef"
  expect_eq task_id_from_arn 0123456789abcdef0123456789abcdef "$REPLY"
  task_id_of "not a task"
  expect_eq task_id_bad "" "$REPLY"
  got="$(printf 'in (target-group arn:aws:elasticloadbalancing:us-east-1:123456789012:targetgroup/x/y)\n' | redact_stream)"
  expect_eq redact_arn_account "in (target-group arn:aws:elasticloadbalancing:us-east-1:<account-redacted>:targetgroup/x/y)" "$got"
  got="$(printf 'image 123456789012.dkr.ecr.us-east-1.amazonaws.com/scholarchain-dev:abc\n' | redact_stream)"
  expect_eq redact_ecr_host "image <account-redacted>.dkr.ecr.us-east-1.amazonaws.com/scholarchain-dev:abc" "$got"
  got="$(printf 's3://scholarchain-dev-artifacts-123456789012/artifacts/x and scholarchain-dev-logs-123456789012\n' | redact_stream)"
  expect_eq redact_bucket_suffix "s3://scholarchain-dev-artifacts-<account-redacted>/artifacts/x and scholarchain-dev-logs-<account-redacted>" "$got"
  got="$(printf 'arn:aws:iam::123456789012:role/r and arn:aws:ecs:us-east-1:123456789012:task/c/0123456789abcdef\n' | redact_stream)"
  expect_eq redact_two_arns "arn:aws:iam::<account-redacted>:role/r and arn:aws:ecs:us-east-1:<account-redacted>:task/c/0123456789abcdef" "$got"
  got="$(printf 'desired 1 running 1 elapsed 123456789012345 ms\n' | redact_stream)"
  expect_eq redact_leaves_plain_numbers "desired 1 running 1 elapsed 123456789012345 ms" "$got"
  # Time budget (review-14 finding 5): 198 s outside polling; 600 + 198 = 798 <= 900 (the manifest's max_duration_seconds).
  expect_eq finish_margin_seconds 198 "$FINISH_MARGIN_SECONDS"
  expect_eq worst_case_fits_manifest yes "$( ((HARD_MAX_POLL_SECONDS + FINISH_MARGIN_SECONDS <= 900)) && echo yes || echo no)"
  curl_time_to_ms3 "0.012345"
  expect_eq curl_time 12.345 "$REPLY"

  local expected_file="$FIXTURE_DIR/summary.expected"
  [[ -f "$expected_file" ]] || die 1 "self-test fixture missing: $expected_file"
  rc=0
  got="$(summarize "$FIXTURE_DIR")" || rc=$?
  expect_eq fixture_summarize_exit 0 "$rc"
  local -a got_lines=() exp_lines=()
  mapfile -t got_lines <<<"$got"
  mapfile -t exp_lines < <(tr -d '\r' <"$expected_file")
  expect_eq fixture_line_count "${#exp_lines[@]}" "${#got_lines[@]}"
  local i
  for ((i = 0; i < ${#exp_lines[@]}; i++)); do
    expect_eq "fixture_line_$((i + 1))" "${exp_lines[i]}" "${got_lines[i]:-<missing>}"
  done

  has_line() {
    local l found="absent"
    while IFS= read -r l; do [[ "$l" == "$3" ]] && found="$3"; done <<<"$2"
    expect_eq "$1" "$3" "$found"
  }
  tmp="$(mktemp -d)"
  cp -- "$FIXTURE_DIR/recovery-window.txt" "$FIXTURE_DIR/ecs-samples.csv" "$tmp/"
  printf '%s\n' "$TASKS_HEADER" >"$tmp/ecs-tasks.txt"
  # Variant: no outage at all.
  printf '%s\n2026-01-01T00:00:00.000Z,1,200,0,50.000\n2026-01-01T00:00:01.000Z,2,200,0,50.000\n' "$HEALTH_HEADER" >"$tmp/health.csv"
  got="$(summarize "$tmp")" || true
  has_line no_outage_first_non200 "$got" "first_non200_utc=n/a"
  has_line no_outage_downtime "$got" "client_downtime_ms=n/a"
  has_line no_outage_stable "$got" "stable_after_recovery=no (trailing 200 polls 2, required 2)"
  has_line no_tasks_old "$got" "old_task_id=n/a"
  has_line no_tasks_new_falls_back_to_sample "$got" "new_task_id=bbbb2222"
  has_line no_tasks_replacement_time "$got" "ecs_stop_to_new_task_started_ms=n/a"
  # Variant: outage never recovers.
  printf '%s\n2026-01-01T00:00:00.000Z,1,200,0,50.000\n2026-01-01T00:00:01.000Z,2,503,0,5.000\n2026-01-01T00:00:02.000Z,3,503,0,5.000\n' "$HEALTH_HEADER" >"$tmp/health.csv"
  got="$(summarize "$tmp")" || true
  has_line not_recovered_after "$got" "first_200_after_outage_utc=n/a"
  has_line not_recovered_statuses "$got" "outage_statuses=503:2"
  has_line not_recovered_downtime "$got" "client_downtime_ms=n/a"
  # Wrong header: refused with status 2.
  printf 'utc,status\n' >"$tmp/health.csv"
  rc=0
  summarize "$tmp" >/dev/null 2>&1 || rc=$?
  expect_eq wrong_header_refused 2 "$rc"
  rm -rf -- "$tmp"

  if ((fails > 0)); then
    marker "SELF-TEST RESULT status=FAILED checks=$checks failures=$fails"
    exit 1
  fi
  marker "SELF-TEST RESULT status=PASSED checks=$checks failures=0"
}

# ---- Observation mode ----------------------------------------------------------------------------------------

ecs_sample() { # -> one ecs-samples.csv row on stdout (read-only describe-services and list-tasks)
  local counts arns rc=0 d="n/a" r="n/a" p="n/a" ids="" a
  counts="$(timeout "$AWS_TIMEOUT_SECONDS" aws ecs describe-services --cluster "$CLUSTER" --services "$SERVICE" \
    --region "$REGION" --query 'services[0].[desiredCount,runningCount,pendingCount]' --output text 2>/dev/null)" || rc=$?
  if ((rc == 0)); then
    IFS=$'\t' read -r d r p <<<"$counts" || true
    [[ "$d" =~ ^[0-9]{1,4}$ && "$r" =~ ^[0-9]{1,4}$ && "$p" =~ ^[0-9]{1,4}$ ]] || {
      d="n/a" r="n/a" p="n/a" rc=98
    }
  fi
  if ((rc == 0)); then
    arns="$(timeout "$AWS_TIMEOUT_SECONDS" aws ecs list-tasks --cluster "$CLUSTER" --service-name "$SERVICE" \
      --desired-status RUNNING --region "$REGION" --query 'taskArns' --output text 2>/dev/null)" || rc=$?
    if ((rc == 0)); then
      local -a list=()
      IFS=$' \t\n' read -r -d '' -a list <<<"$arns" || true
      for a in "${list[@]}"; do
        task_id_of "$a"
        [[ -n "$REPLY" ]] && ids+="${ids:+;}$REPLY"
      done
      if [[ -n "$ids" ]]; then ids="$(printf '%s\n' "${ids//;/$'\n'}" | sort | paste -sd ';' -)"; fi
    fi
  fi
  now_us
  fmt_utc_us "$REPLY"
  # The row holds only validated counts and hex task IDs; it still goes through the redaction so that
  # every AWS-derived file is redacted the same way (health.csv and recovery-window.txt hold no AWS text).
  printf '%s,%s,%s,%s,%s,%s\n' "$REPLY" "$d" "$r" "$p" "${ids:-none}" "$rc" | redact_stream
}

sampler_loop() { # background: one ECS sample every ECS_INTERVAL seconds until STOP_FILE is non-empty
  while :; do
    ecs_sample >>"$OUT/ecs-samples.csv"
    local i
    for ((i = 0; i < ECS_INTERVAL; i++)); do
      [[ -s "$STOP_FILE" ]] && return 0
      sleep 1
    done
    [[ -s "$STOP_FILE" ]] && return 0
  done
}

capture_events() { # file
  local rc=0 out
  out="$(timeout "$AWS_TIMEOUT_SECONDS" aws ecs describe-services --cluster "$CLUSTER" --services "$SERVICE" \
    --region "$REGION" --query 'services[0].events[:10].[createdAt,message]' --output text 2>/dev/null)" || rc=$?
  {
    printf '# aws ecs describe-services events[:10] (read-only); aws_exit=%s; captured_utc=' "$rc"
    now_us
    fmt_utc_us "$REPLY"
    printf '%s\n' "$REPLY"
    printf '%s\n' "$out" | redact_stream
  } >"$1"
}

capture_tasks() { # space-separated task IDs -> ecs-tasks.txt
  local ids="$1" rc=0 out line arn rest
  printf '%s\n' "$TASKS_HEADER" >"$OUT/ecs-tasks.txt"
  [[ -n "$ids" ]] || return 0
  local -a idarr=()
  IFS=' ' read -r -a idarr <<<"$ids"
  out="$(timeout "$AWS_TIMEOUT_SECONDS" aws ecs describe-tasks --cluster "$CLUSTER" --tasks "${idarr[@]}" --region "$REGION" \
    --query 'tasks[].[taskArn,lastStatus,createdAt,startedAt,stoppingAt,stoppedAt,stoppedReason]' --output text 2>/dev/null)" || rc=$?
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    arn="${line%%$'\t'*}"
    rest="${line#*$'\t'}"
    task_id_of "$arn"
    [[ -n "$REPLY" ]] || continue
    printf '%s\t%s\n' "$REPLY" "$rest"
  done <<<"$out" | redact_stream >>"$OUT/ecs-tasks.txt"
  marker "ECS describe-tasks aws_exit=$rc ids=$ids"
}

run_observe() {
  local env_name="$1" a approved=0 e
  shift
  for e in "${APPROVED_ENVIRONMENTS[@]}"; do [[ "$env_name" == "$e" ]] && approved=1; done
  ((approved)) || die 2 "environment '$env_name' is not approved (approved: dev)"
  local baseline="" wait_outage="" stable="" max_poll="" ecs_int=""
  for a in "$@"; do
    case "$a" in
      --baseline=*) [[ -z "$baseline" ]] || die 2 "--baseline given twice" && baseline="${a#*=}" ;;
      --wait-outage=*) [[ -z "$wait_outage" ]] || die 2 "--wait-outage given twice" && wait_outage="${a#*=}" ;;
      --stable=*) [[ -z "$stable" ]] || die 2 "--stable given twice" && stable="${a#*=}" ;;
      --max-poll=*) [[ -z "$max_poll" ]] || die 2 "--max-poll given twice" && max_poll="${a#*=}" ;;
      --ecs-interval=*) [[ -z "$ecs_int" ]] || die 2 "--ecs-interval given twice" && ecs_int="${a#*=}" ;;
      *) die 2 "unknown argument: $a" ;;
    esac
  done
  [[ "$baseline" =~ ^[1-9][0-9]?$ ]] || die 2 "--baseline=<1..99 s> is required"
  [[ "$wait_outage" =~ ^[1-9][0-9]{0,2}$ ]] || die 2 "--wait-outage=<s> is required"
  [[ "$stable" =~ ^[1-9][0-9]{0,2}$ ]] || die 2 "--stable=<polls> is required"
  [[ "$max_poll" =~ ^[1-9][0-9]{0,2}$ ]] || die 2 "--max-poll=<s> is required"
  [[ "$ecs_int" =~ ^[1-9][0-9]?$ ]] || die 2 "--ecs-interval=<s> is required"
  ((max_poll <= HARD_MAX_POLL_SECONDS)) || die 2 "--max-poll=$max_poll exceeds the 10-minute cap ($HARD_MAX_POLL_SECONDS)"
  ((baseline + wait_outage <= max_poll)) || die 2 "--baseline + --wait-outage must not exceed --max-poll"
  ((stable <= 120 && ecs_int >= 5)) || die 2 "--stable must be <= 120 and --ecs-interval >= 5"
  local cap_d="${SCHOLARCHAIN_EXPERIMENT_MAX_DURATION_SECONDS:-$((HARD_MAX_POLL_SECONDS + FINISH_MARGIN_SECONDS))}"
  [[ "$cap_d" =~ ^[1-9][0-9]{0,4}$ ]] || die 2 "SCHOLARCHAIN_EXPERIMENT_MAX_DURATION_SECONDS is not a positive integer"
  ((max_poll + FINISH_MARGIN_SECONDS <= cap_d)) ||
    die 2 "max-poll $max_poll + ${FINISH_MARGIN_SECONDS}s margin exceeds max_duration_seconds $cap_d"
  ECS_INTERVAL="$ecs_int"
  local tool
  for tool in curl date sleep timeout sed sort paste aws; do command -v "$tool" >/dev/null 2>&1 || die 2 "required tool not found on PATH: $tool"; done
  REGION="${SCHOLARCHAIN_AWS_REGION:-${AWS_REGION:-}}"
  [[ "$REGION" =~ ^[a-z]{2}(-[a-z]+)+-[0-9]$ ]] || die 2 "SCHOLARCHAIN_AWS_REGION (or AWS_REGION) is unset or invalid"
  BASE_URL="${SCHOLARCHAIN_SMOKE_BASE_URL:-}"
  BASE_URL="${BASE_URL%/}"
  [[ "$BASE_URL" =~ ^http://scholarchain-${env_name}-api-[A-Za-z0-9-]+\.${REGION}\.elb\.amazonaws\.com$ ]] ||
    die 2 "SCHOLARCHAIN_SMOKE_BASE_URL must be the dev ALB URL"
  CLUSTER="scholarchain-$env_name"
  SERVICE="scholarchain-$env_name-api"
  OUT="${SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR:-}"
  [[ -n "$OUT" ]] || die 2 "SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR is not set (run-experiment.sh sets it)"
  [[ -d "$OUT" && ! -L "$OUT" ]] || die 3 "output directory missing or a symlink: $OUT"
  local f
  for f in health.csv ecs-samples.csv ecs-tasks.txt ecs-events-before.txt ecs-events-after.txt recovery-window.txt summary.txt; do
    [[ ! -e "$OUT/$f" ]] || die 3 "output file already exists; refusing to overwrite: $OUT/$f"
  done
  marker "ENV environment=$env_name region=$REGION base_url=$BASE_URL cluster=$CLUSTER service=$SERVICE aws_profile=${AWS_PROFILE:-unset} baseline=$baseline wait_outage=$wait_outage stable=$stable max_poll=$max_poll ecs_interval=$ecs_int"
  local hc
  hc="$(curl --silent --max-time "$PREFLIGHT_TIMEOUT_SECONDS" --connect-timeout "$PREFLIGHT_TIMEOUT_SECONDS" --output /dev/null --write-out '%{http_code}' "$BASE_URL/healthz" 2>/dev/null || true)"
  [[ "$hc" == "200" ]] || die 3 "preflight GET /healthz returned ${hc:-none}; refusing (the service must be healthy before the stop)"
  marker "PREFLIGHT healthz=200"

  capture_events "$OUT/ecs-events-before.txt"
  printf '%s\n' "$ECS_HEADER" >"$OUT/ecs-samples.csv"
  printf '%s\n' "$HEALTH_HEADER" >"$OUT/health.csv"
  STOP_FILE="$(mktemp)"
  sampler_loop &
  SAMPLER_PID="$!"

  local end_reason="" seq=0 armed=0 outage=0 consecutive=0
  local interrupted=0
  trap 'interrupted=1' INT TERM
  now_us
  local start_us=$(((REPLY / 1000) * 1000)) armed_us=0 next_us
  local arm_at=$((start_us + baseline * 1000000)) cap_at=$((start_us + max_poll * 1000000))
  fmt_utc_us "$start_us"
  local poll_start_utc="$REPLY" armed_utc="n/a"
  marker "POLL start_utc=$poll_start_utc (baseline ${baseline}s before ARMED)"
  next_us="$start_us"
  while :; do
    now_us
    local t="$REPLY"
    if ((interrupted)); then
      end_reason="INTERRUPTED"
      break
    fi
    if ((t >= cap_at)); then
      if ((outage)); then end_reason="NOT_RECOVERED_AT_CAP"; else end_reason="NO_OUTAGE"; fi
      break
    fi
    if ((!armed && t >= arm_at)); then
      armed=1
      armed_us="$t"
      fmt_utc_us "$t"
      armed_utc="$REPLY"
      marker "ARMED utc=$armed_utc: stop the API task now (F plan step), then wait"
    fi
    if ((armed && !outage && t - armed_us >= wait_outage * 1000000)); then
      end_reason="NO_OUTAGE"
      break
    fi
    seq=$((seq + 1))
    fmt_utc_us "$t"
    local ts="$REPLY" res rc=0 code tt
    res="$(curl --silent --max-time "$POLL_TIMEOUT_SECONDS" --connect-timeout "$POLL_TIMEOUT_SECONDS" --output /dev/null \
      --write-out '%{http_code} %{time_total}' "$BASE_URL/healthz" 2>/dev/null)" || rc=$?
    code="${res%% *}"
    tt="${res##* }"
    [[ "$code" =~ ^[0-9]{3}$ ]] || code="000"
    curl_time_to_ms3 "$tt"
    printf '%s,%s,%s,%s,%s\n' "$ts" "$seq" "$code" "$((rc > 999 ? 999 : rc))" "$REPLY" >>"$OUT/health.csv"
    if [[ "$code" == "200" ]]; then
      if ((outage)); then consecutive=$((consecutive + 1)); fi
    else
      if ((!outage)); then marker "OUTAGE first non-200 at $ts (status $code)"; fi
      outage=1
      consecutive=0
    fi
    if ((outage && consecutive == 1 && code == 200)); then marker "RECOVERED first 200 after the outage at $ts"; fi
    if ((outage && consecutive >= stable)); then
      end_reason="RECOVERED_STABLE"
      break
    fi
    next_us=$((next_us + 1000000))
    now_us
    if ((REPLY < next_us)); then
      local wait_us=$((next_us - REPLY))
      sleep "$((wait_us / 1000000)).$(printf '%06d' $((wait_us % 1000000)))"
    else
      next_us="$REPLY"
    fi
  done
  trap - INT TERM
  now_us
  fmt_utc_us "$REPLY"
  local poll_end_utc="$REPLY"
  marker "POLL end_utc=$poll_end_utc end_reason=$end_reason polls=$seq"

  printf 'stop\n' >"$STOP_FILE"
  wait "$SAMPLER_PID" 2>/dev/null || true
  SAMPLER_PID=""
  ecs_sample >>"$OUT/ecs-samples.csv"
  local all_ids
  all_ids="$(tail -n +2 "$OUT/ecs-samples.csv" | cut -d, -f5 | tr ';' '\n' | grep -v -x -e none -e '' | sort -u | paste -sd ' ' - || true)"
  capture_tasks "$all_ids"
  capture_events "$OUT/ecs-events-after.txt"
  {
    printf 'schema=scholarchain-recovery-probe-window/v1\n'
    printf 'environment=%s\n' "$env_name"
    printf 'cluster=%s\n' "$CLUSTER"
    printf 'service=%s\n' "$SERVICE"
    printf 'baseline_seconds=%s\n' "$baseline"
    printf 'wait_outage_seconds=%s\n' "$wait_outage"
    printf 'stable_polls=%s\n' "$stable"
    printf 'max_poll_seconds=%s\n' "$max_poll"
    printf 'ecs_interval_seconds=%s\n' "$ecs_int"
    printf 'poll_timeout_seconds=%s\n' "$POLL_TIMEOUT_SECONDS"
    printf 'poll_start_utc=%s\n' "$poll_start_utc"
    printf 'armed_utc=%s\n' "$armed_utc"
    printf 'poll_end_utc=%s\n' "$poll_end_utc"
    printf 'end_reason=%s\n' "$end_reason"
  } >"$OUT/recovery-window.txt"
  summarize "$OUT" >"$OUT/summary.txt" || die 4 "summary derivation failed; raw files kept"
  local line
  while IFS= read -r line; do marker "SUMMARY $line"; done <"$OUT/summary.txt"
  if [[ "$end_reason" != "RECOVERED_STABLE" ]]; then
    marker "RESULT status=$end_reason (outputs kept)"
    exit 4
  fi
  marker "RESULT status=COMPLETED end_reason=RECOVERED_STABLE"
}

# ---- Entry point ------------------------------------------------------------------------------------------------

if [[ $# -lt 1 ]]; then
  printf 'usage: bash load-tests/recovery-probe.sh dev --baseline=<s> --wait-outage=<s> --stable=<polls> --max-poll=<s> --ecs-interval=<s>\n' >&2
  printf '       bash load-tests/recovery-probe.sh --summarize <run-dir>\n' >&2
  printf '       bash load-tests/recovery-probe.sh --self-test\n' >&2
  exit 2
fi
case "$1" in
  --self-test)
    [[ $# -eq 1 ]] || die 2 "--self-test takes no other argument"
    self_test
    ;;
  --summarize)
    [[ $# -eq 2 ]] || die 2 "--summarize takes exactly one run directory"
    rc=0
    summarize "$2" || rc=$?
    exit "$rc"
    ;;
  *) run_observe "$@" ;;
esac

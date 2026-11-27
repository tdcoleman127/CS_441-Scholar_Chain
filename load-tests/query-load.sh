#!/usr/bin/env bash
# query-load.sh: Phase 15 Experiment D client-side query load against the dev ScholarChain API.
# Owner: experiment-engineer. Design: experiments/phase-15/D-query-load/plan.yaml (load_generator_to_write).
#
# Usage:
#   bash load-tests/query-load.sh dev --clients=<n> --duration=<s> --warmup=<s>
#       Normally started by scripts/run-experiment.sh <manifest>, which passes "dev" first and sets
#       SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR and the caps below.
#   bash load-tests/query-load.sh --summarize <run-dir>
#       Re-derive the summary from <run-dir>/requests.csv and <run-dir>/load-window.txt and print it
#       on stdout. The output must equal <run-dir>/summary.txt byte for byte (reproducibility check).
#   bash load-tests/query-load.sh --self-test
#       Offline. No network, no AWS, no API key. Checks the helpers and the summary derivation
#       against the committed fixture load-tests/fixtures/query-load-selftest/ (hand-computed
#       expected values). Exit 0 only if every check passes.
#
# Load mode: <clients> worker loops each send POST /v1/query back to back, with the bounded body of
# scripts/smoke-test.sh check 4 (synchronous, retrieval graphLimit 5, maxPathDepth 2, vectorLimit 5) but
# the question "Who are the coauthors of Alice Adams?" (a LocalFixture researcher; see QUESTION below),
# and a fresh Idempotency-Key per request. The first <warmup> seconds are the warm-up; workers start no
# request at or after warm-up + <duration>.
# One CSV row per request, written to $SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR:
#   requests.csv      utc_start,worker,http_status,error_code,answer_status,latency_ms   (raw; never edited)
#                     utc_start  request start, UTC, millisecond resolution
#                     http_status  3 digits; 000 = transport failure (no HTTP response)
#                     error_code   the API "error" code of a non-2xx body (ApiError.scala), CURL_<exit>
#                                  for a transport failure, empty otherwise
#                     answer_status  for 2xx: the top-level "status" of the answer body (ANSWERED,
#                                  ABSTAINED, REFUSED; Presenter.scala), or UNPARSED if it is not found in
#                                  the first 4096 bytes; n/a for every non-2xx row
#                     latency_ms   curl time_total, milliseconds with 3 decimals
#   load-window.txt   clients, warm-up, duration, and the UTC load and measurement window (raw). The
#                     measurement end is min(planned end, actual load end rounded up to the millisecond),
#                     never before the measurement start, so an interrupted run is summarized over the
#                     time it actually ran; planned_measure_end_utc keeps the planned end.
#   summary.txt       derived from the two files above by the summarize function in this file
# Summary: count, throughput, error rates, 429 kept separate from 5xx and from transport failures,
# answer-status counts among 2xx rows (answered, abstained, other), and p50/p95/p99 latency by nearest
# rank (rank = ceil(p/100 * N), no interpolation), for all measured requests and for 2xx only. Warm-up
# rows and rows at or after the window end are excluded. A row whose answer_status disagrees with its
# status class (a value on a non-2xx row, n/a on a 2xx row) counts as malformed.
#
# Required environment (names only):
#   SCHOLARCHAIN_SMOKE_BASE_URL   the dev ALB URL (terraform output runtime.alb_base_url)
#   SCHOLARCHAIN_SMOKE_API_KEY    plaintext API key with query:write. Never printed, never on a command
#                                 line: written once with the printf builtin into a mode-600 header
#                                 file in a private temp directory, passed to curl as -H @file, then
#                                 unset so that no child process inherits it. The temp directory is
#                                 removed on exit.
#   SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR  an existing directory without requests.csv, summary.txt, or
#                                 load-window.txt (run-experiment.sh creates a fresh one per run)
#   SCHOLARCHAIN_AWS_REGION or AWS_REGION (run-experiment.sh sets AWS_REGION)
# Caps (refused, never clipped):
#   clients  <= SCHOLARCHAIN_EXPERIMENT_MAX_CONCURRENCY (manifest max_concurrency) and <= 10
#   warmup + duration + 20 s request limit + 15 s margin <= SCHOLARCHAIN_EXPERIMENT_MAX_DURATION_SECONDS
#            (manifest max_duration_seconds); duration <= 300; warmup <= 120
#   When run outside run-experiment.sh and the two variables are unset, the built-in caps 10 and 300 apply.
#
# Exit status: 0 load run complete (429 and 5xx responses are measurements, not script failures) or
# self-test passed; 1 self-test failed; 2 usage or configuration refusal; 3 precondition refusal (output
# files exist, GET /healthz not 200); 4 interrupted or a worker failed (requests.csv, load-window.txt,
# and summary.txt are still written from whatever was collected, with load_status recording why).
# Tools: bash 5, curl, date, sort, mktemp, chmod (no new dependency).

set -Eeuo pipefail
IFS=$'\n\t'
export LC_ALL=C TZ=UTC

readonly SCRIPT_NAME="query-load"
readonly APPROVED_ENVIRONMENTS=("dev")
readonly HARD_MAX_CLIENTS=10 # design levels 1, 5, 10; raising it is a new manifest and a human escalation
readonly HARD_MAX_DURATION_SECONDS=300
readonly MAX_WARMUP_SECONDS=120
readonly CONNECT_TIMEOUT_SECONDS=10
readonly REQUEST_MAX_TIME_SECONDS=20
readonly FINISH_MARGIN_SECONDS=15
# Alice Adams is a LocalFixture researcher (LocalFixture.scala:51), so fixture mode runs the full answer
# path (QueryApiSuite.scala:8-30: 200 ANSWERED with verified claims). An unknown name would only measure
# the 200 ABSTAINED unknown-researcher early exit (QueryApiSuite.scala:142-150; review-10 finding 1).
readonly QUESTION="Who are the coauthors of Alice Adams?"
readonly QUERY_BODY="{\"question\": \"$QUESTION\", \"mode\": \"synchronous\", \"retrieval\": {\"graphLimit\": 5, \"maxPathDepth\": 2, \"vectorLimit\": 5}}"
readonly CSV_HEADER="utc_start,worker,http_status,error_code,answer_status,latency_ms"
readonly ROW_RE='^([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z),([0-9]{1,3}),([0-9]{3}),([A-Z0-9_]{0,64}),(n/a|[A-Z_]{1,32}),([0-9]{1,9})\.([0-9]{3})$'
readonly BODY_READ_LIMIT=4096
readonly UTC_MS_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z$'
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly FIXTURE_DIR="$SCRIPT_DIR/fixtures/query-load-selftest"

WORK_DIR=""
PIDS=()
marker() { printf '[%s] %s\n' "$SCRIPT_NAME" "$*"; }
die() {
  local code="$1"
  shift
  printf '[%s] FAIL: %s\n' "$SCRIPT_NAME" "$*" >&2
  exit "$code"
}
cleanup() {
  if [[ -n "$WORK_DIR" && -d "$WORK_DIR" ]]; then rm -rf -- "$WORK_DIR"; fi
}
trap cleanup EXIT

# ---- Pure helpers (each sets REPLY; covered by --self-test) ----------------------------------------

# Current time in integer microseconds since the epoch. EPOCHREALTIME (bash 5) needs no fork; LC_ALL=C
# fixes its decimal separator. Fallback: date.
now_us() {
  local t="${EPOCHREALTIME:-}"
  if [[ -n "$t" ]]; then REPLY="${t/[.,]/}"; else REPLY="$(date -u +%s%6N)"; fi
}
# Integer microseconds -> "YYYY-MM-DDTHH:MM:SS.mmmZ" (UTC, truncated to the millisecond).
fmt_utc_us() {
  local us="$1"
  printf -v REPLY '%(%Y-%m-%dT%H:%M:%S)T.%03dZ' "$((us / 1000000))" "$(((us % 1000000) / 1000))"
}
# curl time_total ("0.123456" seconds) -> integer microseconds, or -1 if unparseable.
curl_time_to_us() {
  local t="$1" i f
  if [[ "$t" =~ ^([0-9]{1,6})([.,]([0-9]+))?$ ]]; then
    i="${BASH_REMATCH[1]}"
    f="${BASH_REMATCH[3]:-0}000000"
    f="${f:0:6}"
    REPLY=$((10#$i * 1000000 + 10#$f))
  else
    REPLY=-1
  fi
}
# Integer microseconds -> milliseconds with 3 decimals ("123.456").
us_to_ms3() { printf -v REPLY '%d.%03d' "$(($1 / 1000))" "$(($1 % 1000))"; }
# num/den rounded half up to 4 decimals, or n/a when den is 0.
ratio4() {
  if (($2 == 0)); then
    REPLY="n/a"
    return
  fi
  local q=$((($1 * 20000 + $2) / ($2 * 2)))
  printf -v REPLY '%d.%04d' "$((q / 10000))" "$((q % 10000))"
}
# count requests over window_ms -> requests per second rounded half up to 3 decimals.
rps3() {
  if (($2 == 0)); then
    REPLY="n/a"
    return
  fi
  local q=$((($1 * 2000000 + $2) / ($2 * 2)))
  printf -v REPLY '%d.%03d' "$((q / 1000))" "$((q % 1000))"
}
# Top-level answer "status" of a response body text -> REPLY (ANSWERED, ABSTAINED, ...), or UNPARSED.
# QueryResponse has exactly one "status" key, its third field (ApiModels.scala:61-64). Bash takes the
# leftmost match; the key must be exactly "status" in quotes, so "overallStatus", "verificationStatus",
# and JSON-escaped text such as \"status\" inside a string value do not match.
parse_answer_status() {
  if [[ "$1" =~ \"status\"[[:space:]]*:[[:space:]]*\"([A-Z_]{1,32})\" ]]; then
    REPLY="${BASH_REMATCH[1]}"
  else
    REPLY="UNPARSED"
  fi
}
# Answer status of a response body file (first BODY_READ_LIMIT bytes) -> REPLY.
answer_status_of_file() {
  local text=""
  if [[ -f "$1" ]]; then IFS= read -r -d '' -n "$BODY_READ_LIMIT" text <"$1" || true; fi
  parse_answer_status "$text"
}
# Measurement end actually used, in microseconds: the load end rounded up to the millisecond, capped at
# the planned end, and never before the measurement start (interrupted during the warm-up -> 0 ms window).
effective_end_us() { # measure_start_us planned_end_us load_end_us
  local e=$(((($3 + 999) / 1000) * 1000))
  ((e <= $2)) || e=$2
  ((e >= $1)) || e=$1
  REPLY=$e
}
# Nearest-rank percentile of an ascending integer array (microseconds) -> ms3, or n/a when empty.
pct_nearest_rank() { # p array_name
  local -n _pct_arr="$2"
  local n=${#_pct_arr[@]} r
  if ((n == 0)); then
    REPLY="n/a"
    return
  fi
  r=$((($1 * n + 99) / 100))
  ((r >= 1)) || r=1
  us_to_ms3 "${_pct_arr[r - 1]}"
}

# ---- Derivation: requests.csv + load-window.txt -> summary (stdout) ----------------------------------

summarize() { # run_dir
  local dir="$1" k v line
  local csv="$dir/requests.csv" win="$dir/load-window.txt"
  [[ -f "$csv" && ! -L "$csv" ]] || {
    printf '[%s] FAIL: summarize: missing %s\n' "$SCRIPT_NAME" "$csv" >&2
    return 2
  }
  [[ -f "$win" && ! -L "$win" ]] || {
    printf '[%s] FAIL: summarize: missing %s\n' "$SCRIPT_NAME" "$win" >&2
    return 2
  }
  local -A W=()
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ -n "$line" ]] || continue
    k="${line%%=*}"
    v="${line#*=}"
    W[$k]="$v"
  done <"$win"
  for k in clients warmup_seconds duration_seconds measure_start_utc measure_end_utc measure_window_ms load_status; do
    [[ -n "${W[$k]:-}" ]] || {
      printf '[%s] FAIL: summarize: load-window.txt lacks %s\n' "$SCRIPT_NAME" "$k" >&2
      return 2
    }
  done
  local mstart="${W[measure_start_utc]}" mend="${W[measure_end_utc]}" wms="${W[measure_window_ms]}"
  if ! [[ "$mstart" =~ $UTC_MS_RE && "$mend" =~ $UTC_MS_RE && "$wms" =~ ^(0|[1-9][0-9]{0,8})$ ]]; then
    printf '[%s] FAIL: summarize: invalid measurement window in load-window.txt\n' "$SCRIPT_NAME" >&2
    return 2
  fi

  local first=1 rows=0 bad=0 warm=0 after=0 count=0
  local s2=0 s429=0 s5=0 s4o=0 sother=0 strans=0 status code ans lat ts
  local a_ok=0 a_abs=0 a_other=0
  local -A codes=() answers=()
  local -a all=() ok=()
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if ((first)); then
      first=0
      [[ "$line" == "$CSV_HEADER" ]] || {
        printf '[%s] FAIL: summarize: requests.csv header is not "%s"\n' "$SCRIPT_NAME" "$CSV_HEADER" >&2
        return 2
      }
      continue
    fi
    [[ -n "$line" ]] || continue
    rows=$((rows + 1))
    if ! [[ "$line" =~ $ROW_RE ]]; then
      bad=$((bad + 1))
      continue
    fi
    ts="${BASH_REMATCH[1]}"
    status="${BASH_REMATCH[3]}"
    code="${BASH_REMATCH[4]}"
    ans="${BASH_REMATCH[5]}"
    lat=$((10#${BASH_REMATCH[6]} * 1000 + 10#${BASH_REMATCH[7]}))
    # answer_status must agree with the status class: a value on 2xx rows, n/a on every other row.
    if [[ "$status" == 2?? ]]; then
      [[ "$ans" != "n/a" ]] || {
        bad=$((bad + 1))
        continue
      }
    elif [[ "$ans" != "n/a" ]]; then
      bad=$((bad + 1))
      continue
    fi
    if [[ "$ts" < "$mstart" ]]; then
      warm=$((warm + 1))
      continue
    fi
    if ! [[ "$ts" < "$mend" ]]; then
      after=$((after + 1))
      continue
    fi
    count=$((count + 1))
    all+=("$lat")
    status=$((10#$status))
    if ((status == 0)); then
      strans=$((strans + 1))
    elif ((status >= 200 && status <= 299)); then
      s2=$((s2 + 1))
      ok+=("$lat")
      answers[$ans]=$((${answers[$ans]:-0} + 1))
      case "$ans" in
        ANSWERED) a_ok=$((a_ok + 1)) ;;
        ABSTAINED) a_abs=$((a_abs + 1)) ;;
        *) a_other=$((a_other + 1)) ;;
      esac
    elif ((status == 429)); then
      s429=$((s429 + 1))
    elif ((status >= 500 && status <= 599)); then
      s5=$((s5 + 1))
    elif ((status >= 400 && status <= 499)); then
      s4o=$((s4o + 1))
    else
      sother=$((sother + 1))
    fi
    if [[ -n "$code" ]]; then codes[$code]=$((${codes[$code]:-0} + 1)); fi
  done <"$csv"
  if ((first)); then
    printf '[%s] FAIL: summarize: requests.csv is empty (no header)\n' "$SCRIPT_NAME" >&2
    return 2
  fi

  local -a all_sorted=() ok_sorted=()
  if ((${#all[@]} > 0)); then mapfile -t all_sorted < <(printf '%s\n' "${all[@]}" | sort -n); fi
  if ((${#ok[@]} > 0)); then mapfile -t ok_sorted < <(printf '%s\n' "${ok[@]}" | sort -n); fi
  local codes_line="" key
  if ((${#codes[@]} > 0)); then
    while IFS= read -r key; do
      codes_line+="${codes_line:+,}$key:${codes[$key]}"
    done < <(printf '%s\n' "${!codes[@]}" | sort)
  else
    codes_line="none"
  fi
  local answers_line=""
  if ((${#answers[@]} > 0)); then
    while IFS= read -r key; do
      answers_line+="${answers_line:+,}$key:${answers[$key]}"
    done < <(printf '%s\n' "${!answers[@]}" | sort)
  else
    answers_line="none"
  fi

  printf 'schema=scholarchain-query-load-summary/v1\n'
  printf 'derivation=load-tests/query-load.sh summarize (nearest-rank percentiles; warm-up and post-window rows excluded)\n'
  printf 'load_status=%s\n' "${W[load_status]}"
  printf 'clients=%s\n' "${W[clients]}"
  printf 'warmup_seconds=%s\n' "${W[warmup_seconds]}"
  printf 'duration_seconds=%s\n' "${W[duration_seconds]}"
  printf 'measure_start_utc=%s\n' "$mstart"
  printf 'measure_end_utc=%s\n' "$mend"
  printf 'planned_measure_end_utc=%s\n' "${W[planned_measure_end_utc]:-n/a}"
  printf 'measure_window_ms=%s\n' "$wms"
  printf 'rows_total=%s\n' "$rows"
  printf 'rows_malformed=%s\n' "$bad"
  printf 'rows_excluded_warmup=%s\n' "$warm"
  printf 'rows_excluded_after_end=%s\n' "$after"
  printf 'count=%s\n' "$count"
  rps3 "$count" "$wms"
  printf 'throughput_rps=%s\n' "$REPLY"
  rps3 "$s2" "$wms"
  printf 'throughput_2xx_rps=%s\n' "$REPLY"
  printf 'status_2xx=%s\n' "$s2"
  printf 'status_429=%s\n' "$s429"
  printf 'status_5xx=%s\n' "$s5"
  printf 'status_4xx_other=%s\n' "$s4o"
  printf 'status_other=%s\n' "$sother"
  printf 'transport_errors=%s\n' "$strans"
  printf 'answered_2xx=%s\n' "$a_ok"
  printf 'abstained_2xx=%s\n' "$a_abs"
  printf 'other_answer_2xx=%s\n' "$a_other"
  printf 'answer_statuses=%s\n' "$answers_line"
  ratio4 "$((count - s2))" "$count"
  printf 'error_rate=%s\n' "$REPLY"
  ratio4 "$s429" "$count"
  printf 'rate_429=%s\n' "$REPLY"
  ratio4 "$((s5 + s4o + sother + strans))" "$count"
  printf 'error_rate_excluding_429=%s\n' "$REPLY"
  ratio4 "$s5" "$count"
  printf 'error_rate_5xx=%s\n' "$REPLY"
  local p
  for p in 50 95 99; do
    pct_nearest_rank "$p" all_sorted
    printf 'latency_all_ms_p%s=%s\n' "$p" "$REPLY"
  done
  pct_nearest_rank 100 all_sorted
  printf 'latency_all_ms_max=%s\n' "$REPLY"
  for p in 50 95 99; do
    pct_nearest_rank "$p" ok_sorted
    printf 'latency_2xx_ms_p%s=%s\n' "$p" "$REPLY"
  done
  pct_nearest_rank 100 ok_sorted
  printf 'latency_2xx_ms_max=%s\n' "$REPLY"
  printf 'error_codes=%s\n' "$codes_line"
}

# ---- Self-test (offline) -------------------------------------------------------------------------------

self_test() {
  local fails=0 checks=0 got rc tmp
  expect_eq() { # name expected actual
    checks=$((checks + 1))
    if [[ "$2" == "$3" ]]; then
      marker "SELF-TEST PASS $1 = $3"
    else
      marker "SELF-TEST FAIL $1 expected=$2 actual=$3"
      fails=$((fails + 1))
    fi
  }

  curl_time_to_us "0.123456"
  expect_eq curl_time_dot 123456 "$REPLY"
  curl_time_to_us "1,5"
  expect_eq curl_time_comma 1500000 "$REPLY"
  curl_time_to_us "12"
  expect_eq curl_time_integer 12000000 "$REPLY"
  curl_time_to_us "abc"
  expect_eq curl_time_unparseable -1 "$REPLY"
  us_to_ms3 123456
  expect_eq us_to_ms3 123.456 "$REPLY"
  us_to_ms3 7
  expect_eq us_to_ms3_small 0.007 "$REPLY"
  fmt_utc_us 1767225600123456
  expect_eq fmt_utc_us 2026-01-01T00:00:00.123Z "$REPLY"
  ratio4 1 3
  expect_eq ratio4_round 0.3333 "$REPLY"
  ratio4 2 3
  expect_eq ratio4_round_up 0.6667 "$REPLY"
  rps3 7 3000
  expect_eq rps3_round 2.333 "$REPLY"

  # Fixture: hand-computed expected summary (arithmetic in load-tests/fixtures/query-load-selftest/README.txt).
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
  # Assert that each wanted key=value line is present in the summary text.
  expect_lines() { # check-name prefix, summary text, wanted lines...
    local prefix="$1" text="$2" want l found
    shift 2
    local -a lines=()
    mapfile -t lines <<<"$text"
    for want in "$@"; do
      found="absent"
      for l in "${lines[@]}"; do
        if [[ "$l" == "$want" ]]; then
          found="$want"
          break
        fi
      done
      expect_eq "${prefix}_${want%%=*}" "$want" "$found"
    done
  }
  # The known percentiles and counts, asserted explicitly as well as through the expected file.
  expect_lines fixture_has "$got" latency_all_ms_p50=120.000 latency_all_ms_p95=990.250 \
    latency_all_ms_p99=10000.000 latency_2xx_ms_p50=140.000 latency_2xx_ms_p95=990.250 \
    latency_2xx_ms_p99=990.250 count=20 status_429=6 status_5xx=2 rows_excluded_warmup=3 \
    rows_excluded_after_end=1 rows_malformed=2 answered_2xx=8 abstained_2xx=1 other_answer_2xx=1

  # Answer-status parse on committed response-shaped bodies (synthetic, shaped like QueryResponse).
  answer_status_of_file "$FIXTURE_DIR/body-answered.json"
  expect_eq parse_answered ANSWERED "$REPLY"
  answer_status_of_file "$FIXTURE_DIR/body-abstained.json"
  expect_eq parse_abstained ABSTAINED "$REPLY"
  answer_status_of_file "$FIXTURE_DIR/body-escaped.json"
  expect_eq parse_ignores_overall_and_escaped ABSTAINED "$REPLY"
  answer_status_of_file "$FIXTURE_DIR/body-error.json"
  expect_eq parse_error_body UNPARSED "$REPLY"
  answer_status_of_file "$FIXTURE_DIR/no-such-body.json"
  expect_eq parse_missing_file UNPARSED "$REPLY"

  # Effective measurement end (fixture epoch: 2026-01-01T00:00:10Z = 1767225610 s).
  local ms_us=1767225610000000 pe_us=1767225630000000
  effective_end_us "$ms_us" "$pe_us" 1767225631500000
  expect_eq effective_end_completed "$pe_us" "$REPLY"
  effective_end_us "$ms_us" "$pe_us" 1767225618249500
  expect_eq effective_end_interrupted_ceil_ms 1767225618250000 "$REPLY"
  effective_end_us "$ms_us" "$pe_us" 1767225604000000
  expect_eq effective_end_during_warmup "$ms_us" "$REPLY"

  tmp="$(mktemp -d)"
  write_window() { # load_status effective_end_us -> $tmp/load-window.txt, as run_load writes it
    fmt_utc_us "$2"
    {
      printf 'load_status=%s\nclients=2\nwarmup_seconds=10\nduration_seconds=20\n' "$1"
      printf 'measure_start_utc=2026-01-01T00:00:10.000Z\nplanned_measure_end_utc=2026-01-01T00:00:30.000Z\n'
      printf 'measure_end_utc=%s\nmeasure_window_ms=%s\n' "$REPLY" "$((($2 - ms_us) / 1000))"
    } >"$tmp/load-window.txt"
  }
  # Interrupted at 18.2495 s: window 10.000 to 18.250 (8250 ms); 11 measured rows, 10 after the end.
  cp -- "$FIXTURE_DIR/requests.csv" "$tmp/requests.csv"
  effective_end_us "$ms_us" "$pe_us" 1767225618249500
  write_window INTERRUPTED "$REPLY"
  got="$(summarize "$tmp")" || true
  expect_lines interrupted "$got" load_status=INTERRUPTED measure_end_utc=2026-01-01T00:00:18.250Z \
    measure_window_ms=8250 count=11 rows_excluded_after_end=10 throughput_rps=1.333 \
    throughput_2xx_rps=0.606 status_2xx=5 status_429=5 status_5xx=1 answered_2xx=4 abstained_2xx=1
  # Interrupted during the warm-up: empty window, nothing measured, throughput n/a.
  effective_end_us "$ms_us" "$pe_us" 1767225604000000
  write_window INTERRUPTED "$REPLY"
  got="$(summarize "$tmp")" || true
  expect_lines warmup_interrupted "$got" measure_window_ms=0 count=0 throughput_rps=n/a \
    latency_all_ms_p50=n/a error_rate=n/a

  # One measured row: every percentile equals that row.
  write_window COMPLETED "$pe_us"
  printf '%s\n2026-01-01T00:00:15.000Z,1,200,,ANSWERED,42.000\n' "$CSV_HEADER" >"$tmp/requests.csv"
  got="$(summarize "$tmp")" || true
  expect_lines single_row "$got" count=1 latency_all_ms_p50=42.000 latency_all_ms_p99=42.000 \
    latency_2xx_ms_p95=42.000 error_rate=0.0000 throughput_rps=0.050 answered_2xx=1 \
    answer_statuses=ANSWERED:1
  # Wrong header (the old five-column header included): refused with status 2.
  printf 'utc_start,worker,http_status,error_code,latency_ms\n2026-01-01T00:00:15.000Z,1,200,,42.000\n' >"$tmp/requests.csv"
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

# ---- Load mode ---------------------------------------------------------------------------------------------

worker() { # index end_us header_file run_tag out_csv body_file
  local w="$1" end_us="$2" hdr="$3" tag="$4" out="$5" body="$6"
  local n=0 rc res code tt start lat ts ecode ans
  set +e
  while :; do
    now_us
    start="$REPLY"
    ((start < end_us)) || break
    n=$((n + 1))
    fmt_utc_us "$start"
    ts="$REPLY"
    : >"$body" # builtin truncation: curl writes nothing on an empty body, so no stale body is parsed
    rc=0
    res="$(curl --silent --max-time "$REQUEST_MAX_TIME_SECONDS" --connect-timeout "$CONNECT_TIMEOUT_SECONDS" \
      --output "$body" --write-out '%{http_code} %{time_total}' -X POST -H 'Content-Type: application/json' \
      -H "@$hdr" -H "Idempotency-Key: ql-$tag-w$w-$n" --data "$QUERY_BODY" "$BASE_URL/v1/query" 2>/dev/null)" || rc=$?
    code="${res%% *}"
    tt="${res##* }"
    [[ "$code" =~ ^[0-9]{3}$ ]] || code="000"
    curl_time_to_us "$tt"
    lat="$REPLY"
    ((lat >= 0)) || lat=0
    us_to_ms3 "$lat"
    lat="$REPLY"
    ecode=""
    ans="n/a"
    if [[ "$code" == "000" ]]; then
      ecode="CURL_$rc"
    elif [[ "$code" == 2?? ]]; then
      answer_status_of_file "$body"
      ans="$REPLY"
    elif [[ -f "$body" ]]; then
      local text=""
      IFS= read -r -d '' -n "$BODY_READ_LIMIT" text <"$body" || true
      if [[ "$text" =~ \"error\"[[:space:]]*:[[:space:]]*\"([A-Z_]{1,64})\" ]]; then ecode="${BASH_REMATCH[1]}"; fi
    fi
    printf '%s,%s,%s,%s,%s,%s\n' "$ts" "$w" "$code" "$ecode" "$ans" "$lat"
  done >"$out"
}

run_load() {
  local env_name="$1" a clients="" duration="" warmup=""
  shift
  local approved=0 e
  for e in "${APPROVED_ENVIRONMENTS[@]}"; do [[ "$env_name" == "$e" ]] && approved=1; done
  ((approved)) || die 2 "environment '$env_name' is not approved (approved: dev)"
  for a in "$@"; do
    case "$a" in
      --clients=*) [[ -z "$clients" ]] || die 2 "--clients given twice" && clients="${a#*=}" ;;
      --duration=*) [[ -z "$duration" ]] || die 2 "--duration given twice" && duration="${a#*=}" ;;
      --warmup=*) [[ -z "$warmup" ]] || die 2 "--warmup given twice" && warmup="${a#*=}" ;;
      *) die 2 "unknown argument: $a" ;;
    esac
  done
  [[ "$clients" =~ ^[1-9][0-9]{0,2}$ ]] || die 2 "--clients=<n> is required (integer >= 1)"
  [[ "$duration" =~ ^[1-9][0-9]{0,3}$ ]] || die 2 "--duration=<s> is required (integer >= 1)"
  [[ "$warmup" =~ ^(0|[1-9][0-9]{0,3})$ ]] || die 2 "--warmup=<s> is required (integer >= 0)"
  ((clients <= HARD_MAX_CLIENTS)) || die 2 "--clients=$clients exceeds the built-in cap $HARD_MAX_CLIENTS (human escalation)"
  ((duration <= HARD_MAX_DURATION_SECONDS)) || die 2 "--duration=$duration exceeds the built-in cap $HARD_MAX_DURATION_SECONDS"
  ((warmup <= MAX_WARMUP_SECONDS)) || die 2 "--warmup=$warmup exceeds the built-in cap $MAX_WARMUP_SECONDS"
  local cap_c="${SCHOLARCHAIN_EXPERIMENT_MAX_CONCURRENCY:-$HARD_MAX_CLIENTS}"
  local cap_d="${SCHOLARCHAIN_EXPERIMENT_MAX_DURATION_SECONDS:-$HARD_MAX_DURATION_SECONDS}"
  local cap_src="run-experiment"
  [[ -n "${SCHOLARCHAIN_EXPERIMENT_MAX_CONCURRENCY:-}" && -n "${SCHOLARCHAIN_EXPERIMENT_MAX_DURATION_SECONDS:-}" ]] || cap_src="builtin-or-partial"
  [[ "$cap_c" =~ ^[1-9][0-9]{0,2}$ && "$cap_d" =~ ^[1-9][0-9]{0,4}$ ]] || die 2 "experiment caps are not positive integers"
  ((clients <= cap_c)) || die 2 "--clients=$clients exceeds max_concurrency $cap_c"
  ((warmup + duration + REQUEST_MAX_TIME_SECONDS + FINISH_MARGIN_SECONDS <= cap_d)) ||
    die 2 "warmup $warmup + duration $duration + ${REQUEST_MAX_TIME_SECONDS}s request limit + ${FINISH_MARGIN_SECONDS}s margin exceeds max_duration_seconds $cap_d"

  local tool
  for tool in curl date sort mktemp chmod; do
    command -v "$tool" >/dev/null 2>&1 || die 2 "required tool not found on PATH: $tool"
  done
  local region="${SCHOLARCHAIN_AWS_REGION:-${AWS_REGION:-}}"
  [[ "$region" =~ ^[a-z]{2}(-[a-z]+)+-[0-9]$ ]] || die 2 "SCHOLARCHAIN_AWS_REGION (or AWS_REGION) is unset or invalid"
  BASE_URL="${SCHOLARCHAIN_SMOKE_BASE_URL:-}"
  BASE_URL="${BASE_URL%/}"
  [[ "$BASE_URL" =~ ^http://scholarchain-${env_name}-api-[A-Za-z0-9-]+\.${region}\.elb\.amazonaws\.com$ ]] ||
    die 2 "SCHOLARCHAIN_SMOKE_BASE_URL must be the dev ALB URL (terraform output runtime.alb_base_url)"
  [[ -n "${SCHOLARCHAIN_SMOKE_API_KEY:-}" ]] || die 2 "SCHOLARCHAIN_SMOKE_API_KEY is not set"
  [[ "$SCHOLARCHAIN_SMOKE_API_KEY" =~ ^[!-~]+$ ]] || die 2 "SCHOLARCHAIN_SMOKE_API_KEY has whitespace or control characters"
  local out="${SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR:-}"
  [[ -n "$out" ]] || die 2 "SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR is not set (run-experiment.sh sets it)"
  [[ -d "$out" && ! -L "$out" ]] || die 3 "output directory missing or a symlink: $out"
  local f
  for f in requests.csv summary.txt load-window.txt; do
    [[ ! -e "$out/$f" ]] || die 3 "output file already exists; refusing to overwrite: $out/$f"
  done

  WORK_DIR="$(mktemp -d)"
  chmod 700 "$WORK_DIR"
  local hdr="$WORK_DIR/auth-header"
  (
    umask 077
    printf 'Authorization: Bearer %s\n' "$SCHOLARCHAIN_SMOKE_API_KEY" >"$hdr"
  )
  chmod 600 "$hdr"
  unset SCHOLARCHAIN_SMOKE_API_KEY
  marker "ENV environment=$env_name region=$region base_url=$BASE_URL api_key=(set, not printed) clients=$clients warmup_seconds=$warmup duration_seconds=$duration caps=max_concurrency:$cap_c,max_duration_seconds:$cap_d source=$cap_src"
  marker "BODY $QUERY_BODY"

  local hc
  hc="$(curl --silent --max-time "$REQUEST_MAX_TIME_SECONDS" --connect-timeout "$CONNECT_TIMEOUT_SECONDS" \
    --output /dev/null --write-out '%{http_code}' "$BASE_URL/healthz" 2>/dev/null || true)"
  [[ "$hc" == "200" ]] || die 3 "preflight GET /healthz returned ${hc:-none}; no load sent"
  marker "PREFLIGHT healthz=200"

  now_us
  local start_us=$(((REPLY / 1000) * 1000)) # millisecond-aligned so the UTC string comparison is exact
  local measure_us=$((start_us + warmup * 1000000))
  local end_us=$((measure_us + duration * 1000000))
  local tag
  fmt_utc_us "$start_us"
  local load_start_utc="$REPLY"
  fmt_utc_us "$measure_us"
  local measure_start_utc="$REPLY"
  fmt_utc_us "$end_us"
  local planned_end_utc="$REPLY"
  printf -v tag '%(%Y%m%dT%H%M%S)TZ-%s' "$((start_us / 1000000))" "$$"
  marker "WINDOW load_start_utc=$load_start_utc measure_start_utc=$measure_start_utc planned_measure_end_utc=$planned_end_utc"

  local load_status="COMPLETED"
  interrupted() {
    load_status="INTERRUPTED"
    local p
    for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null || true; done
  }
  trap interrupted INT TERM
  local w
  for ((w = 1; w <= clients; w++)); do
    worker "$w" "$end_us" "$hdr" "$tag" "$WORK_DIR/w$w.csv" "$WORK_DIR/body-$w" &
    PIDS+=("$!")
  done
  local failed_workers=0 p
  for p in "${PIDS[@]}"; do
    wait "$p" || failed_workers=$((failed_workers + 1))
  done
  trap - INT TERM
  if [[ "$load_status" == "COMPLETED" ]] && ((failed_workers > 0)); then load_status="WORKER_FAILED"; fi
  now_us
  local load_end_us="$REPLY"
  fmt_utc_us "$load_end_us"
  local load_end_utc="$REPLY"
  # Review-10 finding 3: an interrupted or failed run is summarized over the time it actually ran.
  effective_end_us "$measure_us" "$end_us" "$load_end_us"
  local eff_end_us="$REPLY"
  fmt_utc_us "$eff_end_us"
  local measure_end_utc="$REPLY"
  local window_ms=$(((eff_end_us - measure_us) / 1000))
  marker "LOAD finished load_end_utc=$load_end_utc status=$load_status failed_workers=$failed_workers measure_end_utc=$measure_end_utc measure_window_ms=$window_ms"

  {
    printf '%s\n' "$CSV_HEADER"
    for ((w = 1; w <= clients; w++)); do
      if [[ -f "$WORK_DIR/w$w.csv" ]]; then cat -- "$WORK_DIR/w$w.csv"; fi
    done | sort
  } >"$out/requests.csv"
  {
    printf 'schema=scholarchain-query-load-window/v1\n'
    printf 'environment=%s\n' "$env_name"
    printf 'load_status=%s\n' "$load_status"
    printf 'clients=%s\n' "$clients"
    printf 'warmup_seconds=%s\n' "$warmup"
    printf 'duration_seconds=%s\n' "$duration"
    printf 'request_max_time_seconds=%s\n' "$REQUEST_MAX_TIME_SECONDS"
    printf 'load_start_utc=%s\n' "$load_start_utc"
    printf 'measure_start_utc=%s\n' "$measure_start_utc"
    printf 'planned_measure_end_utc=%s\n' "$planned_end_utc"
    printf 'measure_end_utc=%s\n' "$measure_end_utc"
    printf 'measure_window_ms=%s\n' "$window_ms"
    printf 'load_end_utc=%s\n' "$load_end_utc"
    printf 'failed_workers=%s\n' "$failed_workers"
    printf 'question=%s\n' "$QUESTION"
  } >"$out/load-window.txt"
  summarize "$out" >"$out/summary.txt" || die 4 "summary derivation failed; raw requests.csv kept"
  marker "OUTPUT requests.csv load-window.txt summary.txt dir=$out"
  while IFS= read -r line; do marker "SUMMARY $line"; done <"$out/summary.txt"
  if [[ "$load_status" != "COMPLETED" ]]; then
    marker "RESULT status=$load_status (outputs kept)"
    exit 4
  fi
  marker "RESULT status=COMPLETED"
}

# ---- Entry point -----------------------------------------------------------------------------------------

if [[ $# -lt 1 ]]; then
  printf 'usage: bash load-tests/query-load.sh dev --clients=<n> --duration=<s> --warmup=<s>\n' >&2
  printf '       bash load-tests/query-load.sh --summarize <run-dir>\n' >&2
  printf '       bash load-tests/query-load.sh --self-test\n' >&2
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
  *)
    run_load "$@"
    ;;
esac

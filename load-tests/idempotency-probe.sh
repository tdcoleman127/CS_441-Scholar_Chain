#!/usr/bin/env bash
# idempotency-probe.sh: Phase 15 Experiment F (idempotency) against the dev ScholarChain API.
# Owner: experiment-engineer. Design: experiments/phase-15/F-failure/plan.yaml (F3_idempotency).
#
# Usage:
#   bash load-tests/idempotency-probe.sh dev --key=auto | --key-from=<experiment id> | --key=<literal key>
#       Normally started by scripts/run-experiment.sh <manifest>, which passes "dev" first and sets
#       SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR and SCHOLARCHAIN_EXPERIMENT_RUN_ID. Key choice (review-14
#       finding 4: the server keeps a key for 24 h, ServiceSettings.scala:28, so a fixed key in a
#       committed manifest could never start fresh on a rerun):
#         --key=auto             key = "f3-" + SCHOLARCHAIN_EXPERIMENT_RUN_ID, unique per run, so every run
#                                (and every rerun) starts with a key the server has never seen. Used by F3.
#         --key-from=<exp id>    reuse the key of the newest sealed run of <exp id>: the r1 key in
#                                experiments/results/<exp id>/<newest run-id>/probe.csv (run IDs sort by their
#                                UTC stamp). Used by F3b to replay F3's key after the task replacement. The
#                                source run directory and key are written to key-source.txt.
#         --key=<literal>        a fixed key (manual use only; no committed manifest uses it).
#       Sends exactly three POST /v1/query requests, about 1 s apart, all with the same Idempotency-Key:
#         r1  body A (question "Who are the coauthors of Alice Adams?", the D body)
#         r2  body A again (same key, same body)
#         r3  body B (same key, question "Which community is Carol Chen in?", otherwise identical)
#   bash load-tests/idempotency-probe.sh --summarize <run-dir>
#       Re-derive the summary from <run-dir>/probe.csv on stdout; it must equal summary.txt byte for byte.
#   bash load-tests/idempotency-probe.sh --self-test
#       Offline: no network, no AWS, no API key. Checks the parsers and the derivation against the
#       committed fixture load-tests/fixtures/idempotency-probe-selftest/ (hand-written expected values).
#
# Expected behaviour, from the code (recorded as the comparison, never as the result):
#   - Router.scala:100-104 accepts an Idempotency-Key of 1..128 [A-Za-z0-9._:-]; Router.scala:113 adds
#     the response header "Idempotent-Replayed: true" to a replayed reply.
#   - QueryService.scala:139-144: same principal + key with the same request hash replays the stored
#     reply (QueryService.scala:147-159); a different request hash is ApiError.IdempotencyConflict.
#   - ApiError.scala:32: IdempotencyConflict is HTTP 409, error code IDEMPOTENCY_CONFLICT.
#   - QueryRequest.scala:36-49: the request hash covers question, mode, window, graphLimit,
#     maxPathDepth, vectorLimit, and output options, so body B (different question) hashes differently.
#   - QueryApiSuite.scala:152-169 (test): r1 200 without the header, r2 200 with the header and a body
#     equal to r1 (so the same queryId), the conflicting body 409 IDEMPOTENCY_CONFLICT.
#   - Records.scala:103-107 and 152-157: the store is in memory, in one task only, so a replacement
#     task (after the F recovery run) starts with no keys; r1 of a later run with the same key is then
#     expected to be fresh again (manifest p15-f-idempotency-after-restart).
#   - Router.scala:91-92: the rate limiter (2/s, burst 10) runs before the idempotency check, so each
#     request, replays included, takes a token. Three requests fit in the burst; any 429 makes the
#     verdict INCONCLUSIVE_RATE_LIMITED, never a pass.
#
# Outputs in $SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR (raw unless noted):
#   probe.csv          label,utc_start,key,body_variant,http_status,idempotent_replayed,query_id,
#                      answer_status,error_code,body_sha256,latency_ms
#   response-r{1,2,3}.json   the response bodies, unmodified
#   headers-r{1,2,3}.txt     the response headers, unmodified (response headers carry no credential)
#   key-source.txt     how the key was chosen (mode, key, and for --key-from the source run directory)
#   summary.txt        derived from probe.csv by the summarize function below
# A request with no HTTP response (status 000, transport failure) is NOT_OBSERVED: its checks are not
# counted as DIFFERS, and the verdict is INCOMPLETE (review-14 finding 3).
# API key handling is the same as load-tests/query-load.sh: SCHOLARCHAIN_SMOKE_API_KEY is written once
# with the printf builtin into a mode-600 header file in a private temp directory, passed as
# curl -H @file, then unset; it is never printed, logged, or placed on a command line.
# Required environment (names only): SCHOLARCHAIN_SMOKE_BASE_URL, SCHOLARCHAIN_SMOKE_API_KEY,
#   SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR, SCHOLARCHAIN_AWS_REGION or AWS_REGION.
# Exit status: 0 probe complete (any HTTP status is a measurement) or self-test passed; 1 self-test
# failed; 2 usage or configuration refusal; 3 precondition refusal (outputs exist, /healthz not 200);
# 4 a request got no HTTP response (outputs and summary still written).
# Tools: bash 5, curl, date, sha256sum, mktemp, chmod.

set -Eeuo pipefail
IFS=$'\n\t'
export LC_ALL=C TZ=UTC

readonly SCRIPT_NAME="idempotency-probe"
readonly APPROVED_ENVIRONMENTS=("dev")
readonly CONNECT_TIMEOUT_SECONDS=10
readonly REQUEST_MAX_TIME_SECONDS=20
readonly SPACING_SECONDS=1
readonly BODY_READ_LIMIT=4096
readonly QUESTION_A="Who are the coauthors of Alice Adams?"
readonly QUESTION_B="Which community is Carol Chen in?"
body_of() { # A|B -> REPLY (the D body shape, synchronous, bounded retrieval)
  local q="$QUESTION_A"
  [[ "$1" == "B" ]] && q="$QUESTION_B"
  REPLY="{\"question\": \"$q\", \"mode\": \"synchronous\", \"retrieval\": {\"graphLimit\": 5, \"maxPathDepth\": 2, \"vectorLimit\": 5}}"
}
readonly CSV_HEADER="label,utc_start,key,body_variant,http_status,idempotent_replayed,query_id,answer_status,error_code,body_sha256,latency_ms"
readonly KEY_RE='^[A-Za-z0-9._:-]{1,128}$'
readonly ROW_RE='^(r[1-3]),([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z),([A-Za-z0-9._:-]{1,128}),([AB]),([0-9]{3}),([a-z]{1,16}),([A-Za-z0-9._:-]{1,128}),(n/a|[A-Z_]{1,32}),([A-Z0-9_]{1,64}|none),([0-9a-f]{64}|none),([0-9]{1,9}\.[0-9]{3})$'
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly FIXTURE_DIR="$SCRIPT_DIR/fixtures/idempotency-probe-selftest"

WORK_DIR=""
marker() { printf '[%s] %s\n' "$SCRIPT_NAME" "$*"; }
die() {
  local code="$1"
  shift
  printf '[%s] FAIL: %s\n' "$SCRIPT_NAME" "$*" >&2
  exit "$code"
}
cleanup() { if [[ -n "$WORK_DIR" && -d "$WORK_DIR" ]]; then rm -rf -- "$WORK_DIR"; fi; }
trap cleanup EXIT

# ---- Pure helpers (each sets REPLY; covered by --self-test) -----------------------------------------

now_us() {
  local t="${EPOCHREALTIME:-}"
  if [[ -n "$t" ]]; then REPLY="${t/[.,]/}"; else REPLY="$(date -u +%s%6N)"; fi
}
fmt_utc_us() { printf -v REPLY '%(%Y-%m-%dT%H:%M:%S)T.%03dZ' "$(($1 / 1000000))" "$((($1 % 1000000) / 1000))"; }
curl_time_to_ms3() { # "0.123456" -> "123.456", or "0.000" when unparseable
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
read_head() { # file -> REPLY (first BODY_READ_LIMIT bytes, or empty)
  REPLY=""
  if [[ -f "$1" ]]; then IFS= read -r -d '' -n "$BODY_READ_LIMIT" REPLY <"$1" || true; fi
}
# Top-level "queryId" of a response body (QueryResponse first field, ApiModels.scala:61-62) or none.
parse_query_id() {
  if [[ "$1" =~ \"queryId\"[[:space:]]*:[[:space:]]*\"([A-Za-z0-9._:-]{1,128})\" ]]; then REPLY="${BASH_REMATCH[1]}"; else REPLY="none"; fi
}
# Top-level answer "status" (same rule as load-tests/query-load.sh parse_answer_status).
parse_answer_status() {
  if [[ "$1" =~ \"status\"[[:space:]]*:[[:space:]]*\"([A-Z_]{1,32})\" ]]; then REPLY="${BASH_REMATCH[1]}"; else REPLY="UNPARSED"; fi
}
# API error code of an error body (ErrorBody "error", ApiError.scala:6 and 107) or none.
parse_error_code() {
  if [[ "$1" =~ \"error\"[[:space:]]*:[[:space:]]*\"([A-Z_]{1,64})\" ]]; then REPLY="${BASH_REMATCH[1]}"; else REPLY="none"; fi
}
# Value of the Idempotent-Replayed response header (case-insensitive name), lower-cased, or absent.
parse_replayed_header() { # headers file
  local line v
  REPLY="absent"
  [[ -f "$1" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if [[ "${line,,}" =~ ^idempotent-replayed:[[:space:]]*([a-z]{1,16})[[:space:]]*$ ]]; then
      v="${BASH_REMATCH[1]}"
      REPLY="$v"
    fi
  done <"$1"
}

# --key=auto: "f3-" + the run-experiment.sh run ID (unique per run), or empty if that is not a valid key.
auto_key() {
  REPLY="f3-$1"
  [[ -n "$1" && "$REPLY" =~ $KEY_RE ]] || REPLY=""
}
# --key-from=<exp id>: key of r1 in the newest <root>/<exp id>/<run-id>/probe.csv -> REPLY; the source
# run directory -> KEY_SOURCE_DIR. Status 1 if the ID is invalid or no run with a valid r1 row exists.
key_from_results() { # results_root exp_id
  local root="$1" exp="$2" f line k best="" bestkey=""
  REPLY=""
  KEY_SOURCE_DIR=""
  [[ "$exp" =~ ^[a-z0-9][a-z0-9-]{2,62}$ ]] || return 1
  for f in "$root/$exp"/*/probe.csv; do
    [[ -f "$f" && ! -L "$f" ]] || continue
    k=""
    while IFS= read -r line || [[ -n "$line" ]]; do
      line="${line%$'\r'}"
      if [[ "$line" =~ $ROW_RE && "${BASH_REMATCH[1]}" == "r1" ]]; then
        k="${BASH_REMATCH[3]}"
        break
      fi
    done <"$f"
    # Globs expand in sorted order and run IDs end in <UTC stamp>-<sha12>, so the last valid one is newest.
    if [[ -n "$k" ]]; then
      best="${f%/probe.csv}"
      bestkey="$k"
    fi
  done
  [[ -n "$bestkey" ]] || return 1
  REPLY="$bestkey"
  KEY_SOURCE_DIR="$best"
}

# ---- Derivation: probe.csv -> summary (stdout) -------------------------------------------------------

summarize() { # run_dir
  local csv="$1/probe.csv" line first=1 bad=0 rows=0
  [[ -f "$csv" && ! -L "$csv" ]] || {
    printf '[%s] FAIL: summarize: missing %s\n' "$SCRIPT_NAME" "$csv" >&2
    return 2
  }
  local -A ST=() RP=() QI=() AS=() EC=() SH=() KY=() BV=()
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if ((first)); then
      first=0
      [[ "$line" == "$CSV_HEADER" ]] || {
        printf '[%s] FAIL: summarize: probe.csv header is not "%s"\n' "$SCRIPT_NAME" "$CSV_HEADER" >&2
        return 2
      }
      continue
    fi
    [[ -n "$line" ]] || continue
    rows=$((rows + 1))
    if ! [[ "$line" =~ $ROW_RE ]] || [[ -n "${ST[${BASH_REMATCH[1]}]:-}" ]]; then
      bad=$((bad + 1))
      continue
    fi
    local l="${BASH_REMATCH[1]}"
    KY[$l]="${BASH_REMATCH[3]}"
    BV[$l]="${BASH_REMATCH[4]}"
    ST[$l]="${BASH_REMATCH[5]}"
    RP[$l]="${BASH_REMATCH[6]}"
    QI[$l]="${BASH_REMATCH[7]}"
    AS[$l]="${BASH_REMATCH[8]}"
    EC[$l]="${BASH_REMATCH[9]}"
    SH[$l]="${BASH_REMATCH[10]}"
  done <"$csv"
  if ((first)); then
    printf '[%s] FAIL: summarize: probe.csv is empty (no header)\n' "$SCRIPT_NAME" >&2
    return 2
  fi
  local matches=0 differs=0 notobs=0 r429=0 missing=0 transport=0 l
  for l in r1 r2 r3; do
    if [[ -z "${ST[$l]:-}" ]]; then
      missing=$((missing + 1))
    elif [[ "${ST[$l]}" == "000" ]]; then
      transport=$((transport + 1))
    elif [[ "${ST[$l]}" == "429" ]]; then
      r429=$((r429 + 1))
    fi
  done
  # check name expected observed [requests the check depends on]: a check whose request is missing or
  # got no HTTP response (000) is NOT_OBSERVED, never DIFFERS (review-14 finding 3).
  check() {
    local name="$1" exp="$2" obs="$3" res="DIFFERS" r
    shift 3
    for r in "$@"; do
      if [[ -z "${ST[$r]:-}" || "${ST[$r]}" == "000" ]]; then res="NOT_OBSERVED"; fi
    done
    if [[ "$res" == "NOT_OBSERVED" ]]; then
      notobs=$((notobs + 1))
    elif [[ "$exp" == "$obs" ]]; then
      res="MATCH"
      matches=$((matches + 1))
    else
      differs=$((differs + 1))
    fi
    printf 'check_%s=%s observed=%s expected=%s\n' "$name" "$res" "$obs" "$exp"
  }
  printf 'schema=scholarchain-idempotency-probe-summary/v1\n'
  printf 'derivation=load-tests/idempotency-probe.sh summarize (from probe.csv only)\n'
  printf 'rows_total=%s\n' "$rows"
  printf 'rows_malformed=%s\n' "$bad"
  printf 'key=%s\n' "${KY[r1]:-n/a}"
  for l in r1 r2 r3; do
    printf '%s=body:%s status:%s replayed:%s query_id:%s answer_status:%s error:%s body_sha256:%s\n' "$l" \
      "${BV[$l]:-n/a}" "${ST[$l]:-n/a}" "${RP[$l]:-n/a}" "${QI[$l]:-n/a}" "${AS[$l]:-n/a}" "${EC[$l]:-n/a}" "${SH[$l]:-n/a}"
  done
  local same_key="no"
  [[ -n "${KY[r1]:-}" && "${KY[r1]}" == "${KY[r2]:-}" && "${KY[r1]}" == "${KY[r3]:-}" ]] && same_key="yes"
  # The key is the probe's own input, recorded even for a 000 row, so only a missing row hides it.
  if ((missing > 0)); then
    notobs=$((notobs + 1))
    printf 'check_same_key_all_three=NOT_OBSERVED observed=%s expected=yes\n' "$same_key"
  else
    check same_key_all_three yes "$same_key"
  fi
  check r1_status 200 "${ST[r1]:-n/a}" r1
  check r1_not_replayed absent "${RP[r1]:-n/a}" r1
  check r2_status 200 "${ST[r2]:-n/a}" r2
  check r2_replayed_header true "${RP[r2]:-n/a}" r2
  local sq="no" sb="no"
  [[ -n "${QI[r1]:-}" && "${QI[r1]}" != "none" && "${QI[r1]}" == "${QI[r2]:-}" ]] && sq="yes"
  [[ -n "${SH[r1]:-}" && "${SH[r1]}" != "none" && "${SH[r1]}" == "${SH[r2]:-}" ]] && sb="yes"
  check r2_same_query_id_as_r1 yes "$sq" r1 r2
  check r2_same_body_as_r1 yes "$sb" r1 r2
  check r3_status 409 "${ST[r3]:-n/a}" r3
  check r3_error IDEMPOTENCY_CONFLICT "${EC[r3]:-n/a}" r3
  printf 'checks_match=%s\n' "$matches"
  printf 'checks_differ=%s\n' "$differs"
  printf 'checks_not_observed=%s\n' "$notobs"
  printf 'requests_missing=%s\n' "$missing"
  printf 'requests_transport_failed=%s\n' "$transport"
  printf 'requests_rate_limited=%s\n' "$r429"
  local verdict
  if ((bad > 0 || missing > 0 || transport > 0)); then
    verdict="INCOMPLETE"
  elif ((r429 > 0)); then
    verdict="INCONCLUSIVE_RATE_LIMITED"
  elif ((differs == 0)); then
    verdict="ALL_MATCH"
  else
    verdict="DIFFERS"
  fi
  printf 'verdict=%s\n' "$verdict"
  printf 'expected_from=Router.scala:100-113 QueryService.scala:139-159 ApiError.scala:32 QueryRequest.scala:36-49 QueryApiSuite.scala:152-169\n'
}

# ---- Self-test (offline) ---------------------------------------------------------------------------------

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
  curl_time_to_ms3 "0.123456"
  expect_eq curl_time 123.456 "$REPLY"
  curl_time_to_ms3 "x"
  expect_eq curl_time_bad 0.000 "$REPLY"
  fmt_utc_us 1767225600123456
  expect_eq fmt_utc_us 2026-01-01T00:00:00.123Z "$REPLY"
  body_of A
  expect_eq body_a "{\"question\": \"Who are the coauthors of Alice Adams?\", \"mode\": \"synchronous\", \"retrieval\": {\"graphLimit\": 5, \"maxPathDepth\": 2, \"vectorLimit\": 5}}" "$REPLY"
  body_of B
  expect_eq body_b "{\"question\": \"Which community is Carol Chen in?\", \"mode\": \"synchronous\", \"retrieval\": {\"graphLimit\": 5, \"maxPathDepth\": 2, \"vectorLimit\": 5}}" "$REPLY"
  [[ "p15-f-idem-k1" =~ $KEY_RE ]] && got=ok || got=refused
  expect_eq key_ok ok "$got"
  [[ "has spaces" =~ $KEY_RE ]] && got=ok || got=refused
  expect_eq key_spaces_refused refused "$got"

  read_head "$FIXTURE_DIR/body-answer.json"
  parse_query_id "$REPLY"
  expect_eq query_id_answer q-0123456789abcdef "$REPLY"
  read_head "$FIXTURE_DIR/body-answer.json"
  parse_answer_status "$REPLY"
  expect_eq answer_status ANSWERED "$REPLY"
  read_head "$FIXTURE_DIR/body-conflict.json"
  parse_error_code "$REPLY"
  expect_eq error_conflict IDEMPOTENCY_CONFLICT "$REPLY"
  read_head "$FIXTURE_DIR/body-conflict.json"
  parse_query_id "$REPLY"
  expect_eq query_id_error_body none "$REPLY"
  parse_replayed_header "$FIXTURE_DIR/headers-replayed.txt"
  expect_eq replayed_header_mixed_case true "$REPLY"
  parse_replayed_header "$FIXTURE_DIR/headers-fresh.txt"
  expect_eq replayed_header_absent absent "$REPLY"
  parse_replayed_header "$FIXTURE_DIR/no-such-file.txt"
  expect_eq replayed_header_missing_file absent "$REPLY"

  # Fixture derivation: all checks match.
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

  has_line() { # name text wanted
    local l found="absent"
    while IFS= read -r l; do [[ "$l" == "$3" ]] && found="$3"; done <<<"$2"
    expect_eq "$1" "$3" "$found"
  }
  tmp="$(mktemp -d)"
  local h="$CSV_HEADER" sha1 sha2
  sha1="1111111111111111111111111111111111111111111111111111111111111111"
  sha2="2222222222222222222222222222222222222222222222222222222222222222"
  # Variant: conflict answered with 422 and no replay header -> DIFFERS.
  printf '%s\nr1,2026-01-01T00:00:00.000Z,k1,A,200,absent,q-1,ANSWERED,none,%s,90.000\nr2,2026-01-01T00:00:01.000Z,k1,A,200,absent,q-2,ANSWERED,none,%s,91.000\nr3,2026-01-01T00:00:02.000Z,k1,B,422,absent,none,n/a,INVALID_BODY,%s,20.000\n' \
    "$h" "$sha1" "$sha2" "$sha2" >"$tmp/probe.csv"
  got="$(summarize "$tmp")" || true
  has_line differs_verdict "$got" "verdict=DIFFERS"
  has_line differs_r2_header "$got" "check_r2_replayed_header=DIFFERS observed=absent expected=true"
  has_line differs_query_id "$got" "check_r2_same_query_id_as_r1=DIFFERS observed=no expected=yes"
  has_line differs_r3 "$got" "check_r3_status=DIFFERS observed=422 expected=409"
  # Variant: r3 rate limited -> INCONCLUSIVE_RATE_LIMITED even though r1 and r2 match.
  printf '%s\nr1,2026-01-01T00:00:00.000Z,k1,A,200,absent,q-1,ANSWERED,none,%s,90.000\nr2,2026-01-01T00:00:01.000Z,k1,A,200,true,q-1,ANSWERED,none,%s,91.000\nr3,2026-01-01T00:00:02.000Z,k1,B,429,absent,none,n/a,RATE_LIMITED,%s,20.000\n' \
    "$h" "$sha1" "$sha1" "$sha2" >"$tmp/probe.csv"
  got="$(summarize "$tmp")" || true
  has_line ratelimited_verdict "$got" "verdict=INCONCLUSIVE_RATE_LIMITED"
  has_line ratelimited_count "$got" "requests_rate_limited=1"
  # Variant: r3 missing and one malformed row -> INCOMPLETE.
  printf '%s\nr1,2026-01-01T00:00:00.000Z,k1,A,200,absent,q-1,ANSWERED,none,%s,90.000\nr2,not-a-time,k1,A,200,true,q-1,ANSWERED,none,%s,91.000\n' \
    "$h" "$sha1" "$sha1" >"$tmp/probe.csv"
  got="$(summarize "$tmp")" || true
  has_line incomplete_verdict "$got" "verdict=INCOMPLETE"
  has_line incomplete_malformed "$got" "rows_malformed=1"
  has_line incomplete_missing "$got" "requests_missing=2"
  # Variant (review-14 finding 3): r3 got no HTTP response (000) -> INCOMPLETE, r3 checks NOT_OBSERVED, never DIFFERS.
  printf '%s\nr1,2026-01-01T00:00:00.000Z,k1,A,200,absent,q-1,ANSWERED,none,%s,90.000\nr2,2026-01-01T00:00:01.000Z,k1,A,200,true,q-1,ANSWERED,none,%s,91.000\nr3,2026-01-01T00:00:02.000Z,k1,B,000,absent,none,n/a,CURL_28,none,20000.000\n' \
    "$h" "$sha1" "$sha1" >"$tmp/probe.csv"
  got="$(summarize "$tmp")" || true
  has_line transport_verdict "$got" "verdict=INCOMPLETE"
  has_line transport_count "$got" "requests_transport_failed=1"
  has_line transport_r3_status "$got" "check_r3_status=NOT_OBSERVED observed=000 expected=409"
  has_line transport_r3_error "$got" "check_r3_error=NOT_OBSERVED observed=CURL_28 expected=IDEMPOTENCY_CONFLICT"
  has_line transport_no_differs "$got" "checks_differ=0"
  has_line transport_not_observed "$got" "checks_not_observed=2"
  has_line transport_r2_still_matches "$got" "check_r2_replayed_header=MATCH observed=true expected=true"
  # Variant: r1 got no response -> the r1/r2 comparison checks are NOT_OBSERVED too.
  printf '%s\nr1,2026-01-01T00:00:00.000Z,k1,A,000,absent,none,n/a,CURL_7,none,10.000\nr2,2026-01-01T00:00:01.000Z,k1,A,200,absent,q-2,ANSWERED,none,%s,91.000\nr3,2026-01-01T00:00:02.000Z,k1,B,409,absent,none,n/a,IDEMPOTENCY_CONFLICT,%s,20.000\n' \
    "$h" "$sha1" "$sha2" >"$tmp/probe.csv"
  got="$(summarize "$tmp")" || true
  has_line transport_r1_query_id "$got" "check_r2_same_query_id_as_r1=NOT_OBSERVED observed=no expected=yes"
  has_line transport_r1_verdict "$got" "verdict=INCOMPLETE"
  # Key choice (review-14 finding 4).
  auto_key "p15-f-idempotency-20261127T120000Z-0123456789ab"
  expect_eq auto_key_from_run_id "f3-p15-f-idempotency-20261127T120000Z-0123456789ab" "$REPLY"
  auto_key ""
  expect_eq auto_key_needs_run_id "" "$REPLY"
  auto_key "has space"
  expect_eq auto_key_refuses_invalid "" "$REPLY"
  local kr="$tmp/results"
  mkdir -p "$kr/p15-f-idempotency/p15-f-idempotency-20261127T100000Z-aaaaaaaaaaaa" \
    "$kr/p15-f-idempotency/p15-f-idempotency-20261127T110000Z-bbbbbbbbbbbb" \
    "$kr/p15-f-idempotency/p15-f-idempotency-20261127T120000Z-cccccccccccc"
  printf '%s\nr1,2026-01-01T00:00:00.000Z,f3-old,A,200,absent,q-1,ANSWERED,none,%s,90.000\n' "$h" "$sha1" \
    >"$kr/p15-f-idempotency/p15-f-idempotency-20261127T100000Z-aaaaaaaaaaaa/probe.csv"
  printf '%s\nr1,2026-01-01T00:00:00.000Z,f3-newest,A,200,absent,q-1,ANSWERED,none,%s,90.000\n' "$h" "$sha1" \
    >"$kr/p15-f-idempotency/p15-f-idempotency-20261127T110000Z-bbbbbbbbbbbb/probe.csv"
  # The 12:00 run has no probe.csv (refused or failed before writing), so 11:00 is the newest valid source.
  rc=0
  key_from_results "$kr" p15-f-idempotency || rc=$?
  expect_eq key_from_exit 0 "$rc"
  expect_eq key_from_newest_valid f3-newest "$REPLY"
  expect_eq key_from_source_dir p15-f-idempotency-20261127T110000Z-bbbbbbbbbbbb "${KEY_SOURCE_DIR##*/}"
  rc=0
  key_from_results "$kr" p15-f-no-such-run || rc=$?
  expect_eq key_from_none_refused 1 "$rc"
  rc=0
  key_from_results "$kr" "../etc" || rc=$?
  expect_eq key_from_bad_id_refused 1 "$rc"
  # Wrong header: refused with status 2.
  printf 'label,status\nr1,200\n' >"$tmp/probe.csv"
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

# ---- Probe mode --------------------------------------------------------------------------------------------

send_one() { # label variant -> appends a CSV row to $OUT/probe.csv; sets SEND_TRANSPORT_FAIL
  local label="$1" variant="$2" body res rc code tt ts lat text rp qi as ec sh
  body_of "$variant"
  body="$REPLY"
  now_us
  fmt_utc_us "$REPLY"
  ts="$REPLY"
  rc=0
  res="$(curl --silent --max-time "$REQUEST_MAX_TIME_SECONDS" --connect-timeout "$CONNECT_TIMEOUT_SECONDS" \
    --dump-header "$OUT/headers-$label.txt" --output "$OUT/response-$label.json" \
    --write-out '%{http_code} %{time_total}' -X POST -H 'Content-Type: application/json' \
    -H "@$HDR" -H "Idempotency-Key: $KEY" --data "$body" "$BASE_URL/v1/query" 2>/dev/null)" || rc=$?
  code="${res%% *}"
  tt="${res##* }"
  [[ "$code" =~ ^[0-9]{3}$ ]] || code="000"
  [[ "$code" != "000" ]] || SEND_TRANSPORT_FAIL=1
  curl_time_to_ms3 "$tt"
  lat="$REPLY"
  [[ -f "$OUT/response-$label.json" ]] || : >"$OUT/response-$label.json"
  [[ -f "$OUT/headers-$label.txt" ]] || : >"$OUT/headers-$label.txt"
  read_head "$OUT/response-$label.json"
  text="$REPLY"
  parse_query_id "$text"
  qi="$REPLY"
  as="n/a"
  if [[ "$code" == 2?? ]]; then
    parse_answer_status "$text"
    as="$REPLY"
  fi
  parse_error_code "$text"
  ec="$REPLY"
  [[ "$code" != "000" ]] || ec="CURL_$rc"
  parse_replayed_header "$OUT/headers-$label.txt"
  rp="$REPLY"
  if [[ -s "$OUT/response-$label.json" ]]; then
    sh="$(sha256sum <"$OUT/response-$label.json")"
    sh="${sh%% *}"
  else
    sh="none"
  fi
  printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' "$label" "$ts" "$KEY" "$variant" "$code" "$rp" "$qi" "$as" "$ec" "$sh" "$lat" >>"$OUT/probe.csv"
  marker "REQUEST label=$label body=$variant status=$code replayed=$rp query_id=$qi answer_status=$as error=$ec latency_ms=$lat"
}

run_probe() {
  local env_name="$1" a approved=0 e
  shift
  for e in "${APPROVED_ENVIRONMENTS[@]}"; do [[ "$env_name" == "$e" ]] && approved=1; done
  ((approved)) || die 2 "environment '$env_name' is not approved (approved: dev)"
  KEY=""
  local key_arg="" key_from="" key_mode="" key_source="none"
  for a in "$@"; do
    case "$a" in
      --key=*) [[ -z "$key_arg$key_from" ]] || die 2 "give exactly one of --key or --key-from" && key_arg="${a#*=}" ;;
      --key-from=*) [[ -z "$key_arg$key_from" ]] || die 2 "give exactly one of --key or --key-from" && key_from="${a#*=}" ;;
      *) die 2 "unknown argument: $a" ;;
    esac
  done
  if [[ "$key_arg" == "auto" ]]; then
    auto_key "${SCHOLARCHAIN_EXPERIMENT_RUN_ID:-}"
    KEY="$REPLY"
    key_mode="auto"
    [[ -n "$KEY" ]] || die 2 "--key=auto needs SCHOLARCHAIN_EXPERIMENT_RUN_ID (set by run-experiment.sh) forming a valid key"
  elif [[ -n "$key_from" ]]; then
    key_from_results "$SCRIPT_DIR/../experiments/results" "$key_from" ||
      die 3 "--key-from=$key_from: no sealed run of that experiment with a valid r1 row under experiments/results/$key_from/"
    KEY="$REPLY"
    key_mode="from"
    key_source="experiments/results/$key_from/${KEY_SOURCE_DIR##*/}"
  else
    KEY="$key_arg"
    key_mode="literal"
  fi
  [[ "$KEY" =~ $KEY_RE ]] || die 2 "--key=auto, --key-from=<experiment id>, or --key=<k> (1..128 of [A-Za-z0-9._:-], Router.scala:65) is required"
  local tool
  for tool in curl date sha256sum mktemp chmod; do command -v "$tool" >/dev/null 2>&1 || die 2 "required tool not found on PATH: $tool"; done
  local region="${SCHOLARCHAIN_AWS_REGION:-${AWS_REGION:-}}"
  [[ "$region" =~ ^[a-z]{2}(-[a-z]+)+-[0-9]$ ]] || die 2 "SCHOLARCHAIN_AWS_REGION (or AWS_REGION) is unset or invalid"
  BASE_URL="${SCHOLARCHAIN_SMOKE_BASE_URL:-}"
  BASE_URL="${BASE_URL%/}"
  [[ "$BASE_URL" =~ ^http://scholarchain-${env_name}-api-[A-Za-z0-9-]+\.${region}\.elb\.amazonaws\.com$ ]] ||
    die 2 "SCHOLARCHAIN_SMOKE_BASE_URL must be the dev ALB URL"
  [[ -n "${SCHOLARCHAIN_SMOKE_API_KEY:-}" ]] || die 2 "SCHOLARCHAIN_SMOKE_API_KEY is not set"
  [[ "$SCHOLARCHAIN_SMOKE_API_KEY" =~ ^[!-~]+$ ]] || die 2 "SCHOLARCHAIN_SMOKE_API_KEY has whitespace or control characters"
  OUT="${SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR:-}"
  [[ -n "$OUT" ]] || die 2 "SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR is not set (run-experiment.sh sets it)"
  [[ -d "$OUT" && ! -L "$OUT" ]] || die 3 "output directory missing or a symlink: $OUT"
  local f
  for f in probe.csv summary.txt key-source.txt response-r1.json response-r2.json response-r3.json headers-r1.txt headers-r2.txt headers-r3.txt; do
    [[ ! -e "$OUT/$f" ]] || die 3 "output file already exists; refusing to overwrite: $OUT/$f"
  done
  WORK_DIR="$(mktemp -d)"
  chmod 700 "$WORK_DIR"
  HDR="$WORK_DIR/auth-header"
  (
    umask 077
    printf 'Authorization: Bearer %s\n' "$SCHOLARCHAIN_SMOKE_API_KEY" >"$HDR"
  )
  chmod 600 "$HDR"
  unset SCHOLARCHAIN_SMOKE_API_KEY
  marker "ENV environment=$env_name region=$region base_url=$BASE_URL api_key=(set, not printed) key=$KEY"
  local hc
  hc="$(curl --silent --max-time "$REQUEST_MAX_TIME_SECONDS" --connect-timeout "$CONNECT_TIMEOUT_SECONDS" \
    --output /dev/null --write-out '%{http_code}' "$BASE_URL/healthz" 2>/dev/null || true)"
  [[ "$hc" == "200" ]] || die 3 "preflight GET /healthz returned ${hc:-none}; nothing sent"
  marker "PREFLIGHT healthz=200"
  printf 'schema=scholarchain-idempotency-key-source/v1\nmode=%s\nkey=%s\nsource_run_dir=%s\nrun_id=%s\n' \
    "$key_mode" "$KEY" "$key_source" "${SCHOLARCHAIN_EXPERIMENT_RUN_ID:-unset}" >"$OUT/key-source.txt"
  marker "KEY mode=$key_mode key=$KEY source_run_dir=$key_source"
  printf '%s\n' "$CSV_HEADER" >"$OUT/probe.csv"
  SEND_TRANSPORT_FAIL=0
  send_one r1 A
  sleep "$SPACING_SECONDS"
  send_one r2 A
  sleep "$SPACING_SECONDS"
  send_one r3 B
  summarize "$OUT" >"$OUT/summary.txt" || die 4 "summary derivation failed; raw probe.csv kept"
  local line
  while IFS= read -r line; do marker "SUMMARY $line"; done <"$OUT/summary.txt"
  if ((SEND_TRANSPORT_FAIL)); then
    marker "RESULT status=TRANSPORT_FAILURE (outputs kept)"
    exit 4
  fi
  marker "RESULT status=COMPLETED"
}

# ---- Entry point ---------------------------------------------------------------------------------------------

if [[ $# -lt 1 ]]; then
  printf 'usage: bash load-tests/idempotency-probe.sh dev --key=auto | --key-from=<experiment id> | --key=<k>\n' >&2
  printf '       bash load-tests/idempotency-probe.sh --summarize <run-dir>\n' >&2
  printf '       bash load-tests/idempotency-probe.sh --self-test\n' >&2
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
  *) run_probe "$@" ;;
esac

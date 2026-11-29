#!/usr/bin/env bash
# answer-capture.sh: Phase 16 group 4. Capture the answer the dev API (fixture mode) returns for each
# of the 10 cases of experiments/phase-16/eval/g4-human-rating-sheet-v1.csv, for the human rating.
# Owner: experiment-engineer. Modelled on load-tests/idempotency-probe.sh and load-tests/query-load.sh.
#
# Usage:
#   bash load-tests/answer-capture.sh dev
#       Normally started by scripts/run-experiment.sh experiments/phase-16/eval/manifest-g4-answer-capture.json,
#       which passes "dev" first and sets SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR (the sealed run directory
#       experiments/results/p16-g4-answer-capture/<run-id>/, indexed by SHA256SUMS).
#       Sends exactly 10 POST /v1/query requests, one per sheet row, sequentially, SPACING_SECONDS apart
#       (1.0 s; the API limit is 2 requests/s, burst 10, Router.scala:91-92), body
#       {"question": "<sheet question>", "mode": "synchronous"} (server-default retrieval bounds).
#   bash load-tests/answer-capture.sh --self-test
#       Offline: no network, no AWS, no API key. Runs the whole capture loop against a fake responder
#       (canned bodies for answered, abstained, refused, rate-limited, and no-response cases) and checks
#       the outputs against hand-written expected values.
#
# Outputs in $SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR:
#   response-<case>.json   response body, byte for byte as received unless an account context matched (below)
#   headers-<case>.txt     response headers, byte for byte (CRLF kept) unless an account context matched; response
#                          headers carry no credential
#   capture.csv            case,utc_start,http_status,answer_status,body_sha256,latency_ms,redacted,text_source
#   g4-answer-capture.csv  importable into experiments/phase-16/eval/tools/rating-editor.html: header and the
#                          case, question, and expected columns are copied from the committed sheet;
#                          answer_text_as_returned is filled; the rating fields are empty.
#   summary.txt            counts by HTTP status and text source
# Answer text rule (text_source): 2xx with answer.summary -> the summary (answer); 2xx with abstention ->
#   "ABSTAINED reason=<r>[ detail=<d>][ candidates=<name> (<id>); ...]" (abstention); a non-2xx JSON error ->
#   "NOT ANSWERED http=<code> error=<e> message=<m>" (error); no response -> "NOT CAPTURED http=000 curl=<rc>"
#   (none); anything else -> "UNPARSED http=<code>" (unparsed).
# Redaction (the same contexts as run-experiment.sh's fallback and experiments/phase-15/F-failure/
#   human-commands.md): ":<12 digits>:", "<12 digits>.dkr.ecr.", and the "scholarchain-...-<12 digits>" bucket
#   suffix are replaced by <account-redacted>. A file is passed through sed ONLY when one of these contexts
#   occurs in it (grep -E with the same patterns); otherwise it is copied unchanged with cp, so it stays byte-raw
#   (sed on Git Bash strips the CR of curl's CRLF header lines, review-02 minor 3). capture.csv records
#   redacted=yes only when an account context matched in the body or the headers, otherwise redacted=no; line
#   endings never set it. A redacted file may also lose CR characters (sed); that is the only other change.
# API key handling is the same as idempotency-probe.sh: SCHOLARCHAIN_SMOKE_API_KEY is written once with the
#   printf builtin into a mode-600 header file in a private temp directory, passed as curl -H @file, then
#   unset; it is never printed, logged, or placed on a command line. Unset key: refusal, nothing sent.
# Required environment (names only): SCHOLARCHAIN_SMOKE_BASE_URL, SCHOLARCHAIN_SMOKE_API_KEY,
#   SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR, SCHOLARCHAIN_AWS_REGION or AWS_REGION.
# Exit status: 0 capture complete (any HTTP status is a measurement) or self-test passed; 1 self-test failed;
#   2 usage or configuration refusal; 3 precondition refusal (outputs exist, sheet invalid, /healthz not 200);
#   4 a request got no HTTP response (outputs still written).
# Tools: bash 5, curl, date, sha256sum, sed, grep, cp, mktemp, chmod (cmp only in --self-test), Python 3.8+ standard library (JSON reading only).

set -Eeuo pipefail
IFS=$'\n\t'
export LC_ALL=C TZ=UTC

readonly SCRIPT_NAME="answer-capture"
readonly APPROVED_ENVIRONMENTS=("dev")
readonly CONNECT_TIMEOUT_SECONDS=10
readonly REQUEST_MAX_TIME_SECONDS=20
readonly SPACING_SECONDS="1.0"
readonly MIN_SPACING_MS=600
readonly SHEET_HEADER="case,question,expected_outcome_from_fixture,answer_text_as_returned (paste),usefulness_1to5,clarity_1to5,rater_initials,rated_utc,notes"
readonly CAPTURE_HEADER="case,utc_start,http_status,answer_status,body_sha256,latency_ms,redacted,text_source"
readonly EXPECTED_ROWS=10
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
readonly SHEET="$SCRIPT_DIR/../experiments/phase-16/eval/g4-human-rating-sheet-v1.csv"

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
spacing_ms() { # "1.0" -> 1000
  [[ "$1" =~ ^([0-9]+)(\.([0-9]{1,3}))?$ ]] || { REPLY=0; return 0; }
  local f="${BASH_REMATCH[3]:-0}000"
  REPLY=$((10#${BASH_REMATCH[1]} * 1000 + 10#${f:0:3}))
}
json_string() { # text -> REPLY as a JSON string literal (questions are plain text; control characters refused)
  local s="$1"
  [[ "$s" != *[[:cntrl:]]* ]] || return 1
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  REPLY="\"$s\""
}
body_of() { # question -> REPLY
  json_string "$1" || return 1
  REPLY="{\"question\": $REPLY, \"mode\": \"synchronous\"}"
}
csv_field() { # value -> REPLY, quoted when it has a comma, quote, CR, LF, or edge whitespace
  local v="$1"
  if [[ "$v" == *[,\"$'\r'$'\n']* || "$v" =~ ^[[:space:]] || "$v" =~ [[:space:]]$ ]]; then
    v="${v//\"/\"\"}"
    REPLY="\"$v\""
  else
    REPLY="$v"
  fi
}
redact_stream() { # stdin -> stdout, account contexts only (numeric values are never rewritten elsewhere)
  sed -E 's/:[0-9]{12}:/:<account-redacted>:/g; s/:[0-9]{12}:/:<account-redacted>:/g; s/(^|[^0-9])[0-9]{12}(\.dkr\.ecr\.)/\1<account-redacted>\2/g; s/(scholarchain-[a-z0-9-]*-)[0-9]{12}([^0-9]|$)/\1<account-redacted>\2/g'
}
has_account_context() { # file -> status 0 when a redaction context occurs (the redact_stream patterns)
  grep -Eq -e ':[0-9]{12}:' -e '(^|[^0-9])[0-9]{12}\.dkr\.ecr\.' -e 'scholarchain-[a-z0-9-]*-[0-9]{12}([^0-9]|$)' -- "$1"
}
store_redacted() { # raw_file out_file -> REPLY=yes when redacted, no when copied byte for byte
  if has_account_context "$1"; then
    redact_stream <"$1" >"$2"
    REPLY="yes"
  else
    cp -- "$1" "$2"
    REPLY="no"
  fi
}
find_python() {
  local cand
  PY=""
  for cand in python3 python; do
    if command -v "$cand" >/dev/null 2>&1 && "$cand" -I -B -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)' >/dev/null 2>&1; then
      PY="$cand"
      return 0
    fi
  done
  return 1
}
# Answer text and status from one response body: prints "<text_source>\t<answer_status>\t<text>".
answer_text() { # body_file http_code curl_rc
  "$PY" -I -B - "$1" "$2" "$3" <<'PYEOF'
import json, sys
path, code, rc = sys.argv[1], sys.argv[2], sys.argv[3]
def out(src, status, text):
    sys.stdout.write(src + "\t" + status + "\t" + " ".join(text.split("\n")))
if code == "000":
    out("none", "n/a", "NOT CAPTURED http=000 curl=" + rc); sys.exit(0)
try:
    with open(path, encoding="utf-8") as f:
        d = json.load(f)
except Exception:
    out("unparsed", "n/a", "UNPARSED http=" + code); sys.exit(0)
if not isinstance(d, dict):
    out("unparsed", "n/a", "UNPARSED http=" + code); sys.exit(0)
st = d.get("status") if isinstance(d.get("status"), str) else "n/a"
ans, ab = d.get("answer"), d.get("abstention")
if code.startswith("2") and isinstance(ans, dict) and isinstance(ans.get("summary"), str):
    out("answer", st, ans["summary"])
elif code.startswith("2") and isinstance(ab, dict) and isinstance(ab.get("reason"), str):
    t = "ABSTAINED reason=" + ab["reason"]
    if isinstance(ab.get("detail"), str) and ab["detail"]:
        t += " detail=" + ab["detail"]
    cs = [c for c in ab.get("candidates") or [] if isinstance(c, dict)]
    if cs:
        t += " candidates=" + "; ".join("%s (%s)" % (c.get("displayName", "?"), c.get("researcherId", "?")) for c in cs)
    out("abstention", st, t)
elif not code.startswith("2") and isinstance(d.get("error"), str):
    out("error", "n/a", "NOT ANSWERED http=%s error=%s message=%s" % (code, d["error"], d.get("message", "")))
else:
    out("unparsed", st, "UNPARSED http=" + code)
PYEOF
}
# Committed sheet -> arrays CASE_ID, CASE_Q, CASE_EXP. Status 1 if the header differs, a row is quoted or
# malformed, IDs repeat, or the row count is not EXPECTED_ROWS (the blank sheet has no quoted fields).
read_sheet() { # file
  local line first=1 id q e
  CASE_ID=()
  CASE_Q=()
  CASE_EXP=()
  [[ -f "$1" && ! -L "$1" ]] || return 1
  local -A seen=()
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if ((first)); then
      first=0
      [[ "$line" == "$SHEET_HEADER" ]] || return 1
      continue
    fi
    [[ -n "$line" ]] || continue
    [[ "$line" != *\"* ]] || return 1
    [[ "$line" =~ ^(B[0-9]{2}),([^,]+),([^,]+),,,,,,$ ]] || return 1
    id="${BASH_REMATCH[1]}"
    q="${BASH_REMATCH[2]}"
    e="${BASH_REMATCH[3]}"
    [[ -z "${seen[$id]:-}" ]] || return 1
    seen[$id]=1
    CASE_ID+=("$id")
    CASE_Q+=("$q")
    CASE_EXP+=("$e")
  done <"$1"
  ((first == 0 && ${#CASE_ID[@]} == EXPECTED_ROWS)) || return 1
}

# ---- Transport (overridden by the self-test's fake responder) ---------------------------------------

fetch() { # case body -> writes $OUT/response-<case>.json and headers; REPLY="<code> <time_total>"; FETCH_RC
  local rc=0 res
  res="$(curl --silent --max-time "$REQUEST_MAX_TIME_SECONDS" --connect-timeout "$CONNECT_TIMEOUT_SECONDS" \
    --dump-header "$WORK_DIR/headers.raw" --output "$WORK_DIR/body.raw" \
    --write-out '%{http_code} %{time_total}' -X POST -H 'Content-Type: application/json' \
    -H "@$HDR" --data "$2" "$BASE_URL/v1/query" 2>/dev/null)" || rc=$?
  FETCH_RC="$rc"
  REPLY="$res"
}
pause() { sleep "$SPACING_SECONDS"; }

# ---- Capture loop -------------------------------------------------------------------------------------

capture_all() { # writes every output into $OUT; sets TRANSPORT_FAIL
  local i id q body code tt ts lat src st text sh red csv_line
  printf '%s\n' "$CAPTURE_HEADER" >"$OUT/capture.csv"
  printf '%s\n' "$SHEET_HEADER" >"$OUT/g4-answer-capture.csv"
  TRANSPORT_FAIL=0
  for ((i = 0; i < ${#CASE_ID[@]}; i++)); do
    id="${CASE_ID[i]}"
    q="${CASE_Q[i]}"
    ((i == 0)) || pause
    body_of "$q" || die 3 "question of $id has control characters"
    body="$REPLY"
    : >"$WORK_DIR/body.raw"
    : >"$WORK_DIR/headers.raw"
    now_us
    fmt_utc_us "$REPLY"
    ts="$REPLY"
    FETCH_RC=0
    fetch "$id" "$body"
    code="${REPLY%% *}"
    tt="${REPLY##* }"
    [[ "$code" =~ ^[0-9]{3}$ ]] || code="000"
    [[ "$code" != "000" ]] || TRANSPORT_FAIL=1
    curl_time_to_ms3 "$tt"
    lat="$REPLY"
    red="no"
    store_redacted "$WORK_DIR/body.raw" "$OUT/response-$id.json"
    [[ "$REPLY" == "no" ]] || red="yes"
    store_redacted "$WORK_DIR/headers.raw" "$OUT/headers-$id.txt"
    [[ "$REPLY" == "no" ]] || red="yes"
    if [[ -s "$OUT/response-$id.json" ]]; then
      sh="$(sha256sum <"$OUT/response-$id.json")"
      sh="${sh%% *}"
    else
      sh="none"
    fi
    IFS=$'\t' read -r src st text < <(answer_text "$OUT/response-$id.json" "$code" "$FETCH_RC"; printf '\n')
    printf '%s,%s,%s,%s,%s,%s,%s,%s\n' "$id" "$ts" "$code" "${st:-n/a}" "$sh" "$lat" "$red" "${src:-unparsed}" >>"$OUT/capture.csv"
    csv_line="$id,$q,${CASE_EXP[i]}"
    csv_field "$text"
    csv_line+=",$REPLY,,,,,"
    printf '%s\n' "$csv_line" >>"$OUT/g4-answer-capture.csv"
    marker "REQUEST case=$id status=$code answer_status=${st:-n/a} source=${src:-unparsed} redacted=$red latency_ms=$lat"
  done
}

summarize() { # run_dir -> stdout
  local csv="$1/capture.csv" line first=1 rows=0
  local -A by_status=() by_src=()
  [[ -f "$csv" ]] || return 2
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if ((first)); then
      first=0
      [[ "$line" == "$CAPTURE_HEADER" ]] || return 2
      continue
    fi
    [[ -n "$line" ]] || continue
    IFS=, read -r _ _ code _ _ _ _ src <<<"$line"
    rows=$((rows + 1))
    by_status[$code]=$((${by_status[$code]:-0} + 1))
    by_src[$src]=$((${by_src[$src]:-0} + 1))
  done <"$csv"
  printf 'schema=scholarchain-answer-capture-summary/v1\n'
  printf 'derivation=load-tests/answer-capture.sh summarize (from capture.csv only)\n'
  printf 'rows=%s expected=%s\n' "$rows" "$EXPECTED_ROWS"
  local k
  for k in $(printf '%s\n' "${!by_status[@]}" | sort); do printf 'http_%s=%s\n' "$k" "${by_status[$k]}"; done
  for k in answer abstention error none unparsed; do printf 'source_%s=%s\n' "$k" "${by_src[$k]:-0}"; done
  local verdict="COMPLETE"
  ((rows == EXPECTED_ROWS && ${by_src[none]:-0} == 0)) || verdict="INCOMPLETE"
  printf 'verdict=%s\n' "$verdict"
}

# ---- Self-test (offline, fake responder) ---------------------------------------------------------------

self_test() {
  local fails=0 checks=0 got rc
  expect_eq() {
    checks=$((checks + 1))
    if [[ "$2" == "$3" ]]; then
      marker "SELF-TEST PASS $1 = $3"
    else
      marker "SELF-TEST FAIL $1 expected=$2 actual=$3"
      fails=$((fails + 1))
    fi
  }
  find_python || die 1 "self-test needs Python 3.8+ (python3 or python)"
  curl_time_to_ms3 "0.123456"
  expect_eq curl_time 123.456 "$REPLY"
  spacing_ms "$SPACING_SECONDS"
  ((REPLY >= MIN_SPACING_MS)) && got=ok || got=too-fast
  expect_eq spacing_at_least_600ms ok "$got"
  body_of 'Who are the coauthors of Alice Adams?'
  expect_eq body '{"question": "Who are the coauthors of Alice Adams?", "mode": "synchronous"}' "$REPLY"
  body_of 'say "hi" \ now'
  expect_eq body_escaped '{"question": "say \"hi\" \\ now", "mode": "synchronous"}' "$REPLY"
  rc=0
  body_of $'line\nbreak' || rc=$?
  expect_eq body_control_refused 1 "$rc"
  csv_field 'plain'
  expect_eq csv_plain plain "$REPLY"
  csv_field 'a, "b"'
  expect_eq csv_quoted '"a, ""b"""' "$REPLY"
  got="$(printf 'arn:aws:iam::123456789012:role/x 123456789012.dkr.ecr.us-east-1 scholarchain-dev-curated-123456789012/k count=123456789012\n' | redact_stream)"
  expect_eq redaction 'arn:aws:iam::<account-redacted>:role/x <account-redacted>.dkr.ecr.us-east-1 scholarchain-dev-curated-<account-redacted>/k count=123456789012' "$got"

  rc=0
  read_sheet "$SHEET" || rc=$?
  expect_eq committed_sheet_valid 0 "$rc"
  expect_eq committed_sheet_rows 10 "${#CASE_ID[@]}"
  expect_eq committed_sheet_first B01 "${CASE_ID[0]:-}"
  expect_eq committed_sheet_last B12 "${CASE_ID[9]:-}"

  local tmp
  tmp="$(mktemp -d)"
  WORK_DIR="$tmp/work"
  OUT="$tmp/out"
  mkdir -p "$WORK_DIR" "$OUT"
  printf '%s\nB01,Q one,exp one,,,,,,\nB02,Q two,exp two,,,,,,\n' "$SHEET_HEADER" >"$tmp/short.csv"
  rc=0
  read_sheet "$tmp/short.csv" || rc=$?
  expect_eq short_sheet_refused 1 "$rc"
  printf 'case,question\nB01,Q\n' >"$tmp/bad.csv"
  rc=0
  read_sheet "$tmp/bad.csv" || rc=$?
  expect_eq bad_header_refused 1 "$rc"

  # Fake responder: canned body per case; B03 abstains, B07 with a candidate list, B08 409-style error,
  # B09 rate limited, B10 no response (000), B12 not JSON; the rest answer. One body carries an ARN.
  read_sheet "$SHEET"
  PAUSES=0
  pause() { PAUSES=$((PAUSES + 1)); }
  fetch() {
    FETCH_RC=0
    printf 'HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n\r\n' >"$WORK_DIR/headers.raw"
    case "$1" in
      B03) printf '{"queryId":"q3","mode":"synchronous","status":"ABSTAINED","answer":null,"abstention":{"reason":"insufficient-evidence","detail":"no path within depth 4","candidates":[],"totalCandidates":null},"claims":[]}' >"$WORK_DIR/body.raw"; REPLY="200 0.050" ;;
      B07) printf '{"queryId":"q7","status":"ABSTAINED","answer":null,"abstention":{"reason":"ambiguous-researcher","detail":null,"candidates":[{"researcherId":"researcher:sc1:aa","displayName":"Wei Zhang","matchRule":"name"},{"researcherId":"researcher:sc1:bb","displayName":"Wei Zhang","matchRule":"name"}],"totalCandidates":2}}' >"$WORK_DIR/body.raw"; REPLY="200 0.040" ;;
      B08) printf 'HTTP/1.1 422\r\n\r\n' >"$WORK_DIR/headers.raw"; printf '{"error":"INVALID_REQUEST","message":"question, rejected","traceId":"t","retryable":false}' >"$WORK_DIR/body.raw"; REPLY="422 0.010" ;;
      B09) printf '{"error":"RATE_LIMITED","message":"slow down","traceId":"t","retryable":true}' >"$WORK_DIR/body.raw"; REPLY="429 0.005" ;;
      B10) : >"$WORK_DIR/body.raw"; : >"$WORK_DIR/headers.raw"; FETCH_RC=28; REPLY="000 20.000" ;;
      B12) printf '<html>bad gateway</html>' >"$WORK_DIR/body.raw"; REPLY="502 0.002" ;;
      B05) printf '{"queryId":"q5","status":"ANSWERED","answer":{"summary":"Bob has degree 2, \\"per\\" arn:aws:iam::123456789012:x","researchers":[]},"abstention":null}' >"$WORK_DIR/body.raw"; REPLY="200 0.090" ;;
      *) printf '{"queryId":"q","status":"ANSWERED","answer":{"summary":"Answer for %s, with a comma.","researchers":[]},"abstention":null}' "$1" >"$WORK_DIR/body.raw"; REPLY="200 0.100" ;;
    esac
  }
  capture_all >/dev/null
  expect_eq pauses_between_requests 9 "$PAUSES"
  expect_eq transport_fail_flag 1 "$TRANSPORT_FAIL"
  local -a cap=() imp=()
  mapfile -t cap <"$OUT/capture.csv"
  mapfile -t imp <"$OUT/g4-answer-capture.csv"
  expect_eq capture_rows 11 "${#cap[@]}"
  expect_eq import_rows 11 "${#imp[@]}"
  expect_eq import_header_equals_sheet "$SHEET_HEADER" "${imp[0]}"
  expect_eq import_b01 'B01,Who are the coauthors of Alice Adams?,answer: Alice Adams coauthored with Bob Brown (3 works),"Answer for B01, with a comma.",,,,,' "${imp[1]}"
  expect_eq import_b03 'B03,How is Alice Adams connected to Gina Green?,abstain: no path within depth 4,ABSTAINED reason=insufficient-evidence detail=no path within depth 4,,,,,' "${imp[3]}"
  expect_eq import_b05_quotes_and_redaction 'B05,What is the degree of Bob Brown?,answer: degree 2,"Bob has degree 2, ""per"" arn:aws:iam::<account-redacted>:x",,,,,' "${imp[4]}"
  expect_eq import_b07_candidates 'B07,Who has the highest betweenness centrality?,abstain: metric unavailable,ABSTAINED reason=ambiguous-researcher candidates=Wei Zhang (researcher:sc1:aa); Wei Zhang (researcher:sc1:bb),,,,,' "${imp[6]}"
  expect_eq import_b08_error 'B08,Which community is Carol Chen in?,answer: community A,"NOT ANSWERED http=422 error=INVALID_REQUEST message=question, rejected",,,,,' "${imp[7]}"
  expect_eq import_b10_none 'B10,Did Alice Adams collaborate with Dave Diaz between 2010 and 2014?,answer: yes (2 works in the early window),NOT CAPTURED http=000 curl=28,,,,,' "${imp[9]}"
  expect_eq import_b12_unparsed 'B12,Who are the coauthors of Wei Zhang?,abstain: ambiguous name; both candidates listed,UNPARSED http=502,,,,,' "${imp[10]}"
  [[ "${cap[4]}" =~ ^B05,[^,]+,200,ANSWERED,[0-9a-f]{64},90\.000,yes,answer$ ]] && got=ok || got="${cap[4]}"
  expect_eq capture_b05_row ok "$got"
  [[ "${cap[9]}" =~ ^B10,[^,]+,000,n/a,none,20000\.000,no,none$ ]] && got=ok || got="${cap[9]}"
  expect_eq capture_b10_row ok "$got"
  got="$(grep -c '123456789012' "$OUT/response-B05.json" || true)"
  expect_eq stored_body_redacted 0 "$got"
  # Review-02 minor 3: CRLF headers without an account context are stored byte for byte and do not set
  # redacted=yes (with the old cmp-after-sed rule, Git Bash sed stripped the CRs and every row said yes).
  [[ "${cap[1]}" =~ ^B01,[^,]+,200,ANSWERED,[0-9a-f]{64},100\.000,no,answer$ ]] && got=ok || got="${cap[1]}"
  expect_eq crlf_headers_not_flagged_redacted ok "$got"
  printf 'HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n\r\n' >"$tmp/expected-headers"
  cmp -s "$tmp/expected-headers" "$OUT/headers-B01.txt" && got=byte-identical || got=changed
  expect_eq crlf_headers_stored_raw byte-identical "$got"
  printf '{"queryId":"q","status":"ANSWERED","answer":{"summary":"Answer for %s, with a comma.","researchers":[]},"abstention":null}' B01 >"$tmp/expected-body"
  cmp -s "$tmp/expected-body" "$OUT/response-B01.json" && got=byte-identical || got=changed
  expect_eq body_stored_raw byte-identical "$got"
  got="$(grep -c 'account-redacted' "$OUT/headers-B01.txt" || true)"
  expect_eq raw_headers_no_marker 0 "$got"
  printf 'x arn:aws:iam::123456789012:role/r\r\n' >"$tmp/ctx1"
  has_account_context "$tmp/ctx1" && got=match || got=none
  expect_eq account_context_arn match "$got"
  printf 'count=123456789012 at 2026-11-29T03:07:55Z\r\n' >"$tmp/ctx2"
  has_account_context "$tmp/ctx2" && got=match || got=none
  expect_eq account_context_plain_number none "$got"
  store_redacted "$tmp/ctx2" "$tmp/ctx2.out"
  cmp -s "$tmp/ctx2" "$tmp/ctx2.out" && got="$REPLY,byte-identical" || got="$REPLY,changed"
  expect_eq store_unredacted_copies_raw no,byte-identical "$got"
  got="$(summarize "$OUT")"
  expect_eq summary_verdict verdict=INCOMPLETE "$(grep '^verdict=' <<<"$got")"
  expect_eq summary_answers source_answer=4 "$(grep '^source_answer=' <<<"$got")"
  expect_eq summary_errors source_error=2 "$(grep '^source_error=' <<<"$got")"
  expect_eq summary_http_200 http_200=6 "$(grep '^http_200=' <<<"$got")"
  expect_eq import_b09_rate_limited 'B09,Who are the bridge researchers?,answer: Carol and Dave,NOT ANSWERED http=429 error=RATE_LIMITED message=slow down,,,,,' "${imp[8]}"
  rm -rf -- "$tmp"
  WORK_DIR=""

  if ((fails > 0)); then
    marker "SELF-TEST RESULT status=FAILED checks=$checks failures=$fails"
    exit 1
  fi
  marker "SELF-TEST RESULT status=PASSED checks=$checks failures=0"
}

# ---- Capture mode ------------------------------------------------------------------------------------------

run_capture() {
  local env_name="$1" approved=0 e
  shift
  (($# == 0)) || die 2 "unknown argument: $1"
  for e in "${APPROVED_ENVIRONMENTS[@]}"; do [[ "$env_name" == "$e" ]] && approved=1; done
  ((approved)) || die 2 "environment '$env_name' is not approved (approved: dev)"
  local tool
  for tool in curl date sha256sum sed grep cp mktemp chmod; do command -v "$tool" >/dev/null 2>&1 || die 2 "required tool not found on PATH: $tool"; done
  find_python || die 2 "Python 3.8+ (python3 or python) is required to read the JSON answers"
  local region="${SCHOLARCHAIN_AWS_REGION:-${AWS_REGION:-}}"
  [[ "$region" =~ ^[a-z]{2}(-[a-z]+)+-[0-9]$ ]] || die 2 "SCHOLARCHAIN_AWS_REGION (or AWS_REGION) is unset or invalid"
  BASE_URL="${SCHOLARCHAIN_SMOKE_BASE_URL:-}"
  BASE_URL="${BASE_URL%/}"
  [[ "$BASE_URL" =~ ^http://scholarchain-${env_name}-api-[A-Za-z0-9-]+\.${region}\.elb\.amazonaws\.com$ ]] ||
    die 2 "SCHOLARCHAIN_SMOKE_BASE_URL must be the dev ALB URL"
  [[ -n "${SCHOLARCHAIN_SMOKE_API_KEY:-}" ]] || die 2 "SCHOLARCHAIN_SMOKE_API_KEY is not set; nothing sent"
  [[ "$SCHOLARCHAIN_SMOKE_API_KEY" =~ ^[!-~]+$ ]] || die 2 "SCHOLARCHAIN_SMOKE_API_KEY has whitespace or control characters"
  OUT="${SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR:-}"
  [[ -n "$OUT" ]] || die 2 "SCHOLARCHAIN_EXPERIMENT_OUTPUT_DIR is not set (run-experiment.sh sets it)"
  [[ -d "$OUT" && ! -L "$OUT" ]] || die 3 "output directory missing or a symlink: $OUT"
  read_sheet "$SHEET" || die 3 "rating sheet missing or not the committed 10-row blank sheet: $SHEET"
  local f
  for f in capture.csv g4-answer-capture.csv summary.txt; do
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
  marker "ENV environment=$env_name region=$region base_url=$BASE_URL api_key=(set, not printed) cases=${#CASE_ID[@]} spacing_s=$SPACING_SECONDS"
  local hc
  hc="$(curl --silent --max-time "$REQUEST_MAX_TIME_SECONDS" --connect-timeout "$CONNECT_TIMEOUT_SECONDS" \
    --output /dev/null --write-out '%{http_code}' "$BASE_URL/healthz" 2>/dev/null || true)"
  [[ "$hc" == "200" ]] || die 3 "preflight GET /healthz returned ${hc:-none}; nothing sent"
  marker "PREFLIGHT healthz=200"
  capture_all
  summarize "$OUT" >"$OUT/summary.txt" || die 4 "summary derivation failed; raw capture.csv kept"
  local line
  while IFS= read -r line; do marker "SUMMARY $line"; done <"$OUT/summary.txt"
  if ((TRANSPORT_FAIL)); then
    marker "RESULT status=TRANSPORT_FAILURE (outputs kept)"
    exit 4
  fi
  marker "RESULT status=COMPLETED"
}

# ---- Entry point ---------------------------------------------------------------------------------------------

if [[ $# -lt 1 ]]; then
  printf 'usage: bash load-tests/answer-capture.sh dev\n       bash load-tests/answer-capture.sh --self-test\n' >&2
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
  *) run_capture "$@" ;;
esac

Offline self-test fixture for load-tests/idempotency-probe.sh (bash load-tests/idempotency-probe.sh --self-test).
Owner: experiment-engineer. Synthetic data only; nothing here was observed from the API.

body-answer.json      response-shaped answer body (QueryResponse field order: queryId first, top-level status)
body-conflict.json    response-shaped error body (ErrorBody: error, message, traceId, retryable)
headers-replayed.txt  response headers with a mixed-case Idempotent-Replayed: True (parsed as "true")
headers-fresh.txt     response headers without Idempotent-Replayed (parsed as "absent")
probe.csv             three rows in which every expectation holds
summary.expected      written by hand from probe.csv:
                      - same key on all three rows -> same_key_all_three yes
                      - r1 200, header absent; r2 200, header true
                      - r1 and r2 share query_id q-0123456789abcdef and body_sha256 aaaa... -> yes, yes
                      - r3 409 with IDEMPOTENCY_CONFLICT
                      - 9 checks, 9 MATCH, 0 DIFFERS, 0 NOT_OBSERVED, no 429, no 000, no missing row
                        -> verdict ALL_MATCH
The DIFFERS, INCONCLUSIVE_RATE_LIMITED, INCOMPLETE (missing row), INCOMPLETE (000 transport failure),
key-choice (--key=auto, --key-from), and wrong-header variants are built inline in self_test.

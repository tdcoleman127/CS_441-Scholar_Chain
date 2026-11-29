# Phase 17 final smoke record: dev (fixture runtime)

- Author: deploy-engineer, written 2026-11-29 (UTC) from the human's output files. The human ran
  `scripts/smoke-test.sh dev` and the optional supplementary GETs outside Claude, following
  `reports/deployments/phase-17/human-commands-smoke.md`. deploy-engineer did not run the script.
  It read only the human's output directory (not the key directory) and the services source.
- Account ending 9340, us-east-1, environment dev. HEAD at the run: 9124aca plus the committed
  release manifest and command file (per the orchestrator; this agent did not observe the
  human's `git rev-parse HEAD` output, which the log does not contain).
- Settings (log line 2): `expected_sha=0c827107c5a0d8271619b013f81e5e9fa47b896a`, `require_ready=1`,
  `api_key=(set, not printed)`, question "Who are the coauthors of Alice Adams?".

## Files (copies of the human's outputs)

| Copy | Source | Changes |
|---|---|---|
| `smoke-dev-redacted.txt` | `smoke-dev.log` (23 lines) | none needed |
| `supplement-redacted.txt` | `supplement.log` | none needed |
| `explain-redacted.json` | `explain.json` | none needed |
| `query-evidence-redacted.json` | `query-evidence.json` | none needed |

Redaction check: exact search for the account ID returns 0 in every file of this directory
(SHA256SUMS lists them). No user-profile path, no `Authorization`/`Bearer` text, no key value. The
12-digit digit runs inside the evidence-ID hex (`...0748368565167c...`) are not the account ID. The
public dev ALB DNS name is kept, as in Phase 14. The copies end in `.txt` instead of `.log` so the
`*.log` rule in `.gitignore` does not exclude them.

## smoke-test.sh checks

| # | Check | Result |
|---|---|---|
| 1 | healthz | PASS, 200 |
| 2 | readyz (REQUIRE_READY=1) | PASS, 200 |
| 3 | query-unauthenticated | PASS, 401 UNAUTHENTICATED (blocked case) |
| 4 | query-authenticated | PASS, 200, `qry-f4dd26baf3aa83313e19ac9a27b95adc`, status ANSWERED: Alice Adams coauthored with Bob Brown |
| 5 | idempotent-replay | PASS, 200, replayed=true, same query ID |
| 6 | idempotency-conflict | PASS, 409 IDEMPOTENCY_CONFLICT |
| 7 | claim-evidence | PASS, 200, `evidence:v1:6bf64b1d97dc038a8dfa0748368565167c0a5e13da397b14e2be51587ce6116c` |
| 8 | invalid-field | PASS, 400 INVALID_FIELD (rejected-request case) |
| 9 | revision | PASS, task `b9c5ead981f74e26a85fe7a9a29edbc4`, tag `0c827107...b47896a` |

Verbatim: `[smoke-test] RESULT status=PASSED expected_sha=0c827107c5a0d8271619b013f81e5e9fa47b896a ready=1`, then `exit=0`.

The script has no unsupported-question case. The blocked and rejected cases are checks 3, 6 and 8.

## Supplementary GETs (outside smoke-test.sh, same query ID)

| Route | Status | Observation |
|---|---|---|
| `GET /v1/queries/qry-f4dd.../evidence` | 200 | 3 items: graph-node Alice Adams (`evidence:v1:360d981c...ae76`), graph-edge `coedge:v1:f41afa94...68e2` (`evidence:v1:6bf64b1d...116c`, the same ID check 7 fetched), graph-node Bob Brown (`evidence:v1:d8e4cb30...bc94`). Each has a `sha256:` content hash and an href |
| `GET /v1/explain/qry-f4dd...` | 403 | `{"error":"FORBIDDEN","message":"The caller lacks the 'query:read' permission for this resource.", ...,"retryable":false}` |

Explain 403, diagnosis from the read-only source:
- `modules/services/.../api/Router.scala` lines 206-213: `/v1/explain/{queryId}` is
  `read(req, Scope.QueryRead)`, which is wire scope `query:read` (`security/Auth.scala` line 13).
  `/v1/queries/{queryId}/evidence` (lines 153-157) and `/v1/evidence/{id}` need `Scope.EvidenceRead`.
  `POST /v1/query` needs `Scope.QueryWrite`.
- A principal's scopes come from its entry in `SCHOLARCHAIN_API_KEYS` (Auth.scala lines 31, 64, 105:
  a digest plus a scope list, injected from the API-key digest secret).
- The smoke key's principal therefore has `query:write` and `evidence:read` (checks 4-8 and the
  query-evidence GET passed) but not `query:read`. smoke-test.sh documents only those two scopes as
  required, so the key matches what it was provisioned for.
- Verdict: intended authorization, not a code defect. Explain was not exercised live. Covering it
  needs a key whose principal has `query:read`. That is a change to the API-key secret: a security
  change that the human decides and applies (docs/agents.md section 8). If explain should become part
  of the smoke script, that is infra-engineer's script. Neither was changed.

## Gate summary

| Item | Status |
|---|---|
| Query answered with evidence | PASS (checks 4 and 7; query-evidence 200) |
| Evidence endpoint for that answer | PASS |
| Explain endpoint for that answer | NOT VERIFIED live (403, smoke key lacks `query:read`) |
| Deployed revision | PASS (0c82710, digest per release manifest) |
| Rollback | none (no gate failed) |

Runtime is fixture mode (synthetic LocalFixture, 7 researchers). Neptune, S3 Vectors and LLM answers
were not exercised.

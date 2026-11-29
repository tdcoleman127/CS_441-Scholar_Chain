# Release manifest addendum 01: final smoke test (phase-17-final, dev)

- Author: deploy-engineer, 2026-11-29 (UTC). This addendum completes section 9 ("Final smoke
  test") of `manifest.md`. `manifest.md` and its `SHA256SUMS` are committed and stay unchanged:
  deploy-engineer writes only new release files. This file is sealed by `SHA256SUMS-addendum-01`.
- Source of truth: `reports/deployments/phase-17/smoke-record-dev.md` and the copies beside it,
  indexed by `reports/deployments/phase-17/SHA256SUMS`.

## Section 9 result (supersedes "pending")

| Item | Result |
|---|---|
| Runner | the human, outside Claude, with `reports/deployments/phase-17/human-commands-smoke.md` blocks 1-3 |
| `scripts/smoke-test.sh dev` | `RESULT status=PASSED expected_sha=0c827107c5a0d8271619b013f81e5e9fa47b896a ready=1`, `exit=0`; 9 of 9 checks PASS |
| Query | "Who are the coauthors of Alice Adams?" gives 200 ANSWERED, `qry-f4dd26baf3aa83313e19ac9a27b95adc` |
| Claim evidence | `GET /v1/evidence/evidence:v1:6bf64b1d97dc038a8dfa0748368565167c0a5e13da397b14e2be51587ce6116c` gives 200 |
| Query evidence (supplementary GET) | `GET /v1/queries/qry-f4dd.../evidence` gives 200, 3 graph items with sha256 content hashes |
| Explain (supplementary GET) | `GET /v1/explain/qry-f4dd...` gives 403 FORBIDDEN, "lacks the 'query:read' permission". The route needs `query:read` (Router.scala lines 206-213). The smoke key's principal holds `query:write` and `evidence:read` only. This is intended authorization, not a defect. Explain and its `promptVersions` map remain NOT_VERIFIED live |
| Blocked and rejected cases | 401 UNAUTHENTICATED (no key), 409 IDEMPOTENCY_CONFLICT, 400 INVALID_FIELD |
| Deployed revision | task `b9c5ead981f74e26a85fe7a9a29edbc4` runs tag `0c827107...b47896a` (check 9) |
| Rollback | none |

Fixture mode only: Neptune, S3 Vectors and LLM answers were not exercised.

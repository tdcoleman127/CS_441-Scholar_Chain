# Phase 17 step 3: final smoke test and release manifest: deploy-engineer report (condensed)

Assembled by the orchestrator from deploy-engineer's reports, 2026-11-29 (UTC). Account ID redacted.

```text
Dispatch 1: BLOCKED-ON human (API key holder); release manifest written.
- reports/releases/phase-17-final/manifest.md (sha256 6b59d602bfcfa01b375ba176cae48aee8b4bc5ce84ae844a4685d6a57be9335a)
  + SHA256SUMS (OK); reports/deployments/phase-17/human-commands-smoke.md.
- Deployed image is 0c827107c5a0d8271619b013f81e5e9fa47b896a (Phase 14), digest sha256:12049aab...94a2, task
  definitions scholarchain-dev-api:2 / scholarchain-dev-worker:2; api task runs in fixture mode. No services, core,
  storage, docker or build change between 0c82710 and HEAD. Pipeline jar SHAs: ce6209f (Phase 15), dbaecd3 (Phase 16).
- NOT_VERIFIED in the manifest: plan file bytes (cited), S3 jar content (size only), S3 copies of ce6209f jars, Spark
  SHA-512 vs Apache's published value, model IDs in the deployed task environment, live promptVersions, sbt clean
  check (test-engineer). Test counts cited from Phase 16 step 5 (793 / 0 failed / 2 skipped).
- Health: api 1/1, rollout COMPLETED, 0 failed tasks; 0 alarms in ALARM at 2026-11-29T08:51Z.
Human run (outside Claude; settings EXPECTED_SHA=0c82710..., REQUIRE_READY=1, QUESTION "Who are the coauthors of
Alice Adams?"): "[smoke-test] RESULT status=PASSED expected_sha=0c827107c5a0d8271619b013f81e5e9fa47b896a ready=1",
exit=0; explain status=403; query-evidence status=200.
Dispatch 2: COMPLETE.
- All 9 smoke checks passed; qry-f4dd26baf3aa83313e19ac9a27b95adc ANSWERED; evidence for its claim 200; rejections
  401 UNAUTHENTICATED, 409 IDEMPOTENCY_CONFLICT, 400 INVALID_FIELD. query-evidence 200 with 3 graph items (sha256 each).
- Explain 403: "The caller lacks the 'query:read' permission"; route requires query:read (Router.scala:206-213);
  the smoke key holds query:write and evidence:read only (documented scopes). Authorization as designed, not a defect;
  explain stays NOT_VERIFIED live (covering it needs a query:read key: human security decision).
- Files: reports/deployments/phase-17/ smoke-record-dev.md, smoke-dev-redacted.txt, supplement-redacted.txt,
  explain-redacted.json, query-evidence-redacted.json, SHA256SUMS (6/6 OK).
- Manifest not edited (role writes new report files only): reports/releases/phase-17-final/
  manifest-addendum-01-smoke.md (sha256 b8fdb2f69cbec29016f1259b6bf6bb90d39466928d95865a318f418458f1272a) +
  SHA256SUMS-addendum-01; manifest.md still verifies.
- Exact account grep 0 across all 11 files.
```

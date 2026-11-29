# Phase 17 step 3: final smoke test, actions for the human (one file)

Author: deploy-engineer, 2026-11-29T08:51Z. The deploy-engineer session has no
`SCHOLARCHAIN_SMOKE_API_KEY`, and this agent never reads the key file, so the human runs the smoke
test outside Claude. Afterwards deploy-engineer records the result under
`reports/deployments/phase-17/` (redacted copy, SHA256SUMS, exact account grep 0).

## What it does and costs

- `scripts/smoke-test.sh dev`: 1 GET /healthz, 1 GET /readyz, 1 anonymous POST /v1/query (expects
  401), 4 authenticated POST /v1/query (query, idempotent replay, idempotency conflict, unknown
  field, which expects 400), 1 GET /v1/evidence/{id} for the first claim, then read-only
  `aws ecs list-tasks` and `describe-tasks`. It changes nothing. Cost: cents (ALB and Fargate are
  already running).
- Optional block 2 adds two read-only GETs that the script does not cover: `/v1/explain/{queryId}`
  and `/v1/queries/{queryId}/evidence` for the query that check 4 answered.

## Why these settings

- `SCHOLARCHAIN_SMOKE_EXPECTED_SHA=0c827107c5a0d8271619b013f81e5e9fa47b896a`: the running api task
  (`b9c5ead981f74e26a85fe7a9a29edbc4`, task definition `scholarchain-dev-api:2`) runs image tag
  `0c827107...b47896a`, digest `sha256:12049aab...94a2` (read-only describe, 2026-11-29T08:50Z).
  HEAD is `9124aca`, so the script default (`git rev-parse HEAD`) would fail check 9 by design.
- `SCHOLARCHAIN_SMOKE_QUESTION="Who are the coauthors of Alice Adams?"`: the runtime is in fixture
  mode (`service.started` `"mode":"fixture"`, 7 researchers). Alice Adams is a LocalFixture
  researcher (Phase 14 smoke and the Phase 16 B01 capture both answered it). The script default
  (Ada Sample 0001) comes from the dblp sample, not from the fixture.
- `SCHOLARCHAIN_SMOKE_REQUIRE_READY=1`: Phase 14 passed with ready=1, and fixture mode composes no
  UnavailableGraphStore, so a not-ready result should fail, not pass as EXPECTED-FAIL.
- `AWS_PROFILE=scholarchain-readonly`: check 9 only reads ECS.

## 1. Smoke test (Git Bash, outside Claude)

```bash
cd "/c/Users/figge/OneDrive/Desktop/UIC Folder/CS 441/CS_441-Scholar_Chain"
git status --porcelain            # expect no output
git rev-parse HEAD                # expect 9124aca11d3f81db78184e902c68ea61d9baa6fd (or the commit you approve)
aws sso login --sso-session scholarchain
export AWS_PROFILE=scholarchain-readonly SCHOLARCHAIN_AWS_REGION=us-east-1
export SCHOLARCHAIN_SMOKE_BASE_URL="http://$(aws elbv2 describe-load-balancers --names scholarchain-dev-api --query 'LoadBalancers[0].DNSName' --output text --profile scholarchain-readonly --region us-east-1)"
export SCHOLARCHAIN_SMOKE_API_KEY="$(tr -d '\r\n' < "$HOME/.scholarchain-local/dev-smoke-api-key")"
export SCHOLARCHAIN_SMOKE_EXPECTED_SHA=0c827107c5a0d8271619b013f81e5e9fa47b896a
export SCHOLARCHAIN_SMOKE_REQUIRE_READY=1
export SCHOLARCHAIN_SMOKE_QUESTION="Who are the coauthors of Alice Adams?"
mkdir -p "$HOME/scholarchain-phase17"
bash scripts/smoke-test.sh dev 2>&1 | tee "$HOME/scholarchain-phase17/smoke-dev.log"
echo "exit=${PIPESTATUS[0]}" | tee -a "$HOME/scholarchain-phase17/smoke-dev.log"
```

Expected last lines: `[smoke-test] RESULT status=PASSED expected_sha=0c827107... ready=1` and
`exit=0`. Keep the shell open for block 2, or skip block 2 and unset the key now.

## 2. Optional: explain and query-evidence for the same answer (same shell)

The key goes to curl through a mode-600 header file, never on the command line, as in the script.

```bash
D="$HOME/scholarchain-phase17"
QID="$(grep -oE 'query_id=qry-[0-9a-f]{32}' "$D/smoke-dev.log" | head -n 1 | cut -d= -f2)"; echo "QID=$QID"
( umask 077; printf 'Authorization: Bearer %s\n' "$SCHOLARCHAIN_SMOKE_API_KEY" > "$D/auth-header" )
curl -sS --max-time 20 -o "$D/explain.json" -w 'explain status=%{http_code}\n' -H "@$D/auth-header" "$SCHOLARCHAIN_SMOKE_BASE_URL/v1/explain/$QID" | tee -a "$D/supplement.log"
curl -sS --max-time 20 -o "$D/query-evidence.json" -w 'query-evidence status=%{http_code}\n' -H "@$D/auth-header" "$SCHOLARCHAIN_SMOKE_BASE_URL/v1/queries/$QID/evidence" | tee -a "$D/supplement.log"
rm -f "$D/auth-header"
```

A 403 FORBIDDEN means the smoke key lacks the `query:read` scope. Record it as it is; do not
change the key.

## 3. Clean up the shell

```bash
unset SCHOLARCHAIN_SMOKE_API_KEY
ls -l "$HOME/scholarchain-phase17"   # smoke-dev.log, and supplement.log, explain.json, query-evidence.json if block 2 ran
```

Then tell the orchestrator that the run is done. deploy-engineer reads only
`$HOME/scholarchain-phase17/` (never `.scholarchain-local`), and writes the redacted copies,
SHA256SUMS, and the smoke record under `reports/deployments/phase-17/`.

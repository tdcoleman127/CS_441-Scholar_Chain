# D c3 (4th level): commands for the human

Owner: experiment-engineer. The human runs these in Git Bash outside Claude, from the repository root. Agents cannot run them, because the guard blocks agents from referencing the smoke API key variable.

- Manifest: `experiments/phase-15/D-query-load/manifest-c3.json` (clients 3, warm-up 30 s, duration 120 s, max duration 300 s, cost share 0.17 of the extension bound).
- Design: `experiments/phase-15/D-query-load/plan.yaml`, section `fourth_level_c3`.

Prerequisite: `experiments/**` and `load-tests/**` are committed. `run-experiment.sh` refuses an untracked manifest and a dirty tree. Untracked files under `experiments/results/` are allowed.

## 1. Preflight

```bash
cd "/c/Users/figge/OneDrive/Desktop/UIC Folder/CS 441/CS_441-Scholar_Chain"
git status --porcelain        # must print nothing
bash load-tests/query-load.sh --self-test | tail -n 1     # SELF-TEST RESULT status=PASSED checks=101 failures=0
bash experiments/phase-15/tools/validate-manifest.sh experiments/phase-15/D-query-load/manifest-c3.json | tail -n 1   # status=VALID exit=0 mode=exact
```

## 2. Session and environment

The API key is read from the local key file. It is never typed on a command line or printed.

```bash
aws sso login --sso-session scholarchain
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
export SCHOLARCHAIN_AWS_REGION=us-east-1
export SCHOLARCHAIN_AWS_READONLY_PROFILE=scholarchain-readonly
export SCHOLARCHAIN_SMOKE_BASE_URL="http://$(aws elbv2 describe-load-balancers --names scholarchain-dev-api --query 'LoadBalancers[0].DNSName' --output text --profile scholarchain-readonly --region us-east-1)"
echo "$SCHOLARCHAIN_SMOKE_BASE_URL"     # expect http://scholarchain-dev-api-<id>.us-east-1.elb.amazonaws.com
export SCHOLARCHAIN_SMOKE_API_KEY="$(tr -d '\r\n' < "$HOME/.scholarchain-local/dev-smoke-api-key")"
```

## 3. ECS task count before the run

The count goes to a file outside the sealed run directory. Container Insights is off at commit c0a35cf, so there is no RunningTaskCount metric.

```bash
TC="experiments/results/p15-d-ecs-taskcount-$(date -u +%Y%m%dT%H%M%SZ).txt"
printf 'before %s desired running pending: ' "$(date -u +%FT%TZ)" >> "$TC"
aws ecs describe-services --cluster scholarchain-dev --services scholarchain-dev-api --query 'services[0].[desiredCount,runningCount,pendingCount]' --output text --profile scholarchain-readonly --region us-east-1 >> "$TC"
```

## 4. Run c3 (30 s warm-up + 120 s)

```bash
bash scripts/run-experiment.sh experiments/phase-15/D-query-load/manifest-c3.json
```

## 5. ECS task count after the run, then remove the key from the shell

```bash
printf 'after %s desired running pending: ' "$(date -u +%FT%TZ)" >> "$TC"
aws ecs describe-services --cluster scholarchain-dev --services scholarchain-dev-api --query 'services[0].[desiredCount,runningCount,pendingCount]' --output text --profile scholarchain-readonly --region us-east-1 >> "$TC"
unset SCHOLARCHAIN_SMOKE_API_KEY
```

## 6. Paste back

```bash
cat "$TC"
d="$(ls -d experiments/results/p15-d-query-load-c3/*/ | tail -n 1)"
grep -h -e '"run_id"' -e '"git_sha"' -e '"start_utc"' -e '"end_utc"' -e '"status"' -e '"command_exit"' "$d/run.json"
cat "$d/load-window.txt" "$d/summary.txt"
(cd "$d" && sha256sum -c SHA256SUMS)
bash load-tests/query-load.sh --summarize "$d" | cmp - "$d/summary.txt" && echo REPRODUCED
```

Also paste the `[run-experiment] RESULT` line and any FAIL line. A refused or failed run is kept and reported, never rerun silently. Do not edit anything under `experiments/results/`.

After the paste-back, experiment-engineer runs `bash experiments/phase-15/tools/make-plots.sh`, and the c3 point appears in `plots/d-query-load.svg`. Until the regenerated plots are committed, `make-plots.sh --check` reports NOT-REPRODUCED. That is by design: a new raw run changes the derived figure.

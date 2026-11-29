# Phase 16 evaluation: actions for the human (one file)

None of these blocks the freeze of the measured results. Every run an agent may make was made.
No download was needed: the group-2 audit read the Part A tables that the human already
downloaded for step 1 (outside the repository; checksums in raw/g2-provenance-audit.txt).

## 1. Human rating (group 4, usefulness and clarity)

### 1a. Capture the 10 answers from the dev API (fixture mode)

Prerequisites:
- Commit `load-tests/answer-capture.sh` and `experiments/phase-16/eval/**` first. `run-experiment.sh`
  refuses an untracked manifest, an untracked load generator, and a dirty tree.
- The dev API task is running.

The run sends 10 POST /v1/query requests, 1.0 s apart, and nothing else. It makes no AWS change;
cost is cents (bound USD 0.05). The key is loaded the same way as in
`experiments/phase-15/F-failure/human-commands.md`. Run in Git Bash, outside Claude:

```bash
cd "/c/Users/figge/OneDrive/Desktop/UIC Folder/CS 441/CS_441-Scholar_Chain"
bash load-tests/answer-capture.sh --self-test | tail -n 1     # SELF-TEST RESULT status=PASSED checks=34 failures=0
aws sso login --sso-session scholarchain
export SCHOLARCHAIN_AWS_REGION=us-east-1 SCHOLARCHAIN_AWS_READONLY_PROFILE=scholarchain-readonly
export SCHOLARCHAIN_SMOKE_BASE_URL="http://$(aws elbv2 describe-load-balancers --names scholarchain-dev-api --query 'LoadBalancers[0].DNSName' --output text --profile scholarchain-readonly --region us-east-1)"
export SCHOLARCHAIN_SMOKE_API_KEY="$(tr -d '\r\n' < "$HOME/.scholarchain-local/dev-smoke-api-key")"
bash scripts/run-experiment.sh experiments/phase-16/eval/manifest-g4-answer-capture.json
unset SCHOLARCHAIN_SMOKE_API_KEY
start experiments/phase-16/eval/tools/rating-editor.html
```

The run is sealed in `experiments/results/p16-g4-answer-capture/<run-id>/`, indexed by SHA256SUMS:
- raw `response-<case>.json` and `headers-<case>.txt`
- `capture.csv` and `summary.txt`
- `g4-answer-capture.csv`, which has the rating sheet's header with only the answer filled

If `summary.txt` says `verdict=INCOMPLETE`, keep the run (it is never deleted). A failed case shows
`NOT CAPTURED`, `NOT ANSWERED`, or `UNPARSED` as its answer text, and the editor flags it in red.

### 1b. Rate in the editor

In the editor (opened by the last command above; it works from file:// with no network):
1. Click **Import CSV** and choose
   `experiments/results/p16-g4-answer-capture/<run-id>/g4-answer-capture.csv`. All 10 answers
   appear, each with its source shown. B01 also keeps its earlier sealed-run note.
2. Give each case 1-5 for usefulness and for clarity, add initials and notes. The progress counter
   shows how many cases are rated. rated_utc is filled automatically. A draft is kept in the
   browser when storage is available.
3. Click **Export CSV**. Save the download as
   `experiments/phase-16/eval/g4-human-ratings-v1-filled.csv`. It has exactly the header of the blank
   sheet. To resume later, Import that file.

Fallback without the capture: fill in a copy of `experiments/phase-16/eval/g4-human-rating-sheet-v1.csv`
by hand and save it under the same filled name.

Rubric:
- Usefulness: 5 answers the question fully with evidence; 4 answers it with a minor gap; 3 partly
  answers it; 2 mostly fails to answer it; 1 is wrong or misleading. For an abstention, rate whether
  it correctly says why no answer is given and what is missing.
- Clarity: 5 clear without rereading; 4 small wording issues; 3 understandable with effort;
  2 confusing; 1 unreadable.

The service fixture (`LocalFixture`) and the test fixture (`RuntimeFixtures`) are separate synthetic
data sets, so an answer can differ from the "expected" column. Note that in `notes`. The experiment
owner then appends the filled file's sha256 to raw/SHA256SUMS as a new entry.

## 2. Archive (when committing the phase)

```
git add experiments/phase-16/eval load-tests/answer-capture.sh
git status --short experiments/phase-16/eval load-tests
```
All raw files are `.txt`, `.gz`, or `SHA256SUMS`, so the `*.log` ignore rule does not apply.
Confirm `raw/SHA256SUMS` is listed, then verify:
```
cd experiments/phase-16/eval/raw && sha256sum -c SHA256SUMS
```

## 3. Record approval

The offline runs had cost bound USD 0; the work order relayed by the orchestrator is their only
approval. Run 1a (answer capture) has bound USD 0.05 and needs your approval before you run it.
Record both, or reject them, in `docs/agent-runs/phase-16/human-gate.md`.

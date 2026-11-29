# Phase 16 evaluation: actions for the human (one file)

None of these blocks the freeze of the measured results. Every run an agent may make was made.
No download was needed: the group-2 audit read the Part A tables that the human already
downloaded for step 1 (outside the repository; checksums in raw/g2-provenance-audit.txt).

## 1. Human rating (group 4, usefulness and clarity)

Fill in `experiments/phase-16/eval/g4-human-rating-sheet-v1.csv`: 10 benchmark questions, 1-5 scales.
Rubric:
- Usefulness: 5 answers the question fully with evidence; 4 answers it with a minor gap; 3 partly
  answers it; 2 mostly fails to answer it; 1 is wrong or misleading. For an abstention, rate whether
  it correctly says why no answer is given and what is missing.
- Clarity: 5 clear without rereading; 4 small wording issues; 3 understandable with effort;
  2 confusing; 1 unreadable.

The answer text must come from the running fixture service (any way you already use, for example
the local fixture runtime with `SCHOLARCHAIN_RUNTIME_MODE=fixture`). The service fixture
(`LocalFixture`) and the test fixture (`RuntimeFixtures`) are separate synthetic data sets, so an
answer can differ from the "expected" column; note that in `notes`. Save the filled sheet as a new
file `g4-human-rating-sheet-v1-filled.csv` (do not edit the blank one), then the experiment owner
adds its sha256 to a new raw manifest.

## 2. Archive (when committing the phase)

```
git add experiments/phase-16/eval
git status --short experiments/phase-16/eval
```
All raw files are `.txt`, `.gz`, or `SHA256SUMS`, so the `*.log` ignore rule does not apply.
Confirm `raw/SHA256SUMS` is listed, then verify:
```
cd experiments/phase-16/eval/raw && sha256sum -c SHA256SUMS
```

## 3. Record approval

The work order relayed by the orchestrator is the only approval for this offline run (cost bound
USD 0). Record it, or reject the run, in `docs/agent-runs/phase-16/human-gate.md`.

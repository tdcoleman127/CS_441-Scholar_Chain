# Phase 17 step 1: Phase 16 carry-overs: experiment-engineer report (condensed)

Assembled by the orchestrator from experiment-engineer's final report, 2026-11-29 (UTC). HEAD 011ffb5; no AWS;
no commit by the agent.

```text
STATUS: COMPLETE
1. review-02 minor 3: load-tests/answer-capture.sh now sets `redacted` only when an account pattern is found in the
   body or headers; otherwise files are copied byte for byte (CRLF headers stay raw); header comment matches the code.
   7 new self-test checks; 3 fail on the old rule (scratchpad copy: SELF-TEST RESULT status=FAILED checks=41
   failures=3, Git Bash only, where sed strips CR).
   Sealed run p16-g4-answer-capture-20261129T030752Z-3a0614bff2c8 unchanged; known issue recorded in
   experiments/phase-16/eval/results.md Part 1 and manifest.yaml known_issues: no body was redacted (all 10 bodies
   match Content-Length; no <account-redacted> in any file).
2. Ratings checksum: human-entered file kept out of raw/; new experiments/phase-16/eval/human-inputs.SHA256SUMS
   (38b11c84...12c9f *g4-human-ratings-v1-filled.csv); manifest.yaml human_inputs, 2026-11-29T06:00:55Z.
3. [answer-capture] SELF-TEST RESULT status=PASSED checks=41 failures=0
   [derive] RESULT status=REPRODUCED files=21
   sha256sum -c raw/SHA256SUMS: 8/8 OK; sha256sum -c human-inputs.SHA256SUMS: OK
Changed: load-tests/answer-capture.sh, experiments/phase-16/eval/manifest.yaml, experiments/phase-16/eval/results.md;
new experiments/phase-16/eval/human-inputs.SHA256SUMS.
```

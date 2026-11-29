# Phase 17 review round 1: code-reviewer (final repository review, HEAD 2fd3c19)

Assembled by the orchestrator from code-reviewer's final report, 2026-11-29 (UTC).

VERDICT: REQUEST_CHANGES (3 MAJOR, 3 MINOR)

Verified: 20+ final-report numbers against evidence, all match (9520/37436/215511/76.6 s/200.1 s; 23150/36594/5209/
7948/795/163; 7233/74/815/7381/lp7; k-core 44/12; P 0.889, R 0.348, F1 0.500, sweep 0.595; 157527 (73 %); 1305;
D 66-96 % and p99 113-509 ms; F4 38.0 s; scaling bounds; costs 2.60+1.30+0.12=4.02, NAT-2 at most 1.38; G6 14/28,
23, 23/38/5/124; checkov 594/0/48; smoke 9/9; 18 agents; 11 TF modules; nova-2 vs titan). Honest gaps (criteria 2,
5-9, 6), four-way work split, failures table, cost-as-estimate labels stated plainly. Only Phase 17 change outside docs
and evidence: load-tests/answer-capture.sh (bash -n OK). No constitutional path changed; Phase 17 paths match owners.

Findings:
1. MAJOR: docs/agent-runs/phase-17/cleanup-dryrun-dev.log not committed (.gitignore:14 `*.log`); linked from
   README.md:485, :686 (D20), reports/final-report.md:534, docs/demo-script.md:270, docs/runbook.md:254; broken in a
   fresh clone; "cleanup rehearsed" gate item lacks committed evidence. Owner: human (force-add).
2. MAJOR: docs/agent-runs/phase-00-09-review.md:346 contained the real 12-digit account ID (since 67c13e0); the only
   non-dummy account ID in tracked files. Owner: human (redact at HEAD; decide on history).
3. MAJOR: README.md stale at release HEAD: line 28 final report "not yet written"; D18 (:684) "pending pass B";
   D04 (:670) clean-checkout check pending (clean-checkout-check.md records success 793/0); D03 (:669) "Phase 17 in
   progress". Owner: documentation-engineer.
4. MINOR: README known limitations inconsistent with the final report: criterion 6 "bears on" (README.md:609) vs "not
   met in practice" (final-report.md:456, :11); README.md:646 cost "about USD 4.02 itemized" omits NAT window 2 (at most
   ~USD 1.38) and non-itemized costs (final-report.md:393-395). Owner: documentation-engineer.
5. MINOR: clean-checkout result described as unavailable in reports/final-report.md:301-302, docs/demo-script.md:107-108,
   docs/threat-model.md header; sealed manifest.md:107 NOT_VERIFIED (pending). Owners: documentation-engineer (docs);
   deploy-engineer (new addendum).
6. MINOR: docs/threat-model.md:99 cites RR-01 to RR-12; elsewhere RR-01 to RR-15. Owner: documentation-engineer.
Risk: the account ID remains in git history; a HEAD fix does not remove it.

## Repairs

- Finding 2: orchestrator redacted docs/agent-runs/phase-00-09-review.md:346 to `arn:aws:sts::<account>:...`
  (Edit tool; docs/agent-runs is orchestrator-assembled). `git grep -F` for the exact account ID in the working tree: 0.
  History not rewritten (human decision).
- Findings 3, 4, 5 (docs), 6: documentation-engineer updated README.md (D03, D04, D18, line 28; criterion 6 "not met
  in practice"; costs as estimates incl. NAT window 2 and non-itemized costs; known-issue line now names Phase 16
  review-01 minors; deviations row cites the Phase 15 human-gate "Deadline extended by two days" entry, wording for
  the human to confirm), reports/final-report.md section 15, docs/demo-script.md item 7, docs/threat-model.md header
  and RR-01 to RR-15, docs/evaluation.md missing-data item. Agent observed `LINKCHECK files=12 links=463 broken=0
  untracked=0` (anchors and git ls-files checked); 0 twelve-digit numbers, 0 emails.
- Finding 1: human force-adds cleanup-dryrun-dev.log. Finding 5 (manifest part): deploy-engineer addendum.

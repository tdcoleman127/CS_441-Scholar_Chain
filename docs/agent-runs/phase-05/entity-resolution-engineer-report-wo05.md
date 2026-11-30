> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `9a6a0602-430c-40ff-940e-d35420f368ee`, subagent transcript `agent-ad4e9cb7ed9a9ddc0`, report delivered 2026-11-02T05:58:15Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: COMPLETE

The six features, ID rules, versioned policy, conflict detection, stub adjudicator, four output classes, review-queue export and evaluator are all in place. `sbt check` passes. The only labeled file in the repository is a synthetic test fixture I wrote, so none of the metrics below say anything about accuracy on real data.

OWNER: entity-resolution-engineer

WORK ORDER: WO-05, entity resolution (fast track), from docs/agent-runs/fast-track-phases-05-09.md section 4. Everything on its Deferred list was left out.

FILES CREATED (all under c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\entity-resolution\):
- src\main\scala\edu\uic\cs441\scholarchain\er\Normalize.scala: text and name normalization, `er-normalize-v1`.
- src\main\scala\edu\uic\cs441\scholarchain\er\Identifiers.scala: exact-ID rules for DOI, arXiv, ORCID, OpenAlex and S2, plus the per-namespace agreement and conflict comparison.
- src\main\scala\edu\uic\cs441\scholarchain\er\Features.scala: the six feature functions, `er-features-v1`.
- src\main\scala\edu\uic\cs441\scholarchain\er\Policy.scala: `ScoringPolicy`, loaded from config only; it refuses to load (fails closed) on bad or missing values. `withCoreSettings` maps the core `EntityResolutionSettings` onto it (auto-match becomes accept, review becomes reject).
- src\main\resources\scholarchain\er-policy-v1.conf: the versioned policy file.
- src\main\scala\edu\uic\cs441\scholarchain\er\Resolver.scala: status and path enums, the Adjudicator port with `AbstainAdjudicator` (`abstain-stub-v1`), `PairInput`, `ResolutionRecord`, and `Resolver.decide`.
- src\main\scala\edu\uic\cs441\scholarchain\er\HadoopCandidates.scala: reads Hadoop Job 5 output by wire format only. It matches modules/hadoop/.../hadoop/Blocking.scala:53-64 (MatchCandidateRecord), :47 (RawFeature), :168-182 (feature names) and :232 (`candidates` JSON Lines output).
- src\main\scala\edu\uic\cs441\scholarchain\er\Outputs.scala: writers for the four outputs and the review queue.
- src\main\scala\edu\uic\cs441\scholarchain\er\Evaluator.scala: the evaluator, plus `EvaluatorMain` and `ResolveMain`.
- src\test\scala\edu\uic\cs441\scholarchain\er\NormalizeIdentifiersSuite.scala (3 tests), FeaturesSuite.scala (3), ResolverSuite.scala (6), EvaluatorSuite.scala (1).
- src\test\resources\er\labeled-fixture.jsonl: 12 synthetic lines, each marked "SYNTHETIC unit-test fixture, not a gold label".

FILES MODIFIED: none. Nothing outside modules/entity-resolution was touched, including modules/core, modules/hadoop and build.sbt. No dependencies were added; Typesafe Config and uPickle come through core.

COMMANDS RUN:
- `sbt -batch "entityResolution/compile"`: the first run failed (`given` is a Scala 3 keyword used as a field name). I renamed it to `givenNames` and the second run succeeded.
- `sbt -batch "entityResolution/test"`: the first attempt was blocked by guard-dangerous because my `| grep` pattern contained the word "set". Rerun without the grep: Passed: Total 13, Failed 0.
- `sbt -batch fmt`: reformatted 4 + 8 sources, success.
- `sbt -batch check`: exit 0. Log is at C:\Users\figge\AppData\Local\Temp\claude\c--Users-figge-OneDrive-Desktop-UIC-Folder-CS-441-CS-441-Scholar-Chain\9a6a0602-430c-40ff-940e-d35420f368ee\scratchpad\check.log

TEST RESULTS (exact `sbt check` lines):
```
[info] Passed: Total 13, Failed 0, Errors 0, Passed 13      <- entity-resolution
[info] Passed: Total 145, Failed 0, Errors 0, Passed 145
[info] Passed: Total 35, Failed 0, Errors 0, Passed 35
[info] Passed: Total 66, Failed 0, Errors 0, Passed 66
[info] markTestRun: updated ...\.claude\.last-test-run
[success] Total time: 31 s, completed Nov 1, 2026, 11:57:01 PM
```
The format check passed and the ER compile showed no warnings.

Test coverage by rule family:
- **Normalization:** Unicode, punctuation, whitespace, initials, name order and DBLP homonym suffixes.
- **Exact IDs:** DOI resolver prefixes, arXiv versions and URLs, ORCID checksum, OpenAlex URL, S2; agreement, conflict, and conflict next to an agreement.
- **Features:** all six.
- **Policy:**
  - It loads from config and refuses swapped or missing thresholds.
  - Boundary cases at accept 0.8 / reject 0.5: 0.8 is accepted, 0.7999999 is unresolved, 0.5 is unresolved, 0.4999999 is rejected. Each is checked both on the band function and end to end through `decide`.
- **Conflict:** an ORCID conflict blocks the merge even when OpenAlex agrees.
- **Deterministic rules:** same-work reject, initials reject, name-plus-coauthor accept.
- **Adjudicator:** the stub abstains; a fake adjudicator that returns an identifier not among the candidates is refused.
- **Outputs:** Hadoop-format lines produce all four outputs, each with ER provenance plus both sides' source provenance; all four files and the review queue are written; a malformed line is reported.
- **Evaluator:** exact counts on the fixture.

VALIDATION RESULTS (the evaluator on the only labeled file present, the synthetic fixture):
- No human-labeled pairs exist in the repository.
- The guard blocks running main classes, so the evaluator ran inside EvaluatorSuite and printed its report into the `sbt check` log.
- These numbers only check the arithmetic. They are not accuracy results.

ASSUMPTIONS:
- An accepted pair maps to core `MatchOutcome.Merge`. Rejected maps to `NonMatch`. Unresolved and conflict both map to `NeedsReview`; `status` and `path` tell them apart.
- `decider` is `Rule` for exact and deterministic decisions, `Model` for probabilistic, `LlmAdjudication` for the adjudicated path.
- Decision provenance is `scholarchain-pipeline`, with the pair ID as the record ID and the ER run ID. The run ID must be a valid `run:v1:<64 hex>` ID or the resolver stops with an error.
- The arXiv version suffix is dropped for identity (core keeps it for stable IDs).
- A label only counts if `labeler` is non-blank, so every label can be traced to a reviewer.

RISKS:
1. **Core contract gaps (owner: domain-engineer).**
   - `MatchDecision` is shaped for one mention matched to one researcher. A pair decision has two mentions or two works, and the decision ID formula `matchDecisionId(mentionId, candidateResearcherId, policyVersion)` would give the same ID to different pairs that share a low mention when there is no candidate.
   - Work-scope pairs cannot use it at all, because `mentionId` must be a mention ID.
   - `MatchOutcome` has no conflict value, and there is no field for the match path.
   - My workaround: I emit an ER-local `ResolutionRecord` (schemaVersion 1) that reuses the core `MatchOutcome`, `MatchDecider` and `Provenance` types. Its `decisionId` is `erdecision:v1:<sha256>`, which is not a core `IdKind`.
   - Proposed fix: a pair-level decision contract, or a conflict outcome plus a path field.
2. **Hadoop candidates carry raw features, not names or ID values (owner: hadoop-engineer, against the blocking and feature spec I own under human decision 4).**
   - When reading Job 5 output, `nameSimilarity` is filled from `labelTokenJaccard`, not from Jaro-Winkler, and `initialsCompatibility` is unavailable.
   - Conflicts can be detected only from `orcidEqual`. Work-scope `sharedExactKeys` is recorded as a reason code and never takes the exact-ID path.
   - Policy v1 has one weight set, so these proxy scores sit on a different scale than scores computed from full entity views. The records are tagged `features:hadoop-raw-proxy-v1`.
   - The fix is to put normalized names and ID values into the candidate record.
3. Policy v1 is uncalibrated. The values are conservative starting guesses with no gold set behind them.
4. The evaluator's sweep can only move probabilistic-path pairs, because it re-scores the stored score.

MANUAL ACTION REQUIRED:
- Running `EvaluatorMain` and `ResolveMain` needs a main class, which the guard blocks for agents. The human can run them:
  - `sbt "entityResolution/runMain edu.uic.cs441.scholarchain.er.ResolveMain <candidates.jsonl> <outDir> <run:v1:id> [reviewLimit]"`
  - `sbt "entityResolution/runMain edu.uic.cs441.scholarchain.er.EvaluatorMain <labeled.jsonl> [policy.conf]"`
- The human should label about 50 pairs from `review-queue.jsonl`.

BLOCKED-ON OWNER: none
BLOCKED-ON EVIDENCE: none

NEXT GATE: code-reviewer review of modules/entity-resolution. After that, the human labels pairs and a gold-set evaluation is run with experiment-engineer.

POLICY VERSION: `er-policy-v1` (src/main/resources/scholarchain/er-policy-v1.conf, config path `scholarchain.entity-resolution.policy`). Supporting versions: features `er-features-v1`, normalization `er-normalize-v1`, decision record schema 1.

FEATURES (`er-features-v1`, a value of None means it cannot be computed for that pair):
1. **nameSimilarity:** Jaro-Winkler similarity (prefix scale 0.1, up to 4 characters) of the canonical names after normalization: accents removed, lowercase, punctuation to space, `Last, First` reordered, DBLP numeric suffix dropped. Mention pairs only.
2. **initialsCompatibility:** 1.0 when the surnames are equal and each aligned pair of given names has the same first letter, and is identical when both are full names; otherwise 0.0. None if either side has no given name.
3. **coauthorOverlap:** Jaccard index of the two sets of normalized coauthor names. None if both are empty.
4. **idAgreement:** 1.0 if at least one authoritative namespace agrees and none conflicts; 0.0 if any conflicts; None if no namespace is present on both sides.
5. **titleSimilarity:** Jaccard index of the normalized title token sets.
6. **yearDistance:** the absolute difference in years. In the score it becomes max(0, 1 − d/20).

THRESHOLDS:
- **Probabilistic bands:**
  - Accept: score at or above 0.85.
  - Unresolved (adjudicator band): from 0.55 up to, not including, 0.85.
  - Reject: below 0.55.
- **Insufficient evidence:** a pair is unresolved if the total weight of its computable features is under 0.5.
- **Mention weights:** name 0.40, initials 0.15, coauthors 0.25, title 0.05, year 0.15.
- **Work weights:** coauthors 0.25, title 0.60, year 0.15.
- **Decision order:**
  1. Any ID conflict gives a conflict output.
  2. Any ID agreement gives an exact-ID accept.
  3. Deterministic rejects: two different author positions on the same work, or incompatible initials.
  4. Deterministic accept for mentions: name similarity at least 1.0, coauthor overlap at least 0.5, and year gap at most 15.
  5. Deterministic accept for works: title similarity at least 1.0 and year gap at most 1.
  6. Otherwise the probabilistic score, then the adjudicator for the unresolved band.
- **Sweep grid:** accept 0.60 to 0.95; reject 0.30 to 0.70.

MODEL AND PROMPT VERSIONS: no model and no prompt; the adjudicator is `abstain-stub-v1`, per the work order. LLM adjudication and its cache are deferred.

CONFUSION MATRIX (synthetic fixture, accept 0.85 / reject 0.55; 9 traceable labels; 2 lines skipped as unlabeled, one of them because it had no labeler; 1 skipped as unsure; 0 malformed). U+ and U− are unresolved or conflict pairs whose label is match or non-match.

| Path | n | TP | FP | TN | FN | U+ | U− |
|---|---|---|---|---|---|---|---|
| exact-id | 2 | 1 | 0 | 0 | 0 | 0 | 1 |
| deterministic | 2 | 1 | 0 | 1 | 0 | 0 | 0 |
| probabilistic | 5 | 1 | 1 | 1 | 1 | 1 | 0 |
| llm-adjudicated | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| overall | 9 | 3 | 1 | 2 | 1 | 1 | 1 |

PRECISION/RECALL/F1 BY PATH (fixture only, Wilson 95% intervals in brackets). Recall counts unresolved true matches as misses.

| Path | Precision | Recall | F1 | Coverage |
|---|---|---|---|---|
| exact-id | 1.000 [0.207, 1.000] | 1.000 | 1.000 | 0.500 |
| deterministic | 1.000 | 1.000 | 1.000 | 1.000 |
| probabilistic | 0.500 [0.095, 0.905] | 0.333 [0.061, 0.792] | 0.400 | 0.800 |
| llm-adjudicated | n/a | n/a | n/a | n/a |
| overall | 0.750 [0.301, 0.954] | 0.600 [0.231, 0.882] | 0.667 | 0.778 |

Threshold sweep on the fixture:

| Accept (reject 0.55) | P | R | Unresolved |
|---|---|---|---|
| 0.60 to 0.70 | 0.800 | 0.800 | 0.111 |
| 0.75 to 0.85 | 0.750 | 0.600 | 0.222 |
| 0.90 | 1.000 | 0.600 | 0.333 |
| 0.95 | 1.000 | 0.400 | 0.444 |

Varying reject at accept 0.85: 0.30 or 0.40 gives FN 0, U+ 2, unresolved 0.333; 0.50 to 0.70 gives unresolved 0.222. The intervals are wide because n = 9.

UNRESOLVED RATE (fixture): 0.222 overall (2 of 9); 0.200 on the probabilistic path; 0.500 on exact-id (the 1 conflict).

REVIEW-QUEUE EXPORT FORMAT: JSON Lines file `<outDir>/review-queue.jsonl`, written next to `accepted.jsonl`, `rejected.jsonl`, `unresolved.jsonl` and `conflict.jsonl` (all four are always written, even when empty).
- One `ReviewItem` per line: `pairId, decisionId, scope, memberLow, memberHigh, status, path, score, policyVersion, features[{name,value}], reasonCodes, provenanceLow, provenanceHigh, label, labeler, labelNote`.
- Order: conflicts, then unresolved, then accepted, then rejected; within each class by decisionId hash, so the sample is deterministic but spread out. `reviewLimit` caps it (default 500).
- The human fills `label` (`match`, `non-match` or `unsure`) and `labeler`, and may add `labelNote`. The labeled file is fed straight to `EvaluatorMain`.

REPRESENTATIVE ERRORS: none on real data, because no labeled real pairs exist. The fixture's planted errors (an FP at 0.86, an FN at 0.40, an unresolved match at 0.70) were caught as designed. The full false-positive and false-negative analysis is deferred.

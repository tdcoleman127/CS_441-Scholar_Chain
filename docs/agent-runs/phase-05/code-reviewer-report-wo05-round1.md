> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `9a6a0602-430c-40ff-940e-d35420f368ee`, subagent transcript `agent-a967fefb72c612eb2`, report delivered 2026-11-02T06:02:24Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: COMPLETE
OWNER: code-reviewer
WORK ORDER: Fast-track code-reviewer round for Phase 05 (WO-05, entity resolution). Change set is the untracked files under modules/entity-resolution/src/** against 2b5768f (HEAD). Time-boxed: at most 5 findings, CRITICAL and MAJOR only.
FILES CREATED: none
FILES MODIFIED: none
COMMANDS RUN:
- `git status --short modules`: only 4 untracked directories, all under modules/entity-resolution/src/.
- `git ls-files --others --exclude-standard modules`: 14 files (8 main .scala, 1 .conf, 4 test suites, 1 .jsonl fixture).
- `git diff --stat HEAD`: empty, so no tracked file is modified.
- `sbt -batch check` (background run, exit code 0).
TEST RESULTS (copied from the sbt check output):
- `[info] Passed: Total 13, Failed 0, Errors 0, Passed 13` (entity-resolution)
- `[info] Passed: Total 145, Failed 0, Errors 0, Passed 145` (core)
- `[info] Passed: Total 35, Failed 0, Errors 0, Passed 35` (contractTests)
- `[info] Passed: Total 66, Failed 0, Errors 0, Passed 66` (hadoop)
- `[success] Total time: 31 s, completed Nov 2, 2026, 12:00:08 AM`
These match the owner's claims (13 / 145 / 35 / 66).
VALIDATION RESULTS:
- Module boundary holds. Main sources import only core, uPickle, Typesafe Config (through core), and the JDK. There are no hadoop imports. build.sbt:168-173 has `entityResolution.dependsOn(core)` with no new libraryDependencies. Tests use munit only.
- Nothing outside modules/entity-resolution changed.
- The wire mirror in HadoopCandidates matches Blocking.scala:47, :53-64, :168-182 and :232 field for field.
ASSUMPTIONS: The untracked docs/agent-runs/** files are human-owned and out of scope, as the work order says.
RISKS:
- Concern 3 is refuted. Core ScholarChainConfig.scala:20-25 and ConfigLoader.scala:195 define `reviewThreshold` as the lower bound of the review band, with reviewThreshold <= autoMatchThreshold. Policy.scala:47-54 maps review -> reject, and Resolver.band (Resolver.scala:159-162) treats scores in [reject, accept) as unresolved. So the band is preserved, not inverted. withCoreSettings also has no production caller yet.
- Concern 4 holds. Provenance is present on all four outputs and on the review queue:
  - ResolutionRecord carries its own run provenance (pipeline, pairId, runId; the runId format is enforced at Resolver.scala:173) plus provenanceLow and provenanceHigh.
  - ReviewItem carries provenanceLow and provenanceHigh plus decisionId, but not the ER run ID. This is minor and not reported as a finding.
  - decisionId = hash(pairId, policyVersion), and pairId = scope|low|high, so IDs are unique per distinct pair and stable across reruns (idempotent).
- ResolveMain (Evaluator.scala:196-213) reads one local candidates file fully into memory in a single JVM. That is fine for samples but is not a distributed path for EMR-scale Job 5 output. Not reported (design scope).
- The policy is self-declared UNCALIBRATED (er-policy-v1.conf:7-8). Merges from it should not be treated as trustworthy until a gold-set evaluation exists.
MANUAL ACTION REQUIRED: none
BLOCKED-ON OWNER: none
BLOCKED-ON EVIDENCE: none
NEXT GATE: entity-resolution-engineer fixes F1 and F2, each with a feature test that fails without the fix, then sbt check, then a code-reviewer re-review.

VERDICT: REQUEST_CHANGES

FINDINGS (ranked):

F1. MAJOR: mention-pair ID agreement on a work-level namespace takes the exact-ID accept before the same-work reject. Two different coauthors are merged. (This confirms orchestrator concern 1.)
- Location:
  - Resolver.scala:221-222: the `hasAgreement` accept runs before the `rejectSameWork` branch at :223.
  - Resolver.scala:86-89: `PairInput.fromViews` compares every namespace for any scope.
  - Identifiers.scala:24-30 and :65-71: Authoritative includes DOI, arXiv, OpenAlex and s2 with no scope filter, and per-namespace set intersection counts as agreement.
- Failing input: `PairInput.fromViews("mention", "m|wang|w", a, b)`, where both views have `workId = "work:dblp:x"`, name "Wei Wang", and `ids = Map(IdNamespace.Doi -> List("10.1/x"))`. These are two same-named coauthors on one paper, and they block together. `Resolver.decide` returns status Accepted, path exact-id, outcome Merge, confidence 1.0, reason `id-agree:doi`. The same-work rule should have rejected the pair.
- Second variant (OpenAlex): mention ids `{W1, A1}` and `{W1, A2}` intersect on W1. That gives agreement, and the A1 vs A2 author conflict is never seen.
- Why it is reachable: core AuthorMention (Records.scala:69-79) has only `orcid`, so any DOI, arXiv, OpenAlex or s2 value on a mention view comes from the work. The Spark module depends on entityResolution (build.sbt:177-178), so the next phase's caller will reach this path. HadoopCandidates (lines 57-62) correctly limits mentions to ORCID, which shows the intended rule, but fromViews and Identifiers do not enforce it.
- Expected impact: silent over-merging of distinct researchers at confidence 1.0, in exactly the case WO-05's same-work rule exists to block.
- Owner: entity-resolution-engineer.

F2. MAJOR: on Hadoop proxy features, the deterministic "name-exact + coauthor-overlap" accept is checked against token-set Jaccard, and the incompatible-initials reject can never fire. (This confirms orchestrator concern 2.)
- Location:
  - HadoopCandidates.scala:70-71: `nameSimilarity <- labelTokenJaccard`, `initialsCompatibility = None`.
  - Resolver.scala:231: the initials reject needs `contains(0.0)`, so it is skipped when the value is None.
  - Resolver.scala:239-249: `nameSimilarity >= mentionNameMin (1.0)`, with reason code `name-exact+coauthor-overlap`.
  - Blocking.scala:171 defines labelTokenJaccard as token-set Jaccard. Blocking.scala:170 already provides `labelExact`, which is not used.
- Failing input: a Job 5 mention line in block `m|berg|a` (labels "anna maria lisa berg" and "anna lisa maria berg") with features `labelTokenJaccard=1`, `contextJaccard=0.5`, `yearGap=3`, `sameWork=0`, `orcidEqual=null`. ResolveMain's path returns Accepted, path deterministic, confidence 1.0, reason "name-exact+coauthor-overlap", although the names are not equal. The same pair through `fromViews` gets initialsCompatibility 0.0 (maria vs lisa) and is Rejected with "initials-incompatible". The token-set match also covers "li li" vs "li", which share block `m|li|`.
- Expected impact: the production ResolveMain path over-merges and records a false reason code at full confidence. The deterministic rule's documented precondition (exact name) is not what is actually checked.
- Fix options: use `labelExact` for the deterministic rule, or route proxy pairs without initials to the probabilistic path.
- Owner: entity-resolution-engineer.

No other candidate held up on re-verification. Concerns 3, 4 and 5 are refuted or confirmed clean (see RISKS and VALIDATION RESULTS).

Relevant files:
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\entity-resolution\src\main\scala\edu\uic\cs441\scholarchain\er\Resolver.scala
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\entity-resolution\src\main\scala\edu\uic\cs441\scholarchain\er\Identifiers.scala
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\entity-resolution\src\main\scala\edu\uic\cs441\scholarchain\er\HadoopCandidates.scala
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\entity-resolution\src\main\scala\edu\uic\cs441\scholarchain\er\Policy.scala
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\hadoop\src\main\scala\edu\uic\cs441\scholarchain\hadoop\Blocking.scala
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\core\src\main\scala\edu\uic\cs441\scholarchain\core\config\ConfigLoader.scala

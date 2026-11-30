> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `9a6a0602-430c-40ff-940e-d35420f368ee`, subagent transcript `agent-ae607ef14575d4cb7`, report delivered 2026-11-02T06:29:02Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: COMPLETE
OWNER: entity-resolution-engineer

WORK ORDER: Phase 05 repair-01 (fast track). Repairs the two MAJOR code-reviewer findings: F1 (scope of mention-pair ID agreement) and F2 (deterministic accept on Hadoop proxy features). Nothing else is in scope, and the WO-05 Deferred list stays deferred.

Both findings checked out against the code before I changed anything:
- F1: `Identifiers.compare` and `PairInput.fromViews` ignored scope, and the `hasAgreement` accept ran before `rejectSameWork`.
- F2: `HadoopCandidates` mapped nameSimilarity from labelTokenJaccard with initials set to None, so the initials reject could never fire, while the deterministic rule only needed nameSimilarity >= 1.0.

RULE CHOSEN, F1:
- **Scope filter.** A new `Identifiers.forScope(scope, ids)` runs inside `Identifiers.compare`, which now requires a `scope` argument, so no caller can compare without one.
  - Mention scope: only ORCID and OpenAlex author IDs (prefix `A`) can agree or conflict.
  - Mention scope drops DOI, arXiv, OpenAlex work and other IDs (`W`, `I`, and so on) and all Semantic Scholar values. Core has one `s2` namespace and S2 author and paper IDs cannot be told apart, so S2 is excluded rather than guessed.
  - Work scope: only DOI, arXiv, S2 and OpenAlex `W` IDs; ORCID and non-`W` OpenAlex IDs are dropped.
  - An unknown scope throws.
- **Effect on the two reviewer inputs.**
  - DOI variant: the IDs are dropped, so the pair falls to the same-work reject (Rejected, deterministic, `same-work`).
  - OpenAlex variant: W1 is dropped and A1 vs A2 becomes a conflict output (`id-conflict:openalex`).
- **New same-work rule.** A mention pair on the same work whose researcher-level IDs agree becomes a Conflict output (path exact-id, reason codes `same-work+id-agree`, then `id-agree:<ns>`). It is neither an exact-ID accept nor a silent reject.
  - Why: two author positions on one work are different people unless the source is wrong, so the agreeing ID and the author list contradict each other and a human should decide.
  - This rule is unconditional; the `reject-same-work` config flag does not turn it off. It also applies on the Hadoop path (orcidEqual=1 with sameWork=1).

RULE CHOSEN, F2: the reviewer's second option. The deterministic mention accept now also needs `initialsCompatibility == 1.0` (present and compatible).
- Hadoop proxy pairs always have initials = None, so they can no longer take the deterministic accept and go to the probabilistic path. The same applies to mononym pairs such as "Li" vs "Li".
- The Berg example now scores (0.40·1 + 0.25·0.5 + 0.15·0.85)/0.80 = 0.8156, which is below the 0.85 accept threshold. It lands in the unresolved band, the stub adjudicator abstains, and it stays Unresolved.
- `labelExact` is still not used.

FILES CREATED: none

FILES MODIFIED (all under `c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\modules\entity-resolution\`):
- `src\main\scala\edu\uic\cs441\scholarchain\er\Identifiers.scala`: adds `forScope`, makes `compare(scope, left, right)` filter by scope, documents the scope rule.
- `src\main\scala\edu\uic\cs441\scholarchain\er\Resolver.scala`: `fromViews` passes the scope; `decide` adds the same-work + ID-agree conflict branch before the exact-ID accept, and adds the initials == 1.0 condition to the deterministic mention accept.
- `src\main\scala\edu\uic\cs441\scholarchain\er\Features.scala`: `SpecVersion` er-features-v1 -> er-features-v2; idAgreement doc now says scope-eligible namespaces.
- `src\main\scala\edu\uic\cs441\scholarchain\er\HadoopCandidates.scala`: doc comment only (proxy pairs never take the deterministic accept; mapping and tag unchanged).
- `src\main\resources\scholarchain\er-policy-v1.conf`: policy-version er-policy-v1 -> er-policy-v2, plus a changelog comment and an updated comment on the deterministic rule. No numeric value changed.
- `src\test\scala\edu\uic\cs441\scholarchain\er\ResolverSuite.scala`: 5 new tests and a `hadoopLine` helper; the version assertion now expects er-policy-v2.
- `src\test\scala\edu\uic\cs441\scholarchain\er\NormalizeIdentifiersSuite.scala`: the existing comparison test now uses the scoped `compare` (DOI and arXiv agreement ignored for mentions, ORCID conflict still found); 1 new scope test.

NEW TESTS:
- ResolverSuite: "F1 DOI variant: same-named coauthors on one paper sharing the work DOI are rejected"
- ResolverSuite: "F1 OpenAlex variant: shared work ID W1 is ignored; author IDs A1 vs A2 conflict". Also covers the same-paper case and the W1-only case (no `id-*` reason codes).
- ResolverSuite: "F1 rule: same-work mention pair with an agreeing researcher ID is a conflict output". Covers the ORCID same-work case, a different-work control that still gets the exact-ID accept, and the Hadoop path with orcidEqual=1 and sameWork=1.
- ResolverSuite: "F2 Berg example: token-set label match on the Hadoop path is not a deterministic accept". Uses the full Job 5 feature list from Blocking.scala:168-182 and asserts Unresolved, probabilistic, score 0.6525/0.80.
- ResolverSuite: "F2 rule: deterministic mention accept needs initialsCompatibility == 1 (boundaries)". Mononyms go probabilistic; coauthorOverlap exactly 0.5 still gets the deterministic accept; 1/3 does not.
- NormalizeIdentifiersSuite: "ID scope (F1): mentions use ORCID and OpenAlex A IDs; works use DOI, arXiv, s2, W IDs"

EVIDENCE THE TESTS FAIL WITHOUT THE FIX: I added the 5 ResolverSuite tests before changing any main code and ran `sbt -batch "entityResolution/testOnly edu.uic.cs441.scholarchain.er.ResolverSuite"`. Output: "5 failed, 0 ignored, 11 total" / "[error] Failed: Total 11, Failed 5, Errors 0, Passed 6". The observed failures:
- DOI variant: `in.ids` was `IdComparison(agreements = List(Doi), ...)`.
- OpenAlex variant: got Accepted/ExactId where Conflict was expected.
- Same-work rule: got Accepted/ExactId where Conflict was expected.
- Berg: "Deterministic is equal to Deterministic".
- Boundary test: the mononym pair was Deterministic.

The new NormalizeIdentifiersSuite scope test calls `forScope` and the scoped `compare`, which did not exist before the fix, so it could not compile against the old code. I did not run it separately before the fix.

COMMANDS RUN:
1. `sbt -batch "entityResolution/testOnly ...ResolverSuite"` before the fix: Failed 5, Passed 6, as intended.
2. `sbt -batch entityResolution/test` after the fix: "Passed: Total 19, Failed 0, Errors 0, Passed 19".
3. `sbt -batch check`: FAILED (exit 1) on scalafmtCheck. 3 entity-resolution files needed formatting.
4. `sbt -batch fmt`: reformatted those 3 files. `git status` showed changes only under the existing untracked entity-resolution paths.
5. `sbt -batch check`: exit 0, final line "[success] Total time: 31 s".

A `sbt check | grep` attempt was blocked by guard-dangerous because my grep pattern contained the literal word "markTestRun". sbt did not run that time. I reran without that word.

TEST RESULTS (final `sbt -batch check`, exact lines):
- entity-resolution: "[info] Passed: Total 19, Failed 0, Errors 0, Passed 19" (was 13: +5 ResolverSuite, +1 NormalizeIdentifiersSuite)
- core: "[info] Passed: Total 145, Failed 0, Errors 0, Passed 145"
- contractTests: "[info] Passed: Total 35, Failed 0, Errors 0, Passed 35"
- hadoop: "[info] Passed: Total 66, Failed 0, Errors 0, Passed 66"

VALIDATION RESULTS: The fixture evaluator ran inside `sbt check`. Its numbers did not change; only the header changed, now "ER evaluation, policy er-policy-v2, features er-features-v2". The fixture holds pre-decided records, so these rule changes cannot affect it. A grep found no references to `er.Identifiers` or `scholarchain.er` outside the entity-resolution module, and `git diff --stat -- modules/core modules/hadoop` was empty.

ASSUMPTIONS:
- OpenAlex entity type is read from the normalized ID's first letter (A = author, W = work). This follows the core OpenAlex format `^[A-Z]\d+$` and OpenAlex's documented ID convention.
- The Hadoop mention path already uses only ORCID (`orcidEqual`), so its ID mapping needed no change. Only the Resolver order change affects it.

RISKS:
- Residual, not fixed (out of scope): on the probabilistic path, the token-set proxy still gives nameSimilarity = 1 for token-permuted or repeated-token labels. A Hadoop pair like "li li" vs "li" with coauthor overlap 1.0 and year gap 0 scores 1.0 and is accepted. Coauthor overlap is then the only real discriminator. Recommend a follow-up: pass `labelExact` through, or down-weight the proxy name feature.
- Behavior change beyond the two reviewer inputs: mononym mention pairs no longer get the deterministic accept; they are scored probabilistically.
- Behavior change beyond the two reviewer inputs: S2 values never decide a mention pair, and ORCID never decides a work pair.
- Accepted-merge movement on real data is not measured; no gold set exists yet. Every change can only remove deterministic or exact-ID accepts (they become conflict, reject or probabilistic), never add one. Since the policy is still uncalibrated, this needs no approval under the threshold-change rule, but the human should know.

MANUAL ACTION REQUIRED: none. The human commits after review as usual.
BLOCKED-ON OWNER: none
BLOCKED-ON EVIDENCE: none
NEXT GATE: code-reviewer re-review of F1/F2, then the human gate. The gold-set evaluation is still blocked on human-labeled gold data.

POLICY VERSION: er-policy-v2 (from er-policy-v1; rule changes only, no numeric values changed). The file name stays `er-policy-v1.conf` because the work order said not to rename.
FEATURES: er-features-v2 (idAgreement is now scope-filtered). The six feature definitions are otherwise unchanged. The Hadoop proxy tag stays `features:hadoop-raw-proxy-v1` because the proxy mapping is unchanged; only the Resolver's treatment of initials = None changed.
THRESHOLDS: unchanged. accept 0.85, reject 0.55, min-evidence-weight 0.5, deterministic mention-name-min 1.0, mention-coauthor-min 0.5, mention-max-year-gap 15, work-title-min 1.0, work-max-year-gap 1.
MODEL AND PROMPT VERSIONS: adjudicator `abstain-stub-v1`. No model or prompt exists yet (deferred).

CONFUSION MATRIX (synthetic fixture only; these are arithmetic checks, not results): overall n=9, TP=3, FP=1, TN=2, FN=1, U+=1, U-=1. Unchanged.

PRECISION/RECALL/F1 BY PATH (synthetic fixture, Wilson 95% intervals, unchanged):

| Path | n | Precision | Recall | F1 | Coverage |
|---|---|---|---|---|---|
| exact-id | 2 | 1.000 [0.207, 1.000] | 1.000 | 1.000 | 0.500 |
| deterministic | 2 | 1.000 | 1.000 | 1.000 | 1.000 |
| probabilistic | 5 | 0.500 [0.095, 0.905] | 0.333 [0.061, 0.792] | 0.400 | 0.800 |
| llm-adjudicated | 0 | n/a | n/a | n/a | n/a |
| overall | 9 | 0.750 [0.301, 0.954] | 0.600 [0.231, 0.882] | 0.667 | 0.778 |

The threshold sweep is unchanged (EvaluatorSuite sweep assertions pass). No real-data metrics exist.
UNRESOLVED RATE: 0.222 overall on the synthetic fixture (unchanged).

REPRESENTATIVE ERRORS (the fixed defects):
1. F1 DOI: two "Wei Wang" mentions on work:dblp:x sharing DOI 10.1/x were Accepted exact-id at confidence 1.0. Now Rejected, deterministic, `same-work`.
2. F1 OpenAlex: mention IDs {W1, A1} vs {W1, A2} were Accepted on the shared W1. Now Conflict, `id-conflict:openalex`.
3. F2 Berg: block m|berg|a, labelTokenJaccard=1, contextJaccard=0.5, yearGap=3 was Accepted deterministic "name-exact+coauthor-overlap". Now Unresolved, probabilistic, score 0.8156.

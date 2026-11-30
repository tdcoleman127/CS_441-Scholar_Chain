# Phase 05: agent report

This file collects the final report of every implementing agent in phase 05, verbatim, so that every phase folder has one `agent-report.md`. Reports are ordered by the time each was delivered (from its recovery header) or, where that is not recorded, by the commit that added the file; reports added in the same commit are listed by file name. Assembled on 2026-11-30 by the orchestrator from the report files already in this folder; no report text was changed. The individual files stay in this folder. Code-reviewer verdicts are in the `code-reviewer-report-*` files, and the human decision is in `human-gate.md`.

## Contents

1. [build-engineer-report-wo00.md](build-engineer-report-wo00.md), 2026-11-02T05:30:38Z (delivered)
2. [entity-resolution-engineer-report-wo05.md](entity-resolution-engineer-report-wo05.md), 2026-11-02T05:58:15Z (delivered)
3. [entity-resolution-engineer-repair1-report-wo05.md](entity-resolution-engineer-repair1-report-wo05.md), 2026-11-02T06:29:02Z (delivered)

Reviews in this folder: [code-reviewer-report-wo00.md](code-reviewer-report-wo00.md), [code-reviewer-report-wo05-round1.md](code-reviewer-report-wo05-round1.md), [code-reviewer-report-wo05-round2.md](code-reviewer-report-wo05-round2.md)

Other files in this folder: `commit.txt`, `human-gate.md`, `prompt.md`


---

## 1. build-engineer-report-wo00.md

> Recovered on 2026-11-30 by the orchestrator from the local Claude Code transcript (session `9a6a0602-430c-40ff-940e-d35420f368ee`, subagent transcript `agent-ae9b6119fa7d5ee4d`, report delivered 2026-11-02T05:30:38Z). The text below is the agent's final report, verbatim. It was returned to the orchestrator during the fast track but not saved to this folder at the time.

STATUS: COMPLETE
OWNER: build-engineer
WORK ORDER: WO-00, dependency setup (fast track, 30-minute time box), from docs/agent-runs/fast-track-phases-05-09.md section 4. As a build change: add AWS SDK v2 S3, DynamoDB, and S3 Vectors clients to `storage`, and the Bedrock Runtime model client to `rag` only. Add no Neptune client and no Spark graph library. Pin all of them through one ledger entry. Leave Hadoop and Spark Provided, entity-resolution on core only, and dependsOn unchanged.

FILES CREATED: none
FILES MODIFIED:
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\project\Versions.scala: one new entry, `awsSdk`, with its justification comment.
- c:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\build.sbt: an `awsSdkModule` helper that excludes the inherited HTTP clients, `awsHttpClient`, `awsStorageClients`, and `awsModelClient`, plus `libraryDependencies` in `storage` and `rag`. Diff: 2 files, 45 insertions, 5 deletions. Nothing under modules/**, tests/**, CLAUDE.md, or docs/agents.md was touched.

LEDGER ENTRY ADDED:
- `awsSdk = "2.57.8"`: one value shared by every software.amazon.awssdk artifact. sbt 1.x cannot import Maven BOMs, so this entry stands in for the SDK BOM. Evidence: maven-metadata.xml on Maven Central (fetched 2026-11-01) lists 2.57.8 as `<release>` for bom, s3, dynamodb, s3vectors, bedrockruntime, url-connection-client, apache-client, and neptunedata. sbt resolution confirmed it (below).

LIBRARYDEPENDENCIES ADDED (all Compile scope, the default):
- storage: `software.amazon.awssdk:s3:2.57.8`
- storage: `software.amazon.awssdk:dynamodb:2.57.8`
- storage: `software.amazon.awssdk:s3vectors:2.57.8`
- storage: `software.amazon.awssdk:url-connection-client:2.57.8`
- rag: `software.amazon.awssdk:bedrockruntime:2.57.8`
- Every artifact above carries the exclusions `apache5-client`, `apache-client`, and `netty-nio-client` (all group software.amazon.awssdk).
- Why Compile and not Provided: EMR does not supply these to the services image, and no EMR job module depends on storage or rag.

HTTP CLIENT CHOICE: `url-connection-client` only. It is synchronous, uses the JDK's HttpURLConnection, and pulls in no other dependencies. In 2.57.8 the SDK's `services` parent POM gives every service module two HTTP clients at runtime scope: `apache5-client` (httpclient5 5.6.4, httpcore5 5.4.3, httpcore5-h2) and `netty-nio-client`. My first resolution showed apache5-client and httpclient5 on the classpath, because I had only excluded the older `apache-client`. I added the `apache5-client` exclusion and kept `apache-client` as a guard for older SDK lines.
- Re-resolution of storage, rag, and services Runtime/fullClasspath, services Compile/dependencyClasspath, and contractTests Test/fullClasspath: no apache5-client, apache-client, netty-nio-client, or httpclient5 jar. url-connection-client-2.57.8 is present.
- The services assembly registers exactly one `SdkHttpService`: `software.amazon.awssdk.http.urlconnection.UrlConnectionSdkHttpService`. It contains S3Client, DynamoDbClient, S3VectorsClient, BedrockRuntimeClient, and UrlConnectionHttpClient.

NEPTUNE DECISION: no client added. The fast-track bulk-load path writes CSV files and manifests to S3, which the S3 client covers, and openCypher templates are plain strings. `software.amazon.awssdk:neptunedata:2.57.8` exists on Maven Central and can be added if storage-engineer asks for live query execution.

SPARK GRAPH LIBRARY DECISION: not added, by choice. One does exist: `io.graphframes:graphframes-spark3_2.13:0.12.3` is on Maven Central with no custom resolver needed, and its POM targets spark-sql_2.13 3.5.8 (Provided). I did not add it because:
- WO-06b specifies plain DataFrame designs: depth-limited iterative BFS, fixed-iteration label propagation, and iterative k-core peeling.
- spark-engineer has not requested it.
- EMR does not supply it, so it would have to go into the job assembly as one more Scala 2.13 jar. It also brings datasketches-java and requires spark-mllib (Provided), which widens the existing Scala 2.12-on-EMR problem.
- The GraphX RDD API (spark-graphx_2.13) carries heavy Scala binary assumptions (iron law 1).
If spark-engineer requests GraphFrames, the entry would be `graphframes = "0.12.3"` with spark-mllib Provided.

DEPENDENCIES NOT ADDED: none that were asked for failed. All five requested artifacts resolved. Not added by design: a Neptune client, a graph library, an async SDK HTTP client (netty-nio-client), and any local AWS emulator.

COMMANDS RUN (from the repository root):
1. curl of maven-metadata.xml and POMs on repo1.maven.org (read-only) for the SDK artifacts, the `services` parent POM, GraphFrames, and spark-graphx.
2. `sbt -batch "storage/update" "rag/update" "services/update" "export ... fullClasspath"`: exit 0, three `[success]` lines. This run exposed the apache5-client leak.
3. After the fix, `sbt -batch "export core/Runtime/fullClasspath" "export storage/Runtime/fullClasspath" "export rag/Runtime/fullClasspath" "export services/Runtime/fullClasspath" "export services/Compile/dependencyClasspath" "export contractTests/Test/fullClasspath"`: exit 0, no warnings or errors.
4. `sbt -batch Test/compile`: exit 0, `[success] Total time: 5 s, completed Nov 1, 2026, 11:26:31 PM`.
5. `sbt -batch check`: exit 0. My first attempt was blocked by guard-dangerous before sbt started, because my grep pattern contained the literal task name. I reran it without that.
6. `sbt -batch services/assembly`: exit 0, `Built: ...\modules\services\target\scala-3.3.8\scholarchain-services-0.1.0-SNAPSHOT.jar`. Then `jar tf` and an unzip of one file into the scratchpad. An unzip without a literal target was blocked by the guard and rerun with a literal scratchpad path.

TEST RESULTS (sbt check, exact lines):
```
[info] scalafmt: Checking 1 Scala sources (...)
[info] scalafmt: Checking 3 Scala sources (...)
[info] Passed: Total 145, Failed 0, Errors 0, Passed 145      (core)
[info] Passed: Total 66, Failed 0, Errors 0, Passed 66        (hadoop, forked)
[info] Passed: Total 35, Failed 0, Errors 0, Passed 35        (contractTests, forked)
[info] markTestRun: updated C:\Users\figge\OneDrive\Desktop\UIC Folder\CS 441\CS_441-Scholar_Chain\.claude\.last-test-run
[success] Total time: 37 s, completed Nov 1, 2026, 11:27:53 PM
```
246 tests passed, 0 failed. storage, rag, services, entity-resolution, and spark have no tests yet. The one non-fatal stderr line was the existing `SLF4J: Failed to load class "org.slf4j.impl.StaticLoggerBinder"`, which comes from a test JVM with no logging binding.

VALIDATION RESULTS: the format checks for sbt files and Scala sources passed inside `sbt check`. The ledger consistency check passed at load (no drift error). No `[warn]` or `[error]` lines appeared in the update, Test/compile, check, or assembly logs.

ASSUMPTIONS:
- Synchronous SDK clients are enough for the fast track: S3 put/get, DynamoDB conditional PutItem, S3 Vectors PutVectors/QueryVectors, and Bedrock InvokeModel/Converse.
- The SDK's internal shaded `third-party-jackson-core` and `json-utils` are SDK internals, not a second project JSON library. uPickle stays the only JSON library and MUnit the only test framework.

RISKS:
- services reaches bedrockruntime and the storage clients through dependsOn(rag, storage). "Only rag declares it" is enforced in build.sbt, but the build does not stop services code from importing Bedrock classes directly. code-reviewer should grep `modules/services` for `software.amazon.awssdk.services.bedrockruntime`.
- url-connection-client does not support async clients. Bedrock streaming (ConverseStream, InvokeModelWithResponseStream) or the S3 async/transfer manager would need netty-nio-client or the CRT client, as a new build-engineer request.
- The SDK brings slf4j-api 1.7.36 to storage and rag. It is evicted to 2.0.17 in services, the only module with a logging implementation.
- 2.57.8 was published 2026-10-30. The SDK releases daily, so dependency-updater should expect frequent bump proposals.

MANUAL ACTION REQUIRED: none.
BLOCKED-ON OWNER: none
BLOCKED-ON EVIDENCE: none
NEXT GATE: code-reviewer review of the diff to build.sbt and project/Versions.scala, then the human gate and commit. After that, storage-engineer (WO-07) and rag-engineer (WO-08/09) can import the clients.

VERSION LEDGER (project/Versions.scala, every pinned value):
- sbt 1.12.15, scala3 3.3.8, javaRelease 17, scalafmt 3.11.5
- sbtScalafmt 2.6.2, sbtAssembly 2.5.0
- hadoop 3.4.2, spark 3.5.8
- upickle 4.4.3, typesafeConfig 1.4.9, slf4j 2.0.17, logback 1.5.38, munit 1.3.6
- awsSdk 2.57.8 (NEW)
- javaRuntimeImage amazoncorretto:17.0.20-al2023-headless@sha256:f0360fa5e8b6bd5cf85443c1425705de9b55928068a8045f5093ed0b6f9661d9

MODULE GRAPH (unchanged, acyclic):
- core: none
- hadoop: core (Hadoop Provided)
- entityResolution: core only
- sparkAnalytics: core, entityResolution (Spark and Hadoop Provided)
- storage: core (+ s3, dynamodb, s3vectors, url-connection-client)
- rag: core, storage (+ bedrockruntime)
- services: core, storage, rag (+ slf4j-api, logback Runtime)
- contractTests: all modules (Spark and Hadoop at Test scope)
- root aggregates all of the above.

ENVIRONMENT INPUTS: none. The build reads no environment variables. AWS credentials and region are resolved at runtime by the SDK default chains inside application code, never by the build.

COMPATIBILITY RISKS:
- Unchanged and still escalated from phase 02: EMR 7.x Spark is built for Scala 2.12, while sparkAnalytics compiles against the _2.13 artifacts. This change does not touch it.
- The AWS SDK v2 artifacts are pure Java and bring no Scala binary dependency.
- Already present before this change: scala-library 2.13.18 is on core's classpath. This change did not introduce it.
- I could not cross-check EMR component versions with aws-docs this session because the server failed to connect. EMR values were not changed.


---

## 2. entity-resolution-engineer-report-wo05.md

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


---

## 3. entity-resolution-engineer-repair1-report-wo05.md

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

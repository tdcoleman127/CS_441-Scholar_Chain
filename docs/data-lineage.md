# ScholarChain data lineage

Traced through the code at commit `0c82710` (source dataset, Hadoop output, entity resolution, Spark
output, stores, evidence, and answer), and updated on 2026-11-29 at HEAD `135c703` with the real-data
run IDs and counts from Phase 15 and 16 (section "Real-data trace" below). Quality of each step:
[evaluation.md](evaluation.md) (entity resolution section 1, graph correctness section 2, retrieval
section 3, answers section 4).

The chain is real from DBLP through the Spark export in S3. It stops there: no store was loaded from
the export, and the deployed runtime answers from a synthetic fixture, not from this data (section
"Gaps").

## Provenance rule

Every transformed record keeps the source dataset, the source record ID, and the pipeline run ID
(`CLAUDE.md` law 3). Core validation rejects a record whose wire form lacks a `provenance` object
(`modules/core/src/main/scala/edu/uic/cs441/scholarchain/core/validation/Validators.scala`,
`MissingProvenance`). Stable IDs and content hashes come from `core/ids/StableIds.scala` and
`core/ids/CanonicalHash.scala`; record shapes from `core/model/Records.scala`; run manifests from
`core/model/RunManifest.scala`.

## End-to-end view

```mermaid
flowchart TB
  subgraph S0["0. Sources (datasets/)"]
    dblp["DBLP XML<br/>datasets/samples/dblp"]
    oa["OpenAlex<br/>datasets/samples/openalex"]
    cr["Crossref<br/>datasets/samples/crossref"]
    ax["arXiv OAI-PMH<br/>datasets/samples/arxiv"]
    oc["OpenCitations<br/>datasets/samples/opencitations"]
  end
  subgraph S1["1. Hadoop (modules/hadoop)"]
    j1["Job 1 DBLP extraction<br/>WorkEnvelope JSON, rejects, DUPLICATE counter"]
    j2["Job 2 source normalization<br/>SourceEnvelope JSON"]
    j3["Job 3 exact identifiers<br/>doi:, orcid:, ... keys"]
    j45["Jobs 4+5 blocking, candidate pairs<br/>bounded block chunks, raw features"]
    j6["Job 6 publication teams<br/>author-paper rows, coauthor pairs"]
    j7["Job 7 graph export preparation"]
  end
  subgraph S2["2. Entity resolution (modules/entity-resolution)"]
    er["Policy + Resolver<br/>match decisions: accept, reject, unresolved, conflict"]
  end
  subgraph S3["3. Spark (modules/spark)"]
    pa["Part A: canonical researchers,<br/>COAUTHORED_WITH edges, metrics, components"]
    pb["Part B: paths with evidence, communities,<br/>bridge, k-core, summary inputs,<br/>Parquet export + load manifests"]
  end
  subgraph S4["4. Stores (modules/storage)"]
    s3c[("S3 curated")]
    nep[("Neptune bulk-load files<br/>graph/neptune-bulk-load/v1/run=")]
    ddb[("DynamoDB: RunLedger, EntityLinkCache,<br/>QuerySession, EvidenceBundle, ArtifactRegistry")]
    vec[("S3 Vectors index<br/>chunk:v1 keys")]
  end
  subgraph S5["5. Runtime evidence and answer (modules/rag, modules/services)"]
    gx["GraphExportReader<br/>graph/artifact/v1/run=runId/part-00000.jsonl"]
    bundle["Evidence bundle<br/>graph facts + context, content hashes"]
    claims["Typed claims (ClaimText)"]
    ver["ClaimVerifier V1-V6"]
    ans["QueryResponse: answer or abstention,<br/>claims with evidenceIds"]
  end
  dblp --> j1
  oa --> j2
  cr --> j2
  ax --> j2
  oc --> j2
  j1 --> j3
  j2 --> j3
  j1 --> j45
  j2 --> j45
  j1 --> j6
  j45 --> j7
  j45 --> er
  j6 --> pa
  er --> pa
  pa --> pb
  pb --> s3c
  s3c --> nep
  s3c --> ddb
  s3c --> vec
  s3c --> gx
  gx --> bundle
  ddb --> bundle
  bundle --> claims --> ver --> ans
```

## Step by step

| Step | Input | Code | Output and provenance carried |
|---|---|---|---|
| 0 Sources | committed bounded samples and snapshot metadata | `datasets/dataset-manifest.yaml`, `datasets/schemas/*.md`, `datasets/samples/SHA256SUMS`, `datasets/scripts/` | raw files with checksums; license and snapshot recorded in the manifest |
| 1a Job 1 | DBLP XML; records never split across mappers | `hadoop/DblpXmlInputFormat.scala`, `DblpRecordParser.scala`, `Jobs.scala` (`DblpExtractMapper`) | `WorkEnvelope` JSON per work, deduplicated by work key (duplicates counted), rejected records in a versioned reject output |
| 1b Job 2 | OpenAlex, Crossref, arXiv, OpenCitations files (source taken from file name or folder) | `hadoop/SourceJobs.scala` (`SourceNormalizeMapper`), `SourceNormalizers.scala` | `SourceEnvelope` JSON |
| 1c Job 3 | Job 1 and Job 2 main outputs | `SourceJobs.scala` (`ExactIds`), `Blocking.scala` | every distinct record per exact identifier key (`doi:10.x/y`, ...) |
| 1d Jobs 4+5 | Job 1 and Job 2 main outputs | `SourceJobs.scala` (`BlockKeys`), `Blocking.scala` | blocks keyed by normalized name or title, split into bounded chunks above `maxBlockSize`; candidate pairs with raw features and both records |
| 1e Job 6 | Job 1 main output | `Jobs.scala` (`TeamReducer`), `Teams.scala` | author-paper rows and coauthor pairs per work, with an oversize-team threshold |
| 1f Job 7 | Hadoop outputs | `SourceJobs.scala` (`ExportKeys`, `Export`) | partitioned graph export inputs for Spark |
| 2 Entity resolution | candidate pairs (`HadoopCandidates.scala`) | `er/Features.scala`, `Policy.scala`, `Resolver.scala`, `Outputs.scala`, `Evaluator.scala` | match decisions with policy version; identifier conflicts become conflict outputs, never silent merges |
| 3a Spark Part A | Job 1 and Job 6 named outputs and the ER output directory (`PartAInputs`) | `spark/PartA.scala`, `ConnectedComponents.scala`, `GraphAlgorithms.scala` | canonical researchers, consolidated undirected `COAUTHORED_WITH` edges, metrics, components; `params.json`, counts, invariant results; the run ID names the output directory |
| 3b Spark Part B | one committed Part A run directory | `spark/PartB.scala` (`PartBMain`), `ConstrainedClosure.scala` | `run=<run-v1>/export/<table>/graphWindow=<s>-<e>/` Parquet plus `export/manifests/<target>.json`, `manifest.json`, `params.json`, `counts.json`, `invariants.json`; every row's provenance names the Part B run, and manifests carry the Part A run ID and invariant results; an existing run directory fails the run |
| 4a Neptune files | core records | `storage/graph/NeptuneBulkLoad.scala` | openCypher CSV for Researcher, Work, `AUTHORED`, `COAUTHORED_WITH` under `graph/neptune-bulk-load/v1/run=<runId>/`, plus `evidence/coauthored-with.jsonl` with supporting work IDs and provenance |
| 4b DynamoDB | run, reject, link, session, evidence, artifact records | `storage/kv/Tables.scala`, `DynamoDbKeyValueStore.scala` | keys `RUN#`, `MENTION#`, `SESSION#`, `BUNDLE#`, `ARTIFACT#`; conditional writes; rejects stored with their own provenance digest, never dropped |
| 4c S3 Vectors | embedding records | `storage/vectors/EmbeddingIngestion.scala`, `VectorLoader.scala`, `S3VectorsStore.scala`; text from `rag/semantic/*` | `chunk:v1` keys with validated metadata; conflicting duplicates rejected and recorded as `REJECT#vector:` items |
| 5a Runtime facts | release exports in S3 | `rag/runtime/GraphExports.scala` (`GraphExportReader`) | in-memory release view; every row carries its run ID, window, and policy or algorithm version; a row that fails validation fails the load |
| 5b Evidence | graph facts, optional semantic context | `rag/runtime/Retrieval.scala`, `Evidence.scala` | bounded evidence bundle with content hashes; stored as `BUNDLE#<bundleId>` in DynamoDB in `aws` mode |
| 5c Answer | bundle | `rag/runtime/Synthesis.scala`, `ClaimVerifier.scala`, `GraphRagPipeline.scala`; `services/app/Presenter.scala` | typed claims, each verified against in-bundle evidence; unsupported claims labeled and excluded from the answer text; abstention when nothing verifies; `GET /v1/evidence/{id}` returns source dataset, source record ID, run ID, and text hash |

## Gaps

These were first observed while tracing the code at `0c82710`. Phase 15 confirmed them: infra-engineer's
inventory of the code that aws mode would need lists the missing pieces
([ext-plan8-infra-engineer.md](agent-runs/phase-15/ext-plan8-infra-engineer.md), "PART 0 inventory"),
and the human decided not to build aws mode
([results-summary limitation 1](../experiments/phase-15/results-summary.md#limitations)). They remain
open at `135c703`.

- **Export layout hand-off.** Spark Part B writes Parquet under `run=<run-v1>/export/...`, while
  `GraphExportReader` reads JSON Lines at `graph/<artifact>/v1/run=<runId>/part-00000.jsonl`. No step
  in `modules/*/src/main` writes the `graph/<artifact>/v1/` JSON Lines objects. The Phase 15 inventory
  lists "a JSON-lines copy of the Part B export tables" as missing.
- **No loader entrypoint.** The DynamoDB loaders, `NeptuneBulkLoad`, and `EmbeddingIngestion` are
  library code with no `main` and no pipeline stage. The inventory lists the release loader as missing.
  The final inventory shows 0 Neptune clusters and 5 DynamoDB tables with an item-count estimate of 0
  ([inventory](agent-runs/phase-17/inventory-before-cleanup-dev.txt), sections 4-5).
- **Neptune is not queried at runtime.** The services compose `UnavailableGraphStore` in `aws` mode
  (`services/Main.scala`).
- **Semantic context is not composed at runtime** (`AwsComposition` leaves `semantic = None`), so no
  S3 Vectors data reaches answers.
- **The deployed runtime does not read pipeline output at all.** It runs in `fixture` mode on the
  synthetic `LocalFixture` release (release manifest section 2), so the answer stage of this lineage
  (5a-5c) has run in AWS only on fixture data.
- **Enrichment sources are synthetic.** In every EMR run the OpenAlex, Crossref, arXiv, and
  OpenCitations inputs were the committed synthetic samples (`datasets/dataset-manifest.yaml`,
  `sample_policy`). Every real-data edge therefore has `sourceDatasets = dblp` only (audit check
  `edge_source_datasets_not_dblp_only=0`).

## Real-data trace

From the DBLP snapshot to the Part B export, for the real extract `dblp-real-10k`. Counts are from the
committed records and the independent provenance audit
[raw/g2-provenance-audit.txt](../experiments/phase-16/eval/raw/g2-provenance-audit.txt).

| Step | Identifier | Count or check | Evidence |
|---|---|---|---|
| 0 Source | dblp release 2026-10-03 (md5 `cbd32910...ea00`, CC0-1.0), snapshot `dblp-2026-10-03-tcs-v1`; input-set manifest `datasets/input-sets/dblp-real-10k.tsv` (sha256 `badab59a...ae73`) | 9520 inproceedings records, 4,881,441 bytes, 6 objects | [release manifest section 4](../reports/releases/phase-17-final/manifest.md); [results-summary, A-real](../experiments/phase-15/results-summary.md#a-real-end-to-end-on-emr-on-real-dblp-data-dblp-real-10k) |
| 1 Hadoop | pipeline run `run:v1:085b7b1f...73db` | 9520 accepted, 0 rejected; 28414 author-papers; 37436 pairs; 215511 candidates | [A-real-hadoop-attempt1.record](../reports/deployments/phase-15/A-real-hadoop-attempt1.record) |
| 2 Entity resolution | ER run `run:v1:80a77099...f8e0`, policy er-policy-v5 | accepted 30500, conflict 1603, rejected 25881, unresolved 157527 | [run-A-real-hadoop-deploy-engineer.md](agent-runs/phase-15/run-A-real-hadoop-deploy-engineer.md) |
| 3a Spark Part A | pipeline run `run:v1:fba48062...77db`; Part A output run `run:v1:85b2b088...47aa` | 23150 researchers, 36594 edges, 24 invariants at 0 | [A-real-spark-part-a-attempt1.record](../reports/deployments/phase-15/A-real-spark-part-a-attempt1.record) |
| 3b Spark Part B | Phase 16 rerun, pipeline run `run:v1:bebf9533...e836` (Part B output run `run:v1:743e7897...6177`), path pairs `real-10k-path-pairs-v1.txt` | paths found 4, beyond depth 1, disconnected 2, endpoint missing 1 | [P16 record](../reports/deployments/phase-16/P16-spark-part-b-real-pairs.record); [evaluation.md section 2](evaluation.md#2-graph-correctness) |
| 4 S3 curated | `bounded-smoke/spark/env=dev/part-a/run=run-v1-85b2b088.../` and `.../part-b/` | the only store that holds pipeline output | P16 record (`input=` and `output=` lines) |

One sampled edge from the audit (sample_edge 01): `coedge:v1:a5422bfa...d19b` joins two researchers
with joint count 1 in 2024, supported by `work:dblp:conf/focs/AroraBCC24`, with `datasets=dblp`, Hadoop
run `run:v1:085b7b1f...73db`, and Part A run `run:v1:85b2b088...47aa`. All 20 sampled edges trace to a
DBLP key and the Hadoop and Part A run IDs. The audit stops at DBLP keys: the raw snapshot XML is not in
the repository, so title, year, and author list were not checked against it
([evaluation.md section 2](evaluation.md#2-graph-correctness), threats to validity).

Answer stage (fixture only): the Phase 17 smoke query "Who are the coauthors of Alice Adams?" returned
`qry-f4dd26baf3aa83313e19ac9a27b95adc` with claim evidence `evidence:v1:6bf64b1d...116c`, a graph-edge
item with a `sha256:` content hash
([query-evidence-redacted.json](../reports/deployments/phase-17/query-evidence-redacted.json)). That
evidence comes from `LocalFixture`, not from the real-data export above.

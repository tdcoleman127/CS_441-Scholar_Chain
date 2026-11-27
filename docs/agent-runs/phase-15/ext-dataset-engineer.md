# Phase 15 extension: dataset-engineer (real DBLP 10k input set)

Assembled by the orchestrator from dataset-engineer's final report, 2026-11-27 (UTC). Human approval: human-gate.md extension entry (real DBLP 10k input set).

```text
STATUS: COMPLETE (agent work); DBLP object size and sha256 PENDING until the human downloads and extracts.
Release: dblp-2026-10-03.xml.gz (DOI 10.4230/dblp.xml.2026-10-03), 1.03 GB, MD5 cbd329100ea1bbb2873fa2f6d414ea00,
CC0 1.0 (verified on drops.dagstuhl.de 2026-11-27).
Selection rule (datasets/input-sets/dblp-real-10k.prefixes.txt): article and inproceedings, years 2015-2025,
venues STOC, FOCS, SODA, ICALP, ITCS, ESA, STACS, APPROX/RANDOM; max 12000 records (never truncates), estimated
blocking candidates <= 400000; plain XML (splittable). Prior estimate about 9-11.5k records (unverified).
Input set datasets/input-sets/dblp-real-10k.tsv: snapshot dblp-2026-10-03-tcs-v1; DBLP excerpt (PENDING) plus the
existing dblp.dtd mirror and the four synthetic CC0 enrichment samples (no real enrichment joins).
sample-extract.sh: new dblp-filter mode (layout check over the whole dump, stats, candidate estimate, refusals).
validate_datasets.py: input-set validation (status ready only when nothing PENDING).
Tests: datasets/tests/run-tests.sh TESTS passed=174 failed=0 (33 dblp-filter, 11 input-set validator new).
validate-datasets: PASS passed=382 failed=0 warnings=9 (one is the expected PENDING object).
check.sh --skip-sbt --skip-terraform: gates 0-4, 9 OK (exit 3 INCOMPLETE by design).
Risks: jar-revision gate refuses datasets/** changes after a jar build (jars are rebuilt after Plan 8 anyway);
venue prefix spellings unverified until the extract runs; ResolveMain heap at the candidate ceiling (~1.5-2 GB, not
measured; entity-resolution-engineer).
```

## Follow-up: layout fix and final extract

- Human's first extract (fetch.sh download MD5-verified) refused: records=3224, layout_stray_lines=58293342. Cause: record close and next start share a line (4,942,759 times) and some records start with a leading space; the old extractor skipped those records, so 3224 was wrong.
- Fix: lines cut at record boundaries, leading blanks trimmed; integrity check (text outside records, nested start, type-mismatched close, unclosed at end, starts != closes). New tests; TESTS passed=181 failed=0; validate-datasets PASS 382/0 (warnings 7); input set status ready.
- Independent gawk close-tag cross-check: 12,998,506 records in the dump (equal to the extractor's starts and closes); per-venue counts equal the extract's for all 8 venues.
- Final extract (8 venues unchanged; widening rejected because candidates grew ~8x while records grew ~3x): records 9520 (all inproceedings), mentions 28,414, max authors 13, 2015-2020 window 4720, est_candidates 215,272 (largest mention block li|j:104), 4,857,690 bytes, sha256 ba67e57687e11ded4f603e0b7470b9a543d49ff3835d0ba5d89ccd4211842111. expat parse with dblp.dtd: well-formed, 9520 unique keys.
- Open: ResolveMain heap at ~215k candidates (~1 GB+, not measured); jar-revision gate excludes datasets/ (jars rebuilt after Plan 8 anyway); enrichment sources remain synthetic samples.

"""Group 2: full-population provenance and integrity audit of the real-data Spark Part A export.

Owner: experiment-engineer. Read only. Input: a local copy of the Part A run
run:v1:85b2b088...47aa window=2015-2025 tables coauthor-edges/ and components/ (parquet), the
same download the human made for Phase 16 step 1 (outside the repository). Output: a plain-text
report on stdout (the caller saves it under raw/). Needs pyarrow (read only).

Usage: python g2_provenance_audit.py <part-a window dir> <expected part-a run id> <sample size> <seed>
       <input-set prefixes file, datasets/input-sets/dblp-real-10k.prefixes.txt>

Every rule below is applied to EVERY row. A seeded random sample of edges is also printed in full
so a human can trace each supporting work ID back to the DBLP record by hand.
"""

import hashlib
import os
import random
import re
import sys

import pyarrow.parquet as pq

RE_RESEARCHER = re.compile(r"^researcher:sc1:[0-9a-f]{64}$")
RE_EDGE = re.compile(r"^coedge:v1:[0-9a-f]{64}$")
RE_WORK = re.compile(r"^work:dblp:\S+$")
RE_RUN = re.compile(r"^run:v1:[0-9a-f]{64}$")


def file_digests(d):
    out = []
    for root, _, files in os.walk(d):
        for f in sorted(files):
            p = os.path.join(root, f)
            h = hashlib.sha256(open(p, "rb").read()).hexdigest()
            out.append((os.path.relpath(p, d).replace(os.sep, "/"), os.path.getsize(p), h))
    return sorted(out)


def main():
    base, run_id, n_sample, seed = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
    prefixes_file = sys.argv[5]
    prefixes = tuple(
        "work:dblp:" + ln.strip()
        for ln in open(prefixes_file, encoding="utf-8")
        if ln.strip() and not ln.startswith("#")
    )
    print("schema=p16-g2-provenance-audit/v1")
    print(f"expected_part_a_run={run_id}")
    print(f"input_set_prefixes={len(prefixes)} file_sha256={hashlib.sha256(open(prefixes_file, 'rb').read()).hexdigest()}")
    for rel, size, h in file_digests(base):
        print(f"input_file {rel} bytes={size} sha256={h}")
    edges = pq.read_table(os.path.join(base, "coauthor-edges")).to_pylist()
    comps = pq.read_table(os.path.join(base, "components")).to_pylist()
    researchers = {r["researcherId"] for r in comps}
    print(f"rows coauthor_edges={len(edges)} components={len(comps)} distinct_researchers={len(researchers)}")

    c = {}

    def bump(k, cond):
        c[k] = c.get(k, 0) + (1 if cond else 0)

    pair_seen, id_seen = {}, {}
    endpoints = set()
    hadoop_runs = {}
    for e in edges:
        lo, hi = e["researcherLow"], e["researcherHigh"]
        endpoints.update([lo, hi])
        pair_seen[(lo, hi)] = pair_seen.get((lo, hi), 0) + 1
        id_seen[e["edgeId"]] = id_seen.get(e["edgeId"], 0) + 1
        sw = e["supportingWorkIds"] or []
        bump("edge_endpoint_bad_format", not (RE_RESEARCHER.match(lo or "") and RE_RESEARCHER.match(hi or "")))
        bump("edge_self_loop", lo == hi)
        bump("edge_non_canonical_order", (lo or "") >= (hi or ""))
        bump("edge_dangling_endpoint", lo not in researchers or hi not in researchers)
        bump("edge_id_bad_format", not RE_EDGE.match(e["edgeId"] or ""))
        bump("edge_source_record_id_ne_edge_id", e["sourceRecordId"] != e["edgeId"])
        bump("edge_no_supporting_work", len(sw) == 0)
        bump("edge_support_count_ne_joint_count", len(sw) != e["jointPublicationCount"])
        bump("edge_supporting_work_duplicate_within_edge", len(set(sw)) != len(sw))
        bump("edge_supporting_work_bad_format", any(not RE_WORK.match(w) for w in sw))
        bump("edge_supporting_work_outside_input_set_prefixes", any(not w.startswith(prefixes) for w in sw))
        bump("edge_source_datasets_empty", len(e["sourceDatasets"] or []) == 0)
        bump("edge_source_datasets_not_dblp_only", set(e["sourceDatasets"] or []) != {"dblp"})
        bump("edge_source_pipeline_run_ids_empty", len(e["sourcePipelineRunIds"] or []) == 0)
        bump("edge_source_pipeline_run_id_bad_format", any(not RE_RUN.match(r) for r in e["sourcePipelineRunIds"] or []))
        bump("edge_pipeline_run_id_ne_expected", e["pipelineRunId"] != run_id)
        bump("edge_dataset_label_missing", not e["sourceDataset"])
        bump("edge_policy_version_missing", not e["policyVersion"])
        fy, ly = e["firstCollaborationYear"], e["lastCollaborationYear"]
        bump("edge_year_missing", fy is None or ly is None)
        bump("edge_year_out_of_window_or_inverted",
             fy is None or ly is None or not (e["windowStartYear"] <= fy <= ly <= e["windowEndYear"]))
        for r in e["sourcePipelineRunIds"] or []:
            hadoop_runs[r] = hadoop_runs.get(r, 0) + 1
    c["edge_duplicate_pair_extra_rows"] = sum(v - 1 for v in pair_seen.values())
    c["edge_duplicate_id_extra_rows"] = sum(v - 1 for v in id_seen.values())

    comp_seen = {}
    for r in comps:
        comp_seen[r["researcherId"]] = comp_seen.get(r["researcherId"], 0) + 1
        bump("component_researcher_bad_format", not RE_RESEARCHER.match(r["researcherId"] or ""))
        bump("component_id_not_a_member", r["componentId"] not in researchers)
        bump("component_pipeline_run_id_ne_expected", r["pipelineRunId"] != run_id)
        bump("component_source_record_id_ne_researcher", r["sourceRecordId"] != r["researcherId"])
    c["component_duplicate_researcher_extra_rows"] = sum(v - 1 for v in comp_seen.values())
    sizes = {}
    for r in comps:
        sizes.setdefault(r["componentId"], set()).add(r["componentSize"])
    members = {}
    for r in comps:
        members[r["componentId"]] = members.get(r["componentId"], 0) + 1
    c["component_size_inconsistent"] = sum(1 for k, v in sizes.items() if len(v) != 1 or next(iter(v)) != members[k])
    comp_of = {r["researcherId"]: r["componentId"] for r in comps}
    c["edge_endpoints_in_different_components"] = sum(
        1 for e in edges if comp_of.get(e["researcherLow"]) != comp_of.get(e["researcherHigh"]))

    isolated = researchers - endpoints
    print(f"researchers_with_no_edge={len(isolated)}")
    print(f"edge_endpoint_researchers={len(endpoints)}")
    print(f"components={len(members)} largest_component={max(members.values())}")
    print(f"distinct_supporting_works={len({w for e in edges for w in e['supportingWorkIds']})}")
    print(f"supporting_work_refs_total={sum(len(e['supportingWorkIds']) for e in edges)}")
    for r, n in sorted(hadoop_runs.items()):
        print(f"source_pipeline_run {r} edges={n}")
    for k in sorted(c):
        print(f"check {k}={c[k]}")
    print(f"checks_total={len(c)} checks_nonzero={sum(1 for v in c.values() if v)}")

    rng = random.Random(seed)
    sample = rng.sample(sorted(edges, key=lambda e: e["edgeId"]), n_sample)
    print(f"sample seed={seed} n={n_sample} (sorted by edgeId, random.Random(seed).sample)")
    for i, e in enumerate(sample, 1):
        print("sample_edge {:02d} {} low={} high={} joint={} years={}-{} works={} datasets={} hadoop_runs={} run={}".format(
            i, e["edgeId"], e["researcherLow"], e["researcherHigh"], e["jointPublicationCount"],
            e["firstCollaborationYear"], e["lastCollaborationYear"], ",".join(e["supportingWorkIds"]),
            ",".join(e["sourceDatasets"]), ",".join(e["sourcePipelineRunIds"]), e["pipelineRunId"]))


if __name__ == "__main__":
    main()

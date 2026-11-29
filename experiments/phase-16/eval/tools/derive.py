"""Phase 16 evaluation: derive every table from raw files and committed evidence.

Owner: experiment-engineer. Python 3 standard library only; deterministic; read only except for
the output directory. Usage, from the repository root:
  python -I -B experiments/phase-16/eval/tools/derive.py            write experiments/phase-16/eval/derived/
  python -I -B experiments/phase-16/eval/tools/derive.py --check    regenerate in memory and compare
"""

import glob
import gzip
import math
import os
import re
import sys

E = "experiments/phase-16/eval"
RAW = E + "/raw"
OUT = E + "/derived"
PA = "reports/deployments/phase-15/A-real-spark-part-a-attempt1-evidence/am-stdout-PART-lines-redacted.txt"
PB = "reports/deployments/phase-16/P16-spark-part-b-real-pairs-evidence/am-stdout-PART-lines-redacted.txt"
ER = "experiments/phase-16/offline/raw/04-er-gold-eval-v5.txt"
P15 = "experiments/phase-15/plots"
F4 = glob.glob("experiments/results/p15-f-recovery-task-stop/*/summary.txt")
F3 = sorted(glob.glob("experiments/results/p15-f-idempotency*/*/summary.txt"))


def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read().replace("\r\n", "\n")


def wilson(k, n, z=1.959964):
    if n == 0:
        return "n/a"
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return f"[{max(0.0, c - h):.3f}, {min(1.0, c + h):.3f}]"


def tsv(rows):
    return "".join("\t".join(str(x) for x in r) + "\n" for r in rows)


def part_counts(path, prefix):
    counts, inv = {}, {}
    status = None
    for ln in read(path).splitlines():
        m = re.match(prefix + r" count (\S+)=(-?\d+)$", ln)
        if m:
            counts[m.group(1)] = int(m.group(2))
        m = re.match(prefix + r" invariant (\S+)=(-?\d+)$", ln)
        if m:
            inv[m.group(1)] = int(m.group(2))
        m = re.match(prefix + r" invariantStatus=(\S+)$", ln)
        if m:
            status = m.group(1)
    return counts, inv, status


def kv_lines(text, key_prefix):
    out = {}
    for ln in text.splitlines():
        if ln.startswith(key_prefix):
            k, _, v = ln[len(key_prefix):].partition("=")
            out[k.strip()] = v.strip()
    return out


def g1():
    rows = [["scope", "row", "n", "TP", "FP", "TN", "FN", "U+", "U-", "P", "P_wilson95", "R", "R_wilson95",
             "F1", "coverage", "unresolved"]]
    txt = read(ER)
    sha = re.search(r"worksheet sha256=(\S+)", txt).group(1)
    pol = re.search(r"policy (\S+), features (\S+)", txt)
    section = None
    for ln in txt.splitlines():
        if ln.startswith("Confusion by match path"):
            section = "by-path"
        elif ln.startswith("Threshold sweep"):
            section = "sweep"
        elif ln.startswith("Confusion by selection stratum"):
            section = "by-stratum"
        m = re.match(r"^(\S.*?)\s+n=\s*(\d+) TP=\s*(\d+) FP=\s*(\d+) TN=\s*(\d+) FN=\s*(\d+) U\+=\s*(\d+) U-=\s*(\d+) "
                     r"P=(\S+) (\[[^\]]*\]|n/a) R=(\S+) (\[[^\]]*\]|n/a) F1=(\S+) coverage=(\S+) unresolved=(\S+)$", ln)
        if m and section:
            rows.append([section] + list(m.groups()))
    a, _, _ = part_counts(PA, "PART-A")
    acc, con = a["erAcceptedRecords"], a["erVetoRecords:conflict.jsonl"]
    rej, unr = a["erVetoRecords:rejected.jsonl"], a["erVetoRecords:unresolved.jsonl"]
    tot = acc + con + rej + unr
    real = [["decision", "records", "share"],
            ["accepted", acc, f"{acc / tot:.4f}"], ["conflict", con, f"{con / tot:.4f}"],
            ["rejected", rej, f"{rej / tot:.4f}"], ["unresolved", unr, f"{unr / tot:.4f}"],
            ["total", tot, "1.0000"],
            ["decided (accepted+rejected)", acc + rej, f"{(acc + rej) / tot:.4f}"],
            ["accepted mention links applied", a["erAcceptedMentionLinksApplied"],
             f"of {a['erAcceptedMentionLinks']} links"],
            ["accepted mention links dangling", a["erAcceptedMentionLinksDangling"],
             f"{a['erAcceptedMentionLinksDangling'] / a['erAcceptedMentionLinks']:.6f}"],
            ["accepted work links not applied", a["erAcceptedWorkLinksNotApplied"], f"of {acc} records"],
            ["researchers merged", a["researchersMerged"], f"of {a['researchers']} researchers"]]
    head = f"# G1 gold set: worksheet sha256={sha} policy={pol.group(1)} features={pol.group(2)} source={ER}\n"
    return {"g1-er-gold-metrics.tsv": head + tsv(rows),
            "g1-er-real-decisions.tsv": f"# G1 real run (no labels; coverage only). source={PA}\n" + tsv(real)}


def g2():
    a, ia, _ = part_counts(PA, "PART-A")
    b, ib, sb = part_counts(PB, "PART-B")
    audit = read(RAW + "/g2-provenance-audit.txt")
    chk = {m.group(1): int(m.group(2)) for m in re.finditer(r"^check (\S+)=(\d+)$", audit, re.M)}
    edges, res = a["coauthorEdges"], a["researchers"]
    iso = int(re.search(r"researchers_with_no_edge=(\d+)", audit).group(1))
    rows = [["measure", "numerator", "denominator", "rate", "source"],
            ["edge referential integrity failures (dangling endpoint)", ia["edge-dangling-endpoint"], edges,
             f"{ia['edge-dangling-endpoint'] / edges:.6f}", "EMR invariant edge-dangling-endpoint"],
            ["edge dangling endpoint (independent audit, all rows)", chk["edge_dangling_endpoint"], edges,
             f"{chk['edge_dangling_endpoint'] / edges:.6f}", "raw/g2-provenance-audit.txt"],
            ["authored rows with dangling researcher or work", ia["authored-dangling-researcher"] + ia["authored-dangling-work"],
             a["authored"], f"{(ia['authored-dangling-researcher'] + ia['authored-dangling-work']) / a['authored']:.6f}",
             "EMR invariants authored-dangling-*"],
            ["ER accepted mention links dangling", a["erAcceptedMentionLinksDangling"], a["erAcceptedMentionLinks"],
             f"{a['erAcceptedMentionLinksDangling'] / a['erAcceptedMentionLinks']:.6f}", "EMR count"],
            ["duplicate edges (pair)", chk["edge_duplicate_pair_extra_rows"], edges,
             f"{chk['edge_duplicate_pair_extra_rows'] / edges:.6f}", "audit; EMR invariant edge-duplicate-pair=%d" % ia["edge-duplicate-pair"]],
            ["duplicate edges (id)", chk["edge_duplicate_id_extra_rows"], edges,
             f"{chk['edge_duplicate_id_extra_rows'] / edges:.6f}", "audit; EMR invariant edge-duplicate-id=%d" % ia["edge-duplicate-id"]],
            ["duplicate author-paper mentions in input", a["inputAuthorPaperDuplicateMention"], a["inputAuthorPaperRows"],
             f"{a['inputAuthorPaperDuplicateMention'] / a['inputAuthorPaperRows']:.6f}", "EMR count"],
            ["orphan researchers (no coauthor edge in window)", iso, res, f"{iso / res:.6f}",
             "audit; EMR singletonResearchers=%d" % a["singletonResearchers"]],
            ["edges with no supporting work", chk["edge_no_supporting_work"], edges,
             f"{chk['edge_no_supporting_work'] / edges:.6f}", "audit"],
            ["edge-support rate (edges whose supporting-work count equals jointPublicationCount)",
             edges - chk["edge_support_count_ne_joint_count"], edges,
             f"{(edges - chk['edge_support_count_ne_joint_count']) / edges:.6f}", "audit; EMR edge-support-missing-work=%d" % ia["edge-support-missing-work"]],
            ["edges with complete provenance (datasets, Hadoop run IDs, Part A run ID, record ID)",
             edges - max(chk["edge_source_datasets_empty"], chk["edge_source_pipeline_run_ids_empty"],
                         chk["edge_pipeline_run_id_ne_expected"], chk["edge_source_record_id_ne_edge_id"]),
             edges, "see checks", "audit"],
            ["supporting works outside the input-set venue prefixes", chk["edge_supporting_work_outside_input_set_prefixes"],
             edges, f"{chk['edge_supporting_work_outside_input_set_prefixes'] / edges:.6f}", "audit"]]
    inv = [["part", "invariant", "violations"]]
    inv += [["A", k, v] for k, v in sorted(ia.items())]
    inv += [["B", k, v] for k, v in sorted(ib.items())]
    inv.append(["B", "invariantStatus", sb])
    paths = [["status", "pairs"]] + [[k.split(":", 1)[1], v] for k, v in sorted(b.items()) if k.startswith("paths:")]
    summ = [["item", "value"], ["part A invariants", len(ia)], ["part A invariants nonzero", sum(1 for v in ia.values() if v)],
            ["part B invariants", len(ib)], ["part B invariants nonzero", sum(1 for v in ib.values() if v)],
            ["audit checks", len(chk)], ["audit checks nonzero", sum(1 for v in chk.values() if v)]]
    return {"g2-graph-rates.tsv": f"# G2 sources: {PA}; {PB}; {RAW}/g2-provenance-audit.txt\n" + tsv(rows),
            "g2-invariants.tsv": tsv(inv), "g2-paths.tsv": tsv(paths), "g2-summary.tsv": tsv(summ)}


def g3():
    clean = re.sub(r"\x1b\[[0-9;]*m", "", read(RAW + "/g3-retrieval-benchmark-sbt.txt"))
    meta = re.search(r"^RETRIEVAL-EVAL-META (.*)$", clean, re.M).group(1)
    suite = re.search(r"RetrievalBenchmarkSuite finished: (\d+) failed, (\d+) ignored, (\d+) total", clean).groups()
    pat = r"mode=(\S+) k=(\d+) recall=(\S+) precision=(\S+) mrr=(\S+) ndcg=(\S+) n=(\d+)"
    head = ["subset", "mode", "k", "recall", "precision", "mrr", "ndcg", "n"]
    rows = [head]
    for m in re.finditer(r"^RETRIEVAL-EVAL " + pat + r"$", clean, re.M):
        rows.append(["all"] + list(m.groups()))
    for m in re.finditer(r"^RETRIEVAL-EVAL-SUBSET subset=(\S+) " + pat + r"$", clean, re.M):
        rows.append(list(m.groups()))
    wide = [["subset", "metric", "mode", "k=1", "k=3", "k=5", "k=10"]]
    idx = {(r[0], r[1], r[2]): r for r in rows[1:]}
    for sub in sorted({r[0] for r in rows[1:]}, key=lambda s: (s != "all", s)):
        for mi, metric in ((3, "recall"), (4, "precision"), (5, "mrr"), (6, "ndcg")):
            for mode in ("graph", "vector", "fused"):
                wide.append([sub, metric, mode] + [idx[(sub, mode, k)][mi] if (sub, mode, k) in idx else "n/a"
                                                   for k in ("1", "3", "5", "10")])
    note = (f"# G3 source {RAW}/g3-retrieval-benchmark-sbt.txt; suite failed={suite[0]} ignored={suite[1]} total={suite[2]}\n"
            f"# {meta}\n")
    return {"g3-retrieval-long.tsv": note + tsv(rows), "g3-retrieval-wide.tsv": note + tsv(wide)}


def g4():
    log = read(RAW + "/g4-rag-benchmark-sbt.txt")
    clean = re.sub(r"\x1b\[[0-9;]*m", "", log)
    m = re.search(r"GraphRagBenchmarkSuite finished: (\d+) failed, (\d+) ignored, (\d+) total", clean)
    failed, ignored, total = (int(x) for x in m.groups())
    other = re.findall(r"Test run (\S+) finished: (\d+) failed, (\d+) ignored, (\d+) total", clean)
    cases = [ln.split("\t") for ln in read(E + "/inputs/g4-answer-benchmark-cases-v1.tsv").splitlines()
             if ln and not ln.startswith("#")]
    hdr, body = cases[0], cases[1:]
    ix = {h: i for i, h in enumerate(hdr)}
    allpass = failed == 0 and ignored == 0
    k = (lambda n: n if allpass else 0)

    def s(kind, col):
        return sum(int(r[ix[col]]) for r in body if r[ix["kind"]] == kind)

    ans = [r for r in body if r[ix["kind"]] == "answer"]
    abst = [r for r in body if r[ix["kind"]] == "abstain"]
    ref = [r for r in body if r[ix["kind"]] == "refuse"]
    nclaims = s("answer", "claims")
    rows = [["measure", "k", "n", "rate", "wilson95", "definition"],
            ["claim support rate (answer cases)", k(nclaims), nclaims, f"{k(nclaims) / nclaims:.3f}", wilson(k(nclaims), nclaims),
             "claims with verdict VERIFIED and every evidence ID present in the bundle, B01-B15"],
            ["coauthor-edge claim validity", k(s("answer", "edge_claims")), s("answer", "edge_claims"), "", wilson(k(s("answer", "edge_claims")), s("answer", "edge_claims")), "B01, B10"],
            ["graph-path claim validity", k(s("answer", "path_claims")), s("answer", "path_claims"), "", wilson(k(s("answer", "path_claims")), s("answer", "path_claims")), "B02 exact node sequence"],
            ["numeric accuracy (values inside claims)", k(s("answer", "numbers")), s("answer", "numbers"), "", wilson(k(s("answer", "numbers")), s("answer", "numbers")), "exact equality"],
            ["identifier accuracy (resolved or candidate IDs)", k(sum(int(r[ix["ids"]]) for r in body[:15])), sum(int(r[ix["ids"]]) for r in body[:15]), "", "", "exact list equality, B01-B15"],
            ["correct abstentions (right reason)", k(len(abst)), len(abst), "", wilson(k(len(abst)), len(abst)), "B03 B04 B07 B11 B12 B13"],
            ["false abstentions on answerable cases", 0 if allpass else len(ans), len(ans), "", wilson(0 if allpass else len(ans), len(ans)), "answer cases that did not answer"],
            ["correct refusals", k(len(ref)), len(ref), "", "", "B14 B15"],
            ["injected contradictions caught by the verifier", k(3), 3, "", "", "B16 (V2 wrong claim, V1 fabricated ID, V5 wrong number)"],
            ["fabricated-only answer turned into abstention", k(1), 1, "", "", "B17"],
            ["contradiction rate among released verified claims", 0 if allpass else "n/a", nclaims, "", "", "released claims contradicted by evidence"],
            ["supporting-publication validity", "NOT_MEASURED", "", "", "", "suite checks evidence-ID resolution only, not that each cited work is a joint publication"]]
    runs = [["suite", "failed", "ignored", "total"]] + [[a, b, c, d] for a, b, c, d in other]
    return {"g4-answer-quality.tsv": "# G4 fixture benchmark (template synthesizer, no LLM). All rates conditional on the suite result below.\n" + tsv(rows),
            "g4-suite-runs.tsv": tsv(runs)}


def g5():
    out = {}
    d = [ln.split("\t") for ln in read(P15 + "/d-query-load.tsv").splitlines() if ln]
    h = {x: i for i, x in enumerate(d[0])}
    cols = ["clients", "count", "throughput_rps", "throughput_2xx_rps", "status_2xx", "status_429", "rate_429",
            "status_5xx", "transport_errors", "latency_2xx_p50_ms", "latency_2xx_p95_ms", "latency_2xx_p99_ms",
            "latency_2xx_max_ms"]
    out["g5-d-query-load.tsv"] = "# source " + P15 + "/d-query-load.tsv (make-plots --check REPRODUCED)\n" + tsv(
        [cols] + [[r[h[c]] for c in cols] for r in d[1:]])

    def ts(x):
        hh, mm, ss = (int(v) for v in x[11:19].split(":"))
        return hh * 3600 + mm * 60 + ss

    rows = [["run", "pressure_bucket_start", "scale_out_after", "scale_out_by", "scale_out_delay_s_bounds",
             "work_end", "scale_in_after", "scale_in_by", "scale_in_delay_s_bounds"]]
    for name, f in (("B sample-v1 attempt 1", "b-timeline-sample-attempt1.tsv"),
                    ("B-real attempt 2", "b-timeline-real-attempt2.tsv")):
        t = [ln.split("\t") for ln in read(P15 + "/" + f).splitlines()[1:] if ln]
        bucket = next(r[1] for r in t if r[2] == "ContainerPending_max_avg" and r[3].split("/")[0] not in ("0", "n"))
        so = next(r for r in t if r[2] == "scale_out")
        si = next(r for r in t if r[2] == "scale_in")
        so_after = re.search(r"after sample (\S+)\)", so[3]).group(1)
        si_after = re.search(r"after sample (\S+)\)", si[3]).group(1)
        work_end = next(r[1] for r in t if r[2] == "source-jobs-2-3-45-7_end")
        lo = max(0, ts(so_after) - (ts(bucket) + 300))
        hi = ts(so[1]) - ts(bucket)
        rows.append([name, bucket, so_after, so[1], f"[{lo}, {hi}]", work_end, si_after, si[1],
                     f"[{ts(si_after) - ts(work_end)}, {ts(si[1]) - ts(work_end)}]"])
    out["g5-scaling-delay.tsv"] = ("# scale-out delay: from pressure onset (inside the first 5-min ContainerPending>0 bucket) to the first sample with one "
                                   "more running core node; scale-in delay: from the end of the last work step to the sample showing one fewer. Sources: "
                                   + P15 + "/b-timeline-*.tsv\n" + tsv(rows))
    rec = kv_lines(read(F4[0]), "")
    keys = ["end_reason", "client_downtime_ms", "client_downtime_upper_bound_ms", "stop_to_first_non200_ms",
            "ecs_stop_to_new_task_started_ms", "new_task_started_to_healthz_200_ms", "ecs_stop_to_healthz_200_ms",
            "outage_statuses", "non200_after_recovery"]
    out["g5-recovery.tsv"] = "# source " + F4[0] + "\n" + tsv([["key", "value"]] + [[k, rec[k]] for k in keys])
    idem = [["run", "checks_match", "checks_differ", "checks_not_observed"]]
    for f in F3:
        kv = kv_lines(read(f), "")
        idem.append([f.split("/")[-2], kv.get("checks_match", "n/a"), kv.get("checks_differ", "n/a"), kv.get("checks_not_observed", "n/a")])
    out["g5-idempotency.tsv"] = tsv(idem)
    cost = [ln for ln in read(E + "/inputs/g5-cost-estimates-v1.tsv").splitlines() if ln and not ln.startswith("#")]
    vals = [float(c.split("\t")[3]) for c in cost[1:] if re.match(r"^\d", c.split("\t")[3])]
    out["g5-costs.tsv"] = "\n".join(cost) + f"\nTOTAL itemized estimates\t\t\t{sum(vals):.2f}\n"
    return out


def g6():
    txt = read(RAW + "/g6-factory-counts.txt")
    out = {}
    cur, rows = None, []
    for ln in txt.splitlines():
        if ln.startswith("TABLE "):
            if cur:
                out[f"g6-{cur}.tsv"] = tsv(rows)
            parts = ln.split()
            cur, rows = parts[1], [parts[2:]]
        elif ln.startswith("ROW ") and cur:
            rows.append(ln.split()[2:])
    if cur:
        out[f"g6-{cur}.tsv"] = tsv(rows)
    tot = [["total", "value"]]
    for ln in txt.splitlines():
        if ln.startswith("total "):
            tot += [x.split("=", 1) for x in ln[6:].split()]
    out["g6-totals.tsv"] = tsv(tot)
    return out


def g7():
    rows = [["check", "result", "source"]]
    sb = read(RAW + "/g7-make-plots-check.txt")
    rows.append(["phase-15 make-plots --check", re.search(r"RESULT status=(\S+)", sb).group(1), RAW + "/g7-make-plots-check.txt"])
    cv = read(RAW + "/g7-checksum-verify.txt")
    m = re.search(r"RESULT manifests_ok=(\d+) manifests_failed=(\d+)", cv)
    rows.append(["sealed runs and evidence SHA256SUMS", f"ok={m.group(1)} failed={m.group(2)}", RAW + "/g7-checksum-verify.txt"])
    with gzip.open(RAW + "/g7-sbt-check.txt.gz", "rt", encoding="utf-8", errors="replace") as f:
        sc = re.sub(r"\x1b\[[0-9;]*m", "", f.read())
    tot = re.findall(r"Passed: Total (\d+), Failed (\d+), Errors (\d+), Passed (\d+)(?:, Skipped (\d+))?", sc)
    agg = [sum(int(t[i] or 0) for t in tot) for i in range(5)]
    ex = re.search(r"^exit=(\d+)$", sc, re.M)
    rows.append(["sbt check at HEAD", f"exit={ex.group(1)} test_runs={len(tot)} total={agg[0]} failed={agg[1]} "
                 f"errors={agg[2]} passed={agg[3]} skipped={agg[4]} markTestRun={'updated' if 'markTestRun: updated' in sc else 'absent'}",
                 RAW + "/g7-sbt-check.txt.gz"])
    return {"g7-reproducibility.tsv": tsv(rows)}


def build():
    out = {}
    for f in (g1, g2, g3, g4, g5, g6, g7):
        out.update(f())
    return out


def main():
    out = build()
    if len(sys.argv) > 1 and sys.argv[1] == "--check":
        bad = 0
        for name, content in sorted(out.items()):
            p = os.path.join(OUT, name)
            same = os.path.exists(p) and read(p) == content
            print(f"[derive] CHECK {'SAME' if same else 'DIFF'} {name}")
            bad += 0 if same else 1
        extra = sorted(set(os.listdir(OUT)) - set(out)) if os.path.isdir(OUT) else []
        for x in extra:
            print(f"[derive] CHECK EXTRA {x}")
        status = "REPRODUCED" if bad == 0 and not extra else "NOT-REPRODUCED"
        print(f"[derive] RESULT status={status} files={len(out)}")
        sys.exit(0 if status == "REPRODUCED" else 1)
    os.makedirs(OUT, exist_ok=True)
    for name, content in sorted(out.items()):
        with open(os.path.join(OUT, name), "w", encoding="utf-8", newline="\n") as f:
            f.write(content)
    print(f"[derive] RESULT status=WRITTEN files={len(out)} dir={OUT}")


if __name__ == "__main__":
    main()

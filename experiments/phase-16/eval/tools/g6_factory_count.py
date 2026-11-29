"""Group 6: agentic-factory counts from text (docs/agent-runs/** and a git log dump).

Owner: experiment-engineer. Read only. Python 3 standard library only. Deterministic.
Usage: python -I -B g6_factory_count.py <repo root> <git log dump file>
The git log dump is `git log --format=%H%x09%s` saved under raw/ before this runs.

Counting rules (each is a regular expression over text; they are approximations, see LIMITS):
R1 review file: a .md file under docs/agent-runs/ whose name contains "review" and that has a
   verdict match V = (?i)verdict\\W{0,4}(APPROVE|REQUEST_CHANGES). Its verdict is the FIRST V match.
   Phase = the phase-NN directory; files outside a phase directory are reported as phase "xx".
R2 repair iterations per phase = review files with verdict REQUEST_CHANGES in that phase.
R3 review cycle: within a phase, review files sorted by name; a cycle starts at the first review
   and after every APPROVE. First-pass accepted = the cycle's first review is APPROVE.
   Agent of a cycle = the roster agent (code-reviewer excluded) named most often in the first
   review file of the cycle (ties broken alphabetically); "unattributed" if none is named.
R4 findings by severity: in review files, each line that contains one of the upper-case words
   BLOCKER, CRITICAL, HIGH, MAJOR, MEDIUM, MINOR, LOW, NIT is counted once, at its highest
   severity in that order. Mapping: BLOCKER/CRITICAL -> critical, HIGH/MAJOR -> major,
   MEDIUM -> medium, MINOR/LOW/NIT -> minor.
R5 BLOCKED-ON events: lines in any docs/agent-runs/**/*.md that match
   (?i)STATUS:\\W{0,3}BLOCKED-ON  or  (?i)\\bpass \\d+\\W{0,3}BLOCKED-ON.
R6 guard or ownership blocks caught: lines that match (?i)BLOCKED by guard or
   (?i)guard-(dangerous|ownership)\\S*[^\\n]{0,80}\\b(blocked|blocks|refused|denied|rejected)\\b.
R7 manual interventions: lines that match (?i)^\\W*(human action|manual intervention)\\b, plus
   lines MANUAL ACTION REQUIRED: <value> whose value is not none/n-a/-/empty.
R8 tests that caught a defect: lines that match
   (?i)\\btests?\\b[^\\n]{0,60}\\b(caught|prevented|exposed|failed without)\\b.
R9 substantial human rewrite: lines that match
   (?i)(human (rewrote|rewrite|rewritten)|rewritten by the human|substantial(ly)? rewr).
R10 git: commits whose subject matches (?i)^phase[ -]?(\\d+) are counted per phase; subjects that
   also match (?i)\\brepair\\b and (?i)\\breview are counted separately.
R5-R9 skip work orders (files named prompt.md or containing "work-order"), because those quote
   the rules and the specification rather than record events.
LIMITS: text rules over- and under-count (a line can quote a rule, a summary can repeat a finding,
reports were condensed by the orchestrator, fast-track phases 05-09 have no review files).
"""

import os
import re
import sys
from collections import Counter, defaultdict

ROSTER = [
    "factory-engineer", "build-engineer", "domain-engineer", "dataset-engineer", "hadoop-engineer",
    "entity-resolution-engineer", "spark-engineer", "storage-engineer", "rag-engineer",
    "service-engineer", "test-engineer", "infra-engineer", "deploy-engineer",
    "experiment-engineer", "documentation-engineer", "incident-responder", "dependency-updater",
]
V = re.compile(r"(?i)verdict\W{0,4}(APPROVE|REQUEST_CHANGES)")
SEV = [("BLOCKER", "critical"), ("CRITICAL", "critical"), ("HIGH", "major"), ("MAJOR", "major"),
       ("MEDIUM", "medium"), ("MINOR", "minor"), ("LOW", "minor"), ("NIT", "minor")]
SEV_RE = [(re.compile(r"\b" + w + r"\b"), cls) for w, cls in SEV]
R5 = [re.compile(r"(?i)STATUS:\W{0,3}BLOCKED-ON"), re.compile(r"(?i)\bpass \d+\W{0,3}BLOCKED-ON")]
R6 = [re.compile(r"(?i)BLOCKED by guard"),
      re.compile(r"(?i)guard-(dangerous|ownership)\S*[^\n]{0,80}\b(blocked|blocks|refused|denied|rejected)\b")]
R7a = re.compile(r"(?i)^\W*(human action|manual intervention)\b")
R7b = re.compile(r"(?i)MANUAL ACTION REQUIRED:\s*(.*)$")
R8 = re.compile(r"(?i)\btests?\b[^\n]{0,60}\b(caught|prevented|exposed|failed without)\b")
R9 = re.compile(r"(?i)(human (rewrote|rewrite|rewritten)|rewritten by the human|substantial(ly)? rewr)")
PH = re.compile(r"phase-(\d\d)")
GIT_PH = re.compile(r"(?i)^phase[ -]?(\d+)")


def phase_of(rel):
    m = PH.search(rel)
    return m.group(1) if m else "xx"


def main():
    root, gitlog = sys.argv[1], sys.argv[2]
    runs = os.path.join(root, "docs", "agent-runs")
    files = []
    for d, _, fs in os.walk(runs):
        for f in fs:
            if f.endswith(".md"):
                p = os.path.join(d, f)
                files.append((os.path.relpath(p, root).replace(os.sep, "/"), p))
    files.sort()
    print("schema=p16-g6-factory-counts/v1")
    print(f"files_scanned={len(files)}")

    reviews = []  # (phase, rel, verdict, agent, text)
    line_hits = Counter()
    per_phase = defaultdict(Counter)
    sev = Counter()
    sev_phase = defaultdict(Counter)
    for rel, p in files:
        text = open(p, encoding="utf-8", errors="replace").read()
        ph = phase_of(rel)
        name = os.path.basename(rel).lower()
        is_order = name == "prompt.md" or "work-order" in name
        for ln in ([] if is_order else text.splitlines()):
            if any(r.search(ln) for r in R5):
                line_hits["blocked_on"] += 1
                per_phase[ph]["blocked_on"] += 1
            if any(r.search(ln) for r in R6):
                line_hits["guard_blocks"] += 1
                per_phase[ph]["guard_blocks"] += 1
            m7 = R7b.search(ln)
            if R7a.search(ln) or (m7 and m7.group(1).strip().strip("*`.").lower() not in ("", "none", "n/a", "na", "-")):
                line_hits["manual_interventions"] += 1
                per_phase[ph]["manual_interventions"] += 1
            if R8.search(ln):
                line_hits["tests_caught"] += 1
                per_phase[ph]["tests_caught"] += 1
            if R9.search(ln):
                line_hits["human_rewrite"] += 1
                per_phase[ph]["human_rewrite"] += 1
        if "review" in name:
            m = V.search(text)
            if m:
                verdict = m.group(1).upper()
                head = text
                counts = {a: len(re.findall(r"\b" + re.escape(a) + r"\b", head)) for a in ROSTER}
                best = sorted((-n, a) for a, n in counts.items() if n > 0)
                agent = best[0][1] if best else "unattributed"
                reviews.append((ph, rel, verdict, agent))
                for ln in text.splitlines():
                    for rx, cls in SEV_RE:
                        if rx.search(ln):
                            sev[cls] += 1
                            sev_phase[ph][cls] += 1
                            break

    print(f"review_files={len(reviews)}")
    for ph, rel, verdict, agent in reviews:
        print(f"review {ph} {rel} verdict={verdict} attributed_agent={agent}")

    by_phase = defaultdict(list)
    for r in reviews:
        by_phase[r[0]].append(r)
    cycles = []
    for ph in sorted(by_phase):
        cur = None
        for r in by_phase[ph]:
            if cur is None:
                cur = {"phase": ph, "first": r, "rounds": 0}
            cur["rounds"] += 1
            if r[2] == "APPROVE":
                cycles.append(cur)
                cur = None
        if cur is not None:
            cur["open"] = True
            cycles.append(cur)
    for c in cycles:
        print("cycle phase={} first={} agent={} first_verdict={} rounds={} closed={}".format(
            c["phase"], c["first"][1], c["first"][3], c["first"][2], c["rounds"], "no" if c.get("open") else "yes"))

    print("TABLE per_phase phase review_files approve request_changes repair_iterations cycles first_pass_accepted "
          "blocked_on guard_blocks manual_interventions tests_caught human_rewrite")
    phases = sorted(set(by_phase) | set(per_phase))
    for ph in phases:
        rv = by_phase.get(ph, [])
        ap = sum(1 for r in rv if r[2] == "APPROVE")
        rc = sum(1 for r in rv if r[2] == "REQUEST_CHANGES")
        cy = [c for c in cycles if c["phase"] == ph]
        fp = sum(1 for c in cy if c["first"][2] == "APPROVE")
        pp = per_phase.get(ph, Counter())
        print(f"ROW per_phase {ph} {len(rv)} {ap} {rc} {rc} {len(cy)} {fp} {pp['blocked_on']} {pp['guard_blocks']} "
              f"{pp['manual_interventions']} {pp['tests_caught']} {pp['human_rewrite']}")

    print("TABLE per_agent agent cycles first_pass_accepted rate")
    ag = defaultdict(lambda: [0, 0])
    for c in cycles:
        ag[c["first"][3]][0] += 1
        ag[c["first"][3]][1] += 1 if c["first"][2] == "APPROVE" else 0
    for a in sorted(ag):
        n, k = ag[a]
        print(f"ROW per_agent {a} {n} {k} {k / n:.3f}")

    print("TABLE severity class lines")
    for cls in ("critical", "major", "medium", "minor"):
        print(f"ROW severity {cls} {sev[cls]}")

    git = [ln.rstrip("\n").split("\t", 1) for ln in open(gitlog, encoding="utf-8") if "\t" in ln]
    gp = defaultdict(Counter)
    for _, subj in git:
        m = GIT_PH.search(subj.strip())
        ph = f"{int(m.group(1)):02d}" if m else "none"
        gp[ph]["commits"] += 1
        if re.search(r"(?i)\brepair", subj):
            gp[ph]["repair"] += 1
        if re.search(r"(?i)\breview", subj):
            gp[ph]["review"] += 1
    print(f"git_commits_total={len(git)}")
    print("TABLE git phase commits subjects_with_repair subjects_with_review")
    for ph in sorted(gp):
        print(f"ROW git {ph} {gp[ph]['commits']} {gp[ph]['repair']} {gp[ph]['review']}")

    for k in ("blocked_on", "guard_blocks", "manual_interventions", "tests_caught", "human_rewrite"):
        print(f"total {k}={line_hits[k]}")
    tot_c = len(cycles)
    tot_fp = sum(1 for c in cycles if c["first"][2] == "APPROVE")
    print(f"total review_cycles={tot_c} first_pass_accepted={tot_fp}")
    print(f"total repair_iterations={sum(1 for r in reviews if r[2] == 'REQUEST_CHANGES')}")


if __name__ == "__main__":
    main()

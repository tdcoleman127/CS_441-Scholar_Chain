#!/usr/bin/env python3
"""Phase 15 derived plots and tables: read raw evidence, write standalone SVG, TSV, and captions.

Owner: experiment-engineer. Run through experiments/phase-15/tools/make-plots.sh (one command).

Tool choice: Python 3 standard library only (no matplotlib, no gnuplot, no new dependency). The SVG is
written by hand, so the output is byte-for-byte deterministic for the same inputs, and
`make-plots.sh --check` can prove that the committed plots are reproducible from the raw files.

Inputs are listed in experiments/phase-15/plots/inputs.tsv (committed). Each row is
    kind <TAB> figure <TAB> label <TAB> path1 <TAB> path2
  b_timeline    one figure per row: path1 = deploy evidence directory, path2 = pipeline .record file
  step_compare  rows with the same figure name form one figure: path1 = evidence dir, path2 = record
  d_levels      one figure per row: path1 = results root, path2 = experiment-id prefix; every run
                directory <root>/<prefix>*/<run-id>/ with summary.txt is included (a new level or a
                rerun appears without any change here)
Adding tonight's real-data runs is a new row in inputs.tsv, not a code change.

Raw inputs are only read. Nothing that may hold an account ID is copied: from .record files only
started_utc, ended_utc, run_id, cluster_id, profile, input_set, snapshot, status, and config_* are read;
from S3 listings only the key segments after "snapshot=" are used; from pipeline-stdout-redacted.log only
the job name and the numeric counters=TreeMap(...) and framework=TreeMap(...) entries of COUNTERS lines.

Every figure names its dataset (synthetic sample-v1, real DBLP dblp-real-10k, or the runtime fixture) in
its subtitle and caption, so sample-data and real-data plots cannot be confused.
"""

import glob
import json
import math
import os
import re
import sys
from datetime import datetime, timedelta, timezone

UTC = timezone.utc
COLORS = ["#1f77b4", "#d62728", "#2ca02c", "#9467bd", "#ff7f0e", "#8c564b", "#17becf", "#7f7f7f"]

# ---------------------------------------------------------------------------------------------------
# Parsing helpers
# ---------------------------------------------------------------------------------------------------

_ISO = re.compile(
    r"^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,9}))?(Z|[+-]\d{2}:?\d{2})?$"
)


def parse_iso(s):
    """ISO-8601 with Z, an offset, or no zone (taken as UTC) -> aware UTC datetime."""
    m = _ISO.match(s.strip())
    if not m:
        raise ValueError("not an ISO-8601 timestamp: %r" % s)
    y, mo, d, h, mi, se, frac, tz = m.groups()
    micro = int((frac or "0").ljust(6, "0")[:6])
    dt = datetime(int(y), int(mo), int(d), int(h), int(mi), int(se), micro)
    if tz in (None, "Z"):
        off = timedelta(0)
    else:
        sign = 1 if tz[0] == "+" else -1
        digits = tz[1:].replace(":", "")
        off = sign * timedelta(hours=int(digits[:2]), minutes=int(digits[2:]))
    return (dt - off).replace(tzinfo=UTC)


def utc_str(dt, ms=False):
    if ms:
        return dt.strftime("%Y-%m-%dT%H:%M:%S.") + "%03dZ" % (dt.microsecond // 1000)
    return dt.strftime("%Y-%m-%dT%H:%M:%SZ")


def read_record(path):
    """Pipeline .record (key=value). Only non-identifying keys are kept."""
    keep = {"status", "stage", "profile", "input_set", "snapshot", "run_id", "cluster_id",
            "started_utc", "ended_utc", "step_names", "git_sha", "jar_git_sha"}
    out = {}
    if not path or not os.path.isfile(path):
        return out
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\r\n")
            if "=" not in line:
                continue
            k, v = line.split("=", 1)
            if k in keep:
                out[k] = v
            elif k.startswith("config_"):
                out[k] = v
    return out


DATASET_KIND = {"sample-v1": "SYNTHETIC sample data", "dblp-real-10k": "REAL DBLP data"}


def dataset_label(rec):
    """Dataset of a hadoop-stage record: kind, input set, snapshot (from the record, never assumed)."""
    s = rec.get("input_set", "n/a")
    return "%s (input set %s, snapshot %s)" % (DATASET_KIND.get(s, "unlabelled input set"), s, rec.get("snapshot", "n/a"))


_TREEMAP = re.compile(r"\b(counters|framework)=TreeMap\(([^()]*)\)")


def read_job_counters(evidence_dir):
    """pipeline-stdout-redacted.log COUNTERS lines -> {job: {"app": {name: int}, "fw": {name: int}}} or None.

    Only the job name and the numeric TreeMap entries are read (no paths, no identifiers). The framework
    names keep only the part after the last ':' (for example TOTAL_LAUNCHED_REDUCES, REDUCE_SHUFFLE_BYTES)."""
    path = os.path.join(evidence_dir, "pipeline-stdout-redacted.log")
    if not os.path.isfile(path):
        return None
    jobs = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = re.search(r"\bCOUNTERS step=\S+ JOB ([a-z-]+) ok=([a-z]+)", line)
            if not m:
                continue
            entry = jobs.setdefault(m.group(1), {"ok": m.group(2), "app": {}, "fw": {}})
            for kind, body in _TREEMAP.findall(line):
                for k, v in re.findall(r"([^,]+?) -> (-?[0-9]+)", body):
                    name = k.strip().rsplit(":", 1)[-1]
                    entry["app" if kind == "counters" else "fw"][name] = int(v)
    return jobs or None


def short_run(run_id):
    m = re.match(r"^run:v1:([0-9a-f]{8})[0-9a-f]*([0-9a-f]{4})$", run_id or "")
    return "run:v1:%s...%s" % m.groups() if m else (run_id or "n/a")


def short_step(name):
    n = re.sub(r"^scholarchain-[a-z]+-", "", name)
    return re.sub(r"-[0-9a-f]{12}$", "", n)


def read_steps(evidence_dir):
    path = os.path.join(evidence_dir, "emr-list-steps.json")
    if not os.path.isfile(path):
        return []
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    steps = []
    for s in data.get("Steps", []):
        tl = s.get("Status", {}).get("Timeline", {})
        if "StartDateTime" not in tl:
            continue
        start = parse_iso(tl["StartDateTime"])
        end = parse_iso(tl["EndDateTime"]) if "EndDateTime" in tl else None
        steps.append({"name": short_step(s.get("Name", "?")), "state": s.get("Status", {}).get("State", "?"),
                      "start": start, "end": end})
    steps.sort(key=lambda s: s["start"])
    return steps


def read_cw(evidence_dir, metric):
    path = os.path.join(evidence_dir, "cw-%s.json" % metric)
    if not os.path.isfile(path):
        return None
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    pts = []
    for p in data.get("Datapoints", []):
        row = {"t": parse_iso(p["Timestamp"])}
        for k in ("Average", "Maximum", "Minimum", "Sum"):
            if k in p:
                row[k] = float(p[k])
        pts.append(row)
    pts.sort(key=lambda r: r["t"])
    return pts


def bucket_seconds(pts, default=300):
    diffs = [(b["t"] - a["t"]).total_seconds() for a, b in zip(pts, pts[1:])]
    diffs = [d for d in diffs if d > 0]
    return int(min(diffs)) if diffs else default


def read_instance_groups(evidence_dir):
    """timeseries-instance-groups.txt: utc state MASTER req run state CORE req run state."""
    path = os.path.join(evidence_dir, "timeseries-instance-groups.txt")
    rows = []
    if not os.path.isfile(path):
        return rows
    # The raw file separates fields inside one line with bare CR (AWS CLI text output captured on
    # Windows), so lines end only at LF here and CR counts as whitespace.
    with open(path, encoding="utf-8", newline="\n") as f:
        for line in f:
            parts = line.replace("\r", " ").split()
            if len(parts) < 2 or "CORE" not in parts:
                continue
            i = parts.index("CORE")
            rows.append({"t": parse_iso(parts[0]), "cluster": parts[1],
                         "core_req": int(parts[i + 1]), "core_run": int(parts[i + 2]),
                         "core_state": parts[i + 3] if len(parts) > i + 3 else "?"})
    return rows


ACTIVE_CLUSTER = ("RUNNING", "WAITING")


def scale_events(ig):
    """Scale-out / scale-in edges in the CORE running count between consecutive samples.

    Counted only when both samples show an active cluster (RUNNING or WAITING) and the earlier running count
    is above 0, so start-up provisioning (0 -> 2) and termination (n -> 0) are never called scaling. Each edge
    is known only to lie between the two samples."""
    out = []
    for a, b in zip(ig, ig[1:]):
        if a["cluster"] not in ACTIVE_CLUSTER or b["cluster"] not in ACTIVE_CLUSTER or a["core_run"] <= 0:
            continue
        if b["core_run"] != a["core_run"]:
            out.append({"kind": "scale-out" if b["core_run"] > a["core_run"] else "scale-in",
                        "from": a["core_run"], "to": b["core_run"], "after": a["t"], "by": b["t"]})
    return out


def read_summary(path):
    out = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\r\n")
            if "=" in line:
                k, v = line.split("=", 1)
                out[k] = v
    return out


def part_indices(evidence_dir):
    """S3 output listing -> {job: {"r": set(indices), "m": set(indices)}} (key segments after snapshot=)."""
    path = os.path.join(evidence_dir, "s3-ls-hadoop-output.txt")
    jobs = {}
    if not os.path.isfile(path):
        return None
    with open(path, encoding="utf-8") as f:
        for line in f:
            key = line.split()[-1] if line.split() else ""
            segs = key.split("/")
            idx = [i for i, s in enumerate(segs) if s.startswith("snapshot=")]
            if not idx or idx[0] + 1 >= len(segs):
                continue
            job = segs[idx[0] + 1]
            m = re.match(r"^part-([mr])-(\d+)", segs[-1])
            if not m:
                continue
            jobs.setdefault(job, {"r": set(), "m": set()})[m.group(1)].add(int(m.group(2)))
    return jobs


# ---------------------------------------------------------------------------------------------------
# Minimal deterministic SVG
# ---------------------------------------------------------------------------------------------------

def esc(s):
    return str(s).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")


def f2(x):
    return ("%.2f" % x).rstrip("0").rstrip(".") if isinstance(x, float) else str(x)


class Svg:
    def __init__(self, w, h):
        self.w, self.h, self.items = w, h, []

    def add(self, s):
        self.items.append(s)

    def line(self, x1, y1, x2, y2, color="#000", width=1.0, dash=None):
        d = ' stroke-dasharray="%s"' % dash if dash else ""
        self.add('<line x1="%s" y1="%s" x2="%s" y2="%s" stroke="%s" stroke-width="%s"%s/>'
                 % (f2(x1), f2(y1), f2(x2), f2(y2), color, f2(width), d))

    def polyline(self, pts, color, width=1.5, dash=None):
        if len(pts) < 2:
            return
        d = ' stroke-dasharray="%s"' % dash if dash else ""
        self.add('<polyline fill="none" stroke="%s" stroke-width="%s"%s points="%s"/>'
                 % (color, f2(width), d, " ".join("%s,%s" % (f2(x), f2(y)) for x, y in pts)))

    def rect(self, x, y, w, h, fill, stroke="none", opacity=None):
        o = ' fill-opacity="%s"' % f2(opacity) if opacity is not None else ""
        self.add('<rect x="%s" y="%s" width="%s" height="%s" fill="%s" stroke="%s"%s/>'
                 % (f2(x), f2(y), f2(max(w, 0.0)), f2(max(h, 0.0)), fill, stroke, o))

    def circle(self, x, y, r, color, hollow=False):
        fill = "#fff" if hollow else color
        self.add('<circle cx="%s" cy="%s" r="%s" fill="%s" stroke="%s" stroke-width="1.5"/>'
                 % (f2(x), f2(y), f2(r), fill, color))

    def square(self, x, y, r, color, hollow=False):
        fill = "#fff" if hollow else color
        self.add('<rect x="%s" y="%s" width="%s" height="%s" fill="%s" stroke="%s" stroke-width="1.5"/>'
                 % (f2(x - r), f2(y - r), f2(2 * r), f2(2 * r), fill, color))

    def text(self, x, y, s, size=11, anchor="start", color="#000", rotate=None, weight=None):
        r = ' transform="rotate(%s %s %s)"' % (rotate, f2(x), f2(y)) if rotate is not None else ""
        wgt = ' font-weight="%s"' % weight if weight else ""
        self.add('<text x="%s" y="%s" font-size="%s" text-anchor="%s" fill="%s"%s%s>%s</text>'
                 % (f2(x), f2(y), size, anchor, color, wgt, r, esc(s)))

    def render(self):
        head = ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" '
                'font-family="DejaVu Sans, Arial, Helvetica, sans-serif">' % (self.w, self.h, self.w, self.h))
        return "\n".join([head, '<rect x="0" y="0" width="%d" height="%d" fill="#fff"/>' % (self.w, self.h)]
                         + self.items + ["</svg>", ""])


def nice_ticks(lo, hi, n=5):
    if hi <= lo:
        hi = lo + 1.0
    raw = (hi - lo) / max(n, 1)
    mag = 10 ** math.floor(math.log10(raw))
    step = next(m * mag for m in (1, 2, 2.5, 5, 10) if m * mag >= raw)
    start = math.floor(lo / step) * step
    ticks, v = [], start
    while True:  # the last tick is the first one at or above hi, so every value fits inside the axis
        ticks.append(round(v, 10))
        if v >= hi - step * 1e-9:
            return ticks
        v += step


class Panel:
    def __init__(self, svg, x, y, w, h, xmin, xmax, ymin, ymax):
        self.s, self.x, self.y, self.w, self.h = svg, x, y, w, h
        self.xmin, self.xmax, self.ymin, self.ymax = xmin, xmax, ymin, ymax

    def px(self, v):
        return self.x + (v - self.xmin) / (self.xmax - self.xmin) * self.w

    def py(self, v):
        return self.y + self.h - (v - self.ymin) / (self.ymax - self.ymin) * self.h

    def frame(self, title, ylabel, yticks, yfmt=lambda v: f2(float(v))):
        s = self.s
        s.rect(self.x, self.y, self.w, self.h, "none", stroke="#444")
        for t in yticks:
            if self.ymin <= t <= self.ymax:
                yy = self.py(t)
                s.line(self.x, yy, self.x + self.w, yy, "#e5e5e5", 1)
                s.line(self.x - 4, yy, self.x, yy, "#444", 1)
                s.text(self.x - 6, yy + 4, yfmt(t), 10, "end")
        s.text(self.x, self.y - 8, title, 12, "start", weight="bold")
        s.text(self.x - 46, self.y + self.h / 2, ylabel, 10, "middle", rotate=-90)

    def xticks(self, ticks, fmt, label=None):
        for t in ticks:
            if self.xmin <= t <= self.xmax:
                xx = self.px(t)
                self.s.line(xx, self.y + self.h, xx, self.y + self.h + 4, "#444", 1)
                self.s.text(xx, self.y + self.h + 16, fmt(t), 10, "middle")
        if label:
            self.s.text(self.x + self.w / 2, self.y + self.h + 32, label, 10, "middle")


def legend(svg, x, y, entries):
    """entries: (label, color, style) with style line|dash|bar|circle|square."""
    for i, (lab, color, style) in enumerate(entries):
        yy = y + i * 15
        if style == "bar":
            svg.rect(x, yy - 8, 14, 9, color, opacity=0.7)
        elif style == "circle":
            svg.circle(x + 7, yy - 4, 4, color)
        elif style == "square":
            svg.square(x + 7, yy - 4, 4, color)
        else:
            svg.line(x, yy - 4, x + 14, yy - 4, color, 2, "5,3" if style == "dash" else None)
        svg.text(x + 20, yy, lab, 10)


def write(path, text):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


# ---------------------------------------------------------------------------------------------------
# Figure a: B scaling timeline
# ---------------------------------------------------------------------------------------------------

def fig_b_timeline(out_dir, figure, label, evidence, record_path, repo):
    rec = read_record(record_path)
    ig = read_instance_groups(evidence)
    steps = read_steps(evidence)
    cp = read_cw(evidence, "ContainerPending")
    ym = read_cw(evidence, "YARNMemoryAvailablePercentage")
    cn = read_cw(evidence, "CoreNodesRunning")
    missing = [n for n, v in (("timeseries-instance-groups.txt", ig), ("emr-list-steps.json", steps),
                              ("cw-ContainerPending.json", cp), ("cw-YARNMemoryAvailablePercentage.json", ym),
                              ("cw-CoreNodesRunning.json", cn)) if not v]
    times = [r["t"] for r in ig] + [s["start"] for s in steps] + [s["end"] for s in steps if s["end"]]
    for series in (cp, ym, cn):
        if series:
            bs = bucket_seconds(series)
            times += [p["t"] for p in series] + [p["t"] + timedelta(seconds=bs) for p in series]
    if not times:
        raise SystemExit("b_timeline %s: no usable evidence in %s" % (label, evidence))
    t0 = min(times).replace(second=0, microsecond=0)
    t1 = max(times)
    t1 = (t1 + timedelta(minutes=1)).replace(second=0, microsecond=0)
    sec = lambda t: (t - t0).total_seconds()
    span = sec(t1)
    W, H = 980, 760
    svg = Svg(W, H)
    svg.text(20, 24, "Experiment B scaling timeline (%s): EMR core nodes, YARN pending containers and memory" % label, 14,
             weight="bold")
    svg.text(20, 42, "run %s (record status %s), cluster %s, profile %s; all times UTC" % (
        short_run(rec.get("run_id")), rec.get("status", "n/a"), rec.get("cluster_id", "n/a"), rec.get("profile", "n/a")), 11)
    svg.text(20, 58, "Dataset: %s" % dataset_label(rec), 11, weight="bold")
    px0, pw = 80, 700
    panels = []
    tsv = ["source\tutc\tseries\tvalue"]

    # Panel 1: core requested / running
    ymax1 = max([r["core_req"] for r in ig] + [r["core_run"] for r in ig] + [3]) + 1
    p1 = Panel(svg, px0, 80, pw, 170, 0, span, 0, ymax1)
    p1.frame("CORE instance group: requested and running nodes (list-instance-groups samples)", "nodes",
             list(range(0, ymax1 + 1)), lambda v: str(int(v)))
    panels.append(p1)
    for key, color, dash, name in (("core_req", COLORS[0], None, "requested"), ("core_run", COLORS[1], "6,3", "running")):
        pts = []
        for i, r in enumerate(ig):
            x = p1.px(sec(r["t"]))
            if i > 0:
                pts.append((x, pts[-1][1]))
            pts.append((x, p1.py(r[key])))
            tsv.append("instance-groups\t%s\tcore_%s\t%d" % (utc_str(r["t"]), name, r[key]))
        svg.polyline(pts, color, 2.2 if key == "core_req" else 2.0, dash)
    if cn:
        bs = bucket_seconds(cn)
        for p in cn:
            xa, xb = p1.px(sec(p["t"])), p1.px(sec(p["t"]) + bs)
            if "Maximum" in p:
                svg.line(xa, p1.py(p["Maximum"]) - 3, xb, p1.py(p["Maximum"]) - 3, COLORS[2], 1.2, "2,2")
            tsv.append("cloudwatch\t%s\tCoreNodesRunning_min_max\t%s/%s" % (
                utc_str(p["t"]), f2(p.get("Minimum", float("nan"))), f2(p.get("Maximum", float("nan")))))
    prev = None
    for r in ig:
        if prev is not None and r["core_req"] != prev:
            x = p1.px(sec(r["t"]))
            svg.text(x + 3, p1.py(r["core_req"]) - 6, "req %d->%d" % (prev, r["core_req"]), 10, color=COLORS[0])
        prev = r["core_req"]
    legend(svg, px0 + pw + 20, 100, [("core requested", COLORS[0], "line"), ("core running", COLORS[1], "dash"),
                                     ("CoreNodesRunning max", COLORS[2], "dash"), ("(CloudWatch, 5-min,", "#fff", "line"),
                                     (" drawn 3 px above)", "#fff", "line")])

    # Panel 2: ContainerPending
    cmax = max([p.get("Maximum", 0) for p in (cp or [])] + [1])
    yt2 = nice_ticks(0, cmax * 1.1)
    p2 = Panel(svg, px0, 300, pw, 160, 0, span, 0, yt2[-1])
    p2.frame("YARN ContainerPending (CloudWatch 5-min buckets: maximum and average)", "containers", yt2,
             lambda v: str(int(v)))
    panels.append(p2)
    if cp:
        bs = bucket_seconds(cp)
        for p in cp:
            xa, xb = p2.px(sec(p["t"])), p2.px(sec(p["t"]) + bs)
            mx = p.get("Maximum", 0.0)
            svg.rect(xa, p2.py(mx), xb - xa, p2.py(0) - p2.py(mx), COLORS[4], opacity=0.35)
            if "Average" in p:
                svg.line(xa, p2.py(p["Average"]), xb, p2.py(p["Average"]), COLORS[3], 2)
            if mx > 0:
                svg.text((xa + xb) / 2, p2.py(mx) - 4, "max %s" % f2(mx), 9, "middle")
            tsv.append("cloudwatch\t%s\tContainerPending_max_avg\t%s/%s" % (
                utc_str(p["t"]), f2(mx), "%.3f" % p["Average"] if "Average" in p else "n/a"))
    legend(svg, px0 + pw + 20, 320, [("maximum (bar)", COLORS[4], "bar"), ("average", COLORS[3], "line")])

    # Panel 3: YARN memory available
    p3 = Panel(svg, px0, 510, pw, 160, 0, span, 0, 100)
    p3.frame("YARNMemoryAvailablePercentage (CloudWatch 5-min buckets: minimum and average)", "percent",
             [0, 25, 50, 75, 100], lambda v: str(int(v)))
    panels.append(p3)
    if ym:
        bs = bucket_seconds(ym)
        for p in ym:
            xa, xb = p3.px(sec(p["t"])), p3.px(sec(p["t"]) + bs)
            if "Minimum" in p:
                svg.line(xa, p3.py(p["Minimum"]), xb, p3.py(p["Minimum"]), COLORS[1], 2)
            if "Average" in p:
                svg.line(xa, p3.py(p["Average"]), xb, p3.py(p["Average"]), COLORS[0], 2, "5,3")
            tsv.append("cloudwatch\t%s\tYARNMemoryAvailablePercentage_min_avg\t%s/%s" % (
                utc_str(p["t"]), f2(p.get("Minimum", float("nan"))), "%.3f" % p.get("Average", float("nan"))))
    legend(svg, px0 + pw + 20, 530, [("minimum", COLORS[1], "line"), ("average", COLORS[0], "dash")])

    # Step boundaries across all panels
    for i, s in enumerate(steps):
        xs = p1.px(sec(s["start"]))
        xe = p1.px(sec(s["end"])) if s["end"] else p1.px(span)
        for p in panels:
            svg.rect(xs, p.y, xe - xs, p.h, COLORS[(i + 5) % len(COLORS)], opacity=0.07)
            svg.line(xs, p.y, xs, p.y + p.h, "#555", 1, "3,3")
            svg.line(xe, p.y, xe, p.y + p.h, "#555", 1, "3,3")
        svg.text(xs + 2, p1.y + 12 + 12 * (i % 3), "step %d %s" % (i + 1, s["name"]), 9, color="#333")
        tsv.append("emr-step\t%s\t%s_start\t%s" % (utc_str(s["start"]), s["name"], s["state"]))
        if s["end"]:
            tsv.append("emr-step\t%s\t%s_end\t%.1f s" % (utc_str(s["end"]), s["name"], (s["end"] - s["start"]).total_seconds()))

    # Scale-out and scale-in marks (CORE running count changes between two samples of an active cluster)
    events = scale_events(ig)
    for k, e in enumerate(events):
        color = COLORS[2] if e["kind"] == "scale-out" else COLORS[3]
        xa, xb = p1.px(sec(e["after"])), p1.px(sec(e["by"]))
        for p in panels:
            svg.rect(xa, p.y, xb - xa, p.h, color, opacity=0.18)
            svg.line(xb, p.y, xb, p.y + p.h, color, 2)
        svg.text(xb + 3, p1.y + p1.h - 8 - 12 * (k % 3), "%s %d->%d by %s" % (
            e["kind"], e["from"], e["to"], e["by"].strftime("%H:%M:%S")), 10, color=color, weight="bold")
        tsv.append("instance-groups\t%s\t%s\tcore running %d->%d (after sample %s)" % (
            utc_str(e["by"]), e["kind"].replace("-", "_"), e["from"], e["to"], utc_str(e["after"])))
    legend(svg, px0 + pw + 20, 200, [("scale-out mark", COLORS[2], "bar"), ("scale-in mark", COLORS[3], "bar")])

    # Time axis on the bottom panel only
    step_min = 5 if span <= 3600 else (10 if span <= 7200 else 30)
    ticks = list(range(0, int(span) + 1, step_min * 60))
    p3.xticks(ticks, lambda v: (t0 + timedelta(seconds=v)).strftime("%H:%M"), "time (UTC), %s" % t0.strftime("%Y-%m-%d"))
    svg.text(20, H - 22, "Sources: %s (timeseries-instance-groups.txt, emr-list-steps.json, cw-*.json); %s" % (
        os.path.relpath(evidence, repo).replace(os.sep, "/"), os.path.relpath(record_path, repo).replace(os.sep, "/")), 9)
    svg.text(20, H - 8, "Derived by experiments/phase-15/tools/derive_plots.py; CloudWatch -06:00 timestamps converted to UTC; "
             "bucket timestamp = bucket start.", 9)

    base = "b-timeline-%s" % figure
    write(os.path.join(out_dir, base + ".svg"), svg.render())
    write(os.path.join(out_dir, base + ".tsv"), "\n".join(tsv) + "\n")
    cap = [
        "Figure %s.svg: Experiment B scaling timeline, %s." % (base, label),
        "Run: pipeline run %s (record status %s), cluster %s, profile %s, input set %s, snapshot %s." % (
            rec.get("run_id", "n/a"), rec.get("status", "n/a"), rec.get("cluster_id", "n/a"), rec.get("profile", "n/a"),
            rec.get("input_set", "n/a"), rec.get("snapshot", "n/a")),
        "Dataset: %s." % dataset_label(rec),
        "Record window: %s to %s." % (rec.get("started_utc", "n/a"), rec.get("ended_utc", "n/a")),
        "Scale marks (derived from the instance-group samples; shaded from the last sample before the change to the "
        "first sample that shows it): %s." % ("; ".join(
            "%s, core running %d->%d, after %s and by %s" % (e["kind"], e["from"], e["to"], utc_str(e["after"]), utc_str(e["by"]))
            for e in events) or "none (no change in the CORE running count while the cluster was RUNNING or WAITING)"),
        "Sources (raw, read only): %s/{timeseries-instance-groups.txt, emr-list-steps.json, cw-ContainerPending.json, "
        "cw-YARNMemoryAvailablePercentage.json, cw-CoreNodesRunning.json}; %s." % (
            os.path.relpath(evidence, repo).replace(os.sep, "/"), os.path.relpath(record_path, repo).replace(os.sep, "/")),
        "Data table: %s.tsv (every plotted value, UTC)." % base,
        "Caveats:",
        "- Instance-group samples are deploy-engineer's list-instance-groups polls (%s); a change is drawn at the first "
        "sample that shows it, so each edge is late by up to one poll interval." % poll_intervals(ig),
        "- CloudWatch values are 5-minute buckets (bucket start shown, drawn across the bucket). A bucket mixes before and after "
        "a change, so CoreNodesRunning min/max 2/3 in one bucket is consistent with either order.",
        "- CloudWatch timestamps are converted to UTC from the offset each file carries (the capturing host's zone).",
        "- Requested core count sequence observed in the samples: %s." % requested_sequence(ig),
        "- One run. It shows whether managed scaling acted in this run, not a capacity curve.",
    ]
    if missing:
        cap.append("- Missing inputs (panels drawn without them): %s." % ", ".join(missing))
    cap += figure_caveats(out_dir, base)
    write(os.path.join(out_dir, base + ".caption.txt"), "\n".join(cap) + "\n")
    return base


def poll_intervals(ig):
    gaps = [int((b["t"] - a["t"]).total_seconds()) for a, b in zip(ig, ig[1:])]
    if not gaps:
        return "fewer than two samples"
    return "%d samples, intervals %d to %d s" % (len(ig), min(gaps), max(gaps))


def requested_sequence(ig):
    seq = []
    for r in ig:
        if not seq or seq[-1][0] != r["core_req"]:
            seq.append((r["core_req"], r["t"]))
    if not seq:
        return "no instance-group samples"
    if len(seq) == 1:
        return "%d throughout (no change)" % seq[0][0]
    return " -> ".join("%d (%s)" % (v, t.strftime("%H:%M:%SZ")) for v, t in seq)


CAVEATS_DIR = None  # set in main: experiments/phase-15/plots/caveats


def figure_caveats(out_dir, base):
    """Figure-specific caveats, written by hand from the evidence, in plots/caveats/<base>.txt (optional)."""
    path = os.path.join(CAVEATS_DIR, base + ".txt") if CAVEATS_DIR else None
    if not path or not os.path.isfile(path):
        return []
    with open(path, encoding="utf-8") as f:
        lines = [l.rstrip("\r\n") for l in f if l.strip() and not l.startswith("#")]
    return ["Figure-specific caveats (plots/caveats/%s.txt):" % base] + lines


# ---------------------------------------------------------------------------------------------------
# Figure b: D query load
# ---------------------------------------------------------------------------------------------------

def fig_d_levels(out_dir, figure, label, root, prefix, repo):
    runs = []
    snapshots = set()
    for summ in sorted(glob.glob(os.path.join(root, prefix + "*", "*", "summary.txt"))):
        run_dir = os.path.dirname(summ)
        s = read_summary(summ)
        status = "n/a"
        rj = os.path.join(run_dir, "run.json")
        if os.path.isfile(rj):
            with open(rj, encoding="utf-8") as f:
                rjd = json.load(f)
            status = rjd.get("status", "n/a")
            snapshots.add(rjd.get("dataset_snapshot") or "n/a")
        try:
            runs.append({
                "run_id": os.path.basename(run_dir), "dir": os.path.relpath(run_dir, repo).replace(os.sep, "/"),
                "clients": int(s["clients"]), "load_status": s.get("load_status", "n/a"), "run_status": status,
                "count": int(s["count"]), "rps": float(s["throughput_rps"]), "rps2": float(s["throughput_2xx_rps"]),
                "s2": int(s["status_2xx"]), "s429": int(s["status_429"]), "s5": int(s["status_5xx"]),
                "trans": int(s["transport_errors"]), "rate429": s.get("rate_429", "n/a"),
                "p50": float(s["latency_2xx_ms_p50"]), "p95": float(s["latency_2xx_ms_p95"]),
                "p99": float(s["latency_2xx_ms_p99"]), "max": float(s["latency_2xx_ms_max"]),
                "answered": s.get("answered_2xx", "n/a")})
        except (KeyError, ValueError) as e:
            runs.append({"run_id": os.path.basename(run_dir), "error": "summary unparseable: %s" % e})
    good = sorted([r for r in runs if "error" not in r], key=lambda r: (r["clients"], r["run_id"]))
    bad = [r for r in runs if "error" in r]
    if not good:
        raise SystemExit("d_levels %s: no summary.txt under %s/%s*" % (label, root, prefix))
    levels = sorted({r["clients"] for r in good})
    W, H = 980, 520
    svg = Svg(W, H)
    svg.text(20, 24, "Experiment D query load: throughput and 2xx latency against concurrent clients (%d run(s), levels %s)" % (
        len(good), ", ".join(str(c) for c in levels)), 14, weight="bold")
    svg.text(20, 42, "dev API, one task, fixture mode, one API key (2 req/s per-key limit, burst 10); client-side measurement, "
             "120 s window after 30 s warm-up", 11)
    ds_line = "Dataset: runtime FIXTURE (in-process LocalFixture; run.json dataset_snapshot %s); no pipeline data" % (
        ", ".join(sorted(snapshots)) or "n/a")
    svg.text(20, 58, ds_line, 11, weight="bold")
    xmax = max(levels) * 1.1 + 0.5
    # Left: throughput
    tmax = max(r["rps"] for r in good) * 1.15
    yt = nice_ticks(0, tmax)
    pl = Panel(svg, 80, 80, 360, 340, 0, xmax, 0, yt[-1])
    pl.frame("Throughput (requests/s, measured window)", "requests per second", yt)
    pl.xticks(levels, lambda v: str(int(v)), "concurrent clients")
    yy = pl.py(2.0)
    svg.line(pl.x, yy, pl.x + pl.w, yy, "#999", 1, "6,4")
    svg.text(pl.x + 4, yy + 13, "2 req/s per-key limit", 9, "start", color="#666")
    for key, color, mk, name in (("rps", COLORS[0], "circle", "all responses"), ("rps2", COLORS[2], "square", "2xx only")):
        pts = [(pl.px(r["clients"]), pl.py(r[key])) for r in good]
        svg.polyline(pts, color, 1.5)
        for r in good:
            hollow = not (r["load_status"] == "COMPLETED" and r["run_status"] == "COMPLETED")
            (svg.circle if mk == "circle" else svg.square)(pl.px(r["clients"]), pl.py(r[key]), 4, color, hollow)
            svg.text(pl.px(r["clients"]) + 6, pl.py(r[key]) - 6, "%.3f" % r[key], 9, color=color)
    legend(svg, pl.x + 10, pl.y + 18, [("all responses (mostly 429)", COLORS[0], "circle"), ("2xx (ANSWERED)", COLORS[2], "square")])
    # Right: latency
    lmax = max(r["p99"] for r in good) * 1.15
    yt2 = nice_ticks(0, lmax)
    pr = Panel(svg, 560, 80, 360, 340, 0, xmax, 0, yt2[-1])
    pr.frame("2xx latency, client side (nearest rank)", "milliseconds", yt2)
    pr.xticks(levels, lambda v: str(int(v)), "concurrent clients")
    for key, color, name in (("p50", COLORS[0], "p50"), ("p95", COLORS[4], "p95"), ("p99", COLORS[1], "p99")):
        pts = [(pr.px(r["clients"]), pr.py(r[key])) for r in good]
        svg.polyline(pts, color, 1.5)
        for r in good:
            hollow = not (r["load_status"] == "COMPLETED" and r["run_status"] == "COMPLETED")
            svg.circle(pr.px(r["clients"]), pr.py(r[key]), 4, color, hollow)
            # p50 below right, p95 left, p99 above right, so close values at one level do not overlap
            dx, dy, anc = {"p50": (6, 12, "start"), "p95": (-7, 4, "end"), "p99": (6, -6, "start")}[key]
            svg.text(pr.px(r["clients"]) + dx, pr.py(r[key]) + dy, "%.1f" % r[key], 9, anc, color=color)
    legend(svg, pr.x + 10, pr.y + 18, [("p50", COLORS[0], "circle"), ("p95", COLORS[4], "circle"), ("p99", COLORS[1], "circle")])
    svg.text(20, H - 36, "Hollow markers: a run whose load_status or run status is not COMPLETED (kept, never dropped).", 9)
    svg.text(20, H - 22, "Sources: %s/%s*/<run-id>/summary.txt and run.json (sealed raw runs; summary.txt re-derivable with "
             "load-tests/query-load.sh --summarize)." % (os.path.relpath(root, repo).replace(os.sep, "/"), prefix), 9)
    svg.text(20, H - 8, "Derived by experiments/phase-15/tools/derive_plots.py.", 9)
    base = "d-%s" % figure
    write(os.path.join(out_dir, base + ".svg"), svg.render())
    tsv = ["clients\trun_id\trun_status\tload_status\tcount\tthroughput_rps\tthroughput_2xx_rps\tstatus_2xx\tstatus_429\t"
           "rate_429\tstatus_5xx\ttransport_errors\tanswered_2xx\tlatency_2xx_p50_ms\tlatency_2xx_p95_ms\tlatency_2xx_p99_ms\t"
           "latency_2xx_max_ms"]
    for r in good:
        tsv.append("\t".join(str(v) for v in (r["clients"], r["run_id"], r["run_status"], r["load_status"], r["count"],
                                              "%.3f" % r["rps"], "%.3f" % r["rps2"], r["s2"], r["s429"], r["rate429"], r["s5"],
                                              r["trans"], r["answered"], "%.3f" % r["p50"], "%.3f" % r["p95"],
                                              "%.3f" % r["p99"], "%.3f" % r["max"])))
    write(os.path.join(out_dir, base + ".tsv"), "\n".join(tsv) + "\n")
    cap = ["Figure %s.svg: Experiment D query load, %d run(s) at levels %s." % (base, len(good), ", ".join(map(str, levels))),
           ds_line + ".",
           "Runs (raw, sealed):"]
    cap += ["- clients=%d %s (run.json status %s, load_status %s)" % (r["clients"], r["dir"], r["run_status"], r["load_status"])
            for r in good]
    cap += ["Data table: %s.tsv (values copied from summary.txt)." % base,
            "Caveats:",
            "- One API key, so the per-principal rate limit (2 req/s, burst 10; ServiceSettings defaults) caps 2xx throughput. "
            "Total throughput above 2 req/s is mostly 429 RATE_LIMITED; this measures the limiter, not service capacity.",
            "- One dev API task in fixture mode (LocalFixture, in process): no Neptune, vector, or LLM latency is included.",
            "- Client latency is measured from a Windows host over the internet (curl forked by bash workers); it includes the "
            "network path and client-side contention. ALB TargetResponseTime (metrics/ in each run) is the server-side view.",
            "- Latency percentiles are over 2xx rows only; 2xx rows per run and the number of rows at or above the p99 rank "
            "(nearest rank): %s." % ", ".join("c%d %d rows, top %d" % (r["clients"], r["s2"], r["s2"] - math.ceil(0.99 * r["s2"]) + 1)
                                               for r in good),
            "- One run per level; no repeat runs, so no confidence intervals."]
    if bad:
        cap.append("- Run directories with an unparseable summary (listed, not plotted): %s." % ", ".join(r["run_id"] for r in bad))
    write(os.path.join(out_dir, base + ".caption.txt"), "\n".join(cap) + "\n")
    return base


# ---------------------------------------------------------------------------------------------------
# Figure c: step durations and task evidence side by side
# ---------------------------------------------------------------------------------------------------

def fig_step_compare(out_dir, figure, rows, repo):
    runs = []
    for label, evidence, record_path in rows:
        rec = read_record(record_path)
        runs.append({"label": label, "evidence": evidence, "record": record_path, "rec": rec,
                     "steps": read_steps(evidence), "parts": part_indices(evidence),
                     "counters": read_job_counters(evidence)})
    step_names = []
    for r in runs:
        for s in r["steps"]:
            if s["name"] not in step_names:
                step_names.append(s["name"])
    jobs = []
    for r in runs:  # pipeline order from the COUNTERS lines first, then any job seen only in the S3 listing
        for j in list((r["counters"] or {}).keys()) + sorted((r["parts"] or {}).keys()):
            if j not in jobs:
                jobs.append(j)
    W, H = 980, 660
    svg = Svg(W, H)
    svg.text(20, 24, "Hadoop stage side by side: %s" % " vs ".join(r["label"] for r in runs), 14, weight="bold")
    svg.text(20, 42, "; ".join("%s: %s, profile %s, reducers %s" % (
        r["label"], short_run(r["rec"].get("run_id")), r["rec"].get("profile", "n/a"),
        (r["rec"].get("config_reducers", "n/a").split() or ["n/a"])[0]) for r in runs), 11)
    datasets = sorted({dataset_label(r["rec"]) for r in runs})
    svg.text(20, 58, "Dataset: %s" % (datasets[0] if len(datasets) == 1 else "MIXED: " + "; ".join(datasets)), 11, weight="bold")
    # Panel 1: step durations
    durs = {}
    for r in runs:
        for s in r["steps"]:
            if s["end"]:
                durs[(r["label"], s["name"])] = (s["end"] - s["start"]).total_seconds()
    dmax = max(list(durs.values()) + [1.0]) * 1.15
    yt = nice_ticks(0, dmax)
    p1 = Panel(svg, 80, 80, 700, 200, 0, max(len(step_names), 1), 0, yt[-1])
    p1.frame("EMR step duration (emr-list-steps.json: EndDateTime - StartDateTime)", "seconds", yt, lambda v: str(int(v)))
    nb = max(len(runs), 1)
    for gi, name in enumerate(step_names):
        gx = p1.px(gi)
        gw = p1.px(gi + 1) - gx
        bw = gw * 0.7 / nb
        for ri, r in enumerate(runs):
            v = durs.get((r["label"], name))
            x = gx + gw * 0.15 + ri * bw
            if v is None:
                svg.text(x + bw / 2, p1.py(0) - 4, "not run", 9, "middle", color="#888")
                continue
            svg.rect(x, p1.py(v), bw - 2, p1.py(0) - p1.py(v), COLORS[ri % len(COLORS)], opacity=0.8)
            svg.text(x + bw / 2, p1.py(v) - 4, "%.1f" % v, 9, "middle")
        svg.text(gx + gw / 2, p1.y + p1.h + 16, name, 10, "middle")
    legend(svg, p1.x + p1.w + 15, p1.y + 15, [(r["label"], COLORS[i % len(COLORS)], "bar") for i, r in enumerate(runs)])
    # Panel 2: launched tasks per job (framework counters in the pipeline stdout); S3 lower bound as fallback
    lbs = {}
    for r in runs:
        for j, d in (r["parts"] or {}).items():
            lbs[(r["label"], j, "r")] = (max(d["r"]) + 1) if d["r"] else 0
            lbs[(r["label"], j, "m")] = (max(d["m"]) + 1) if d["m"] else 0
    vals, src = {}, {}
    for r in runs:
        for j in jobs:
            fw = ((r["counters"] or {}).get(j) or {}).get("fw", {})
            for kind, cname in (("r", "TOTAL_LAUNCHED_REDUCES"), ("m", "TOTAL_LAUNCHED_MAPS")):
                if cname in fw:
                    vals[(r["label"], j, kind)], src[(r["label"], j, kind)] = fw[cname], "counter"
                elif (r["label"], j, kind) in lbs:
                    vals[(r["label"], j, kind)], src[(r["label"], j, kind)] = lbs[(r["label"], j, kind)], "lower-bound"
    all_counters = bool(vals) and all(v == "counter" for v in src.values())
    vmax = max(list(vals.values()) + [1]) * 1.2
    yt2 = nice_ticks(0, vmax)
    p2 = Panel(svg, 80, 340, 700, 200, 0, max(len(jobs), 1), 0, yt2[-1])
    p2.frame("Launched reduce (r) and map (m) tasks per job: JobCounter TOTAL_LAUNCHED_REDUCES / TOTAL_LAUNCHED_MAPS"
             if all_counters else "Reduce (r) and map (m) tasks per job: launched counter, or S3 LOWER BOUND where marked lb",
             "tasks", yt2, lambda v: str(int(v)))
    for gi, j in enumerate(jobs):
        gx = p2.px(gi)
        gw = p2.px(gi + 1) - gx
        bw = gw * 0.8 / (2 * nb)
        k = 0
        for ri, r in enumerate(runs):
            for kind, dash_opacity in (("r", 0.8), ("m", 0.35)):
                v = vals.get((r["label"], j, kind))
                x = gx + gw * 0.1 + k * bw
                k += 1
                if v is None:
                    continue
                svg.rect(x, p2.py(v), bw - 1, p2.py(0) - p2.py(v), COLORS[ri % len(COLORS)], opacity=dash_opacity)
                tag = "" if src[(r["label"], j, kind)] == "counter" else "lb"
                svg.text(x + bw / 2, p2.py(v) - 3, "%s%d%s" % (kind, v, tag), 8, "middle")
        svg.text(gx + gw / 2, p2.y + p2.h + 16, j, 9, "middle")
    legend(svg, p2.x + p2.w + 15, p2.y + 15, [(r["label"], COLORS[i % len(COLORS)], "bar") for i, r in enumerate(runs)]
           + [("dark: reduces (r)", "#fff", "line"), ("light: maps (m)", "#bbb", "bar")])
    svg.text(20, H - 50, "Task counts: Hadoop JobCounter TOTAL_LAUNCHED_REDUCES / TOTAL_LAUNCHED_MAPS from the framework=TreeMap(...) of each "
             "COUNTERS line in pipeline-stdout-redacted.log%s." % ("" if all_counters else "; 'lb' = S3 output-listing lower bound "
                                                                   "(highest part index + 1), used where no counter exists"), 9)
    svg.text(20, H - 36, "Launched counts include any failed or speculative attempts; the S3 lower bounds are kept in the .tsv as a "
             "cross-check.", 9)
    svg.text(20, H - 22, "Sources: <evidence>/emr-list-steps.json, pipeline-stdout-redacted.log, s3-ls-hadoop-output.txt, and the "
             "pipeline .record (profile, reducers) for each run; see the caption file.", 9)
    svg.text(20, H - 8, "Derived by experiments/phase-15/tools/derive_plots.py.", 9)
    base = "steps-%s" % figure
    write(os.path.join(out_dir, base + ".svg"), svg.render())
    tsv = ["label\trun_id\tprofile\tconfig_reducers\tkind\tname\tvalue"]
    for r in runs:
        rid = r["rec"].get("run_id", "n/a")
        for s in r["steps"]:
            tsv.append("%s\t%s\t%s\t%s\tstep_seconds\t%s\t%s" % (
                r["label"], rid, r["rec"].get("profile", "n/a"), r["rec"].get("config_reducers", "n/a"), s["name"],
                "%.1f" % (s["end"] - s["start"]).total_seconds() if s["end"] else "n/a"))
        pre = "%s\t%s\t%s\t%s" % (r["label"], rid, r["rec"].get("profile", "n/a"), r["rec"].get("config_reducers", "n/a"))
        for j in sorted((r["parts"] or {}).keys()):
            for kind in ("r", "m"):
                tsv.append("%s\t%s\t%s\t%d" % (
                    pre, "reduce_lower_bound" if kind == "r" else "mapside_files_lower_bound", j, lbs[(r["label"], j, kind)]))
        for j, c in (r["counters"] or {}).items():
            tsv.append("%s\tjob_ok\t%s\t%s" % (pre, j, c["ok"]))
            for cname, kind in (("TOTAL_LAUNCHED_REDUCES", "launched_reduces"), ("TOTAL_LAUNCHED_MAPS", "launched_maps"),
                                ("REDUCE_SHUFFLE_BYTES", "reduce_shuffle_bytes")):
                if cname in c["fw"]:
                    tsv.append("%s\t%s\t%s\t%d" % (pre, kind, j, c["fw"][cname]))
            for cname in sorted(c["app"]):
                if c["app"][cname] != 0:
                    tsv.append("%s\tapp_counter\t%s:%s\t%d" % (pre, j, cname, c["app"][cname]))
    write(os.path.join(out_dir, base + ".tsv"), "\n".join(tsv) + "\n")
    cap = ["Figure %s.svg: Hadoop stage step durations and per-job task evidence, %s." % (base, " vs ".join(r["label"] for r in runs)),
           "Runs:"]
    for r in runs:
        cap.append("- %s: pipeline run %s, status %s, profile %s, input set %s, snapshot %s, %s; window %s to %s; sources %s/"
                   "{emr-list-steps.json, pipeline-stdout-redacted.log, s3-ls-hadoop-output.txt} and %s." % (
                       r["label"], r["rec"].get("run_id", "n/a"), r["rec"].get("status", "n/a"), r["rec"].get("profile", "n/a"),
                       r["rec"].get("input_set", "n/a"), r["rec"].get("snapshot", "n/a"),
                       "config_reducers " + r["rec"].get("config_reducers", "n/a"),
                       r["rec"].get("started_utc", "n/a"), r["rec"].get("ended_utc", "n/a"),
                       os.path.relpath(r["evidence"], repo).replace(os.sep, "/"),
                       os.path.relpath(r["record"], repo).replace(os.sep, "/")))
        if r["counters"] is None:
            cap.append("  (no COUNTERS lines in pipeline-stdout-redacted.log for %s: its task bars are S3 lower bounds, marked lb)"
                       % r["label"])
        if r["parts"] is None:
            cap.append("  (no s3-ls-hadoop-output.txt for %s: no lower-bound cross-check rows for it)" % r["label"])
    cap += ["Dataset: %s." % ("; ".join("%s: %s" % (r["label"], dataset_label(r["rec"])) for r in runs)),
            "Data table: %s.tsv (step seconds; launched reduces and maps, reduce shuffle bytes, job ok flag, and non-zero "
            "application counters per job from the pipeline stdout; S3 lower bounds as a cross-check)." % base,
            "Caveats:",
            "- Task counts are the Hadoop JobCounter TOTAL_LAUNCHED_REDUCES and TOTAL_LAUNCHED_MAPS that the pipeline prints in "
            "the framework=TreeMap(...) of each COUNTERS line (pipeline-stdout-redacted.log). Launched counts include failed, "
            "killed, and speculative attempts, so they can exceed the configured reducers."
            + ("" if all_counters else " Where a run has no counter, the bar is the S3 output-listing LOWER BOUND (marked lb)."),
            "- Correction (2026-11-28): earlier versions of this figure said launched-task counters were not captured in any "
            "evidence and plotted only S3 lower bounds. That was wrong: the counters were in every pipeline-stdout-redacted.log.",
            "- The S3 lower bound (highest part-r index + 1; part-m for map-side reject files) stays in the .tsv as a cross-check. "
            "Jobs with lazily written named outputs show fewer part files than launched reducers.",
            "- Step duration includes YARN queueing and any scaling during the step.",
            "- burst-cooldown, where present, is the burst profile's fixed sleep step (to observe scale-in), not work.",
            "- One run per configuration; no repeats, so no spread is shown."]
    cap += figure_caveats(out_dir, base)
    write(os.path.join(out_dir, base + ".caption.txt"), "\n".join(cap) + "\n")
    return base


# ---------------------------------------------------------------------------------------------------

def main(argv):
    out_dir = None
    registry = None
    i = 0
    while i < len(argv):
        if argv[i] in ("--out", "--inputs") and i + 1 < len(argv):
            if argv[i] == "--out":
                out_dir = argv[i + 1]
            else:
                registry = argv[i + 1]
            i += 2
        else:
            raise SystemExit("usage: derive_plots.py [--out DIR] [--inputs FILE]  (defaults: plots/ and plots/inputs.tsv)")
    repo = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
    plots = os.path.join(repo, "experiments", "phase-15", "plots")
    out_dir = os.path.abspath(out_dir) if out_dir else plots
    os.makedirs(out_dir, exist_ok=True)
    registry = os.path.abspath(registry) if registry else os.path.join(plots, "inputs.tsv")
    global CAVEATS_DIR
    CAVEATS_DIR = os.path.join(plots, "caveats")
    groups = {}
    made = []
    with open(registry, encoding="utf-8") as f:
        for n, line in enumerate(f, 1):
            line = line.rstrip("\r\n")
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            cols = line.split("\t")
            if len(cols) != 5:
                raise SystemExit("inputs.tsv line %d: expected 5 tab-separated columns, got %d" % (n, len(cols)))
            kind, figure, label, p1, p2 = cols
            if not re.match(r"^[a-z0-9][a-z0-9-]{0,60}$", figure):
                raise SystemExit("inputs.tsv line %d: figure name must be [a-z0-9-]" % n)
            a1 = os.path.join(repo, p1)
            a2 = os.path.join(repo, p2)
            if kind == "b_timeline":
                made.append(fig_b_timeline(out_dir, figure, label, a1, a2, repo))
            elif kind == "d_levels":
                made.append(fig_d_levels(out_dir, figure, label, a1, p2, repo))
            elif kind == "step_compare":
                groups.setdefault(figure, []).append((label, a1, a2))
            else:
                raise SystemExit("inputs.tsv line %d: unknown kind %s" % (n, kind))
    for figure in sorted(groups):
        made.append(fig_step_compare(out_dir, figure, groups[figure], repo))
    for m in made:
        print("[derive-plots] WROTE %s.svg %s.tsv %s.caption.txt" % (m, m, m))


if __name__ == "__main__":
    main(sys.argv[1:])

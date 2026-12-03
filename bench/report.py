#!/usr/bin/env python3
"""Aggregate raw benchmark output into results/<tag>/summary.json and a Markdown table.

    bench/report.py <tag>

Reads results/raw/<tag>/{throughput,rate,coldstart}/. For every stack and endpoint it
takes the median of the runs, and joins each run with the app host's cgroup samples
taken between that run's begin/end marks: CPU cores used and peak memory.
"""
import json
import statistics
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STACK_ORDER = ["rust", "go", "php-octane", "php-frankenphp", "php-fpm"]
ENDPOINT_ORDER = ["hello", "post", "list", "vote", "page"]
MiB = 1024 * 1024


def parse_samples(path):
    """Return (samples, marks): samples as (t, mem, anon, cpu_usec), marks as {label: t}."""
    samples, marks = [], {}
    if not path.exists():
        return samples, marks
    for line in path.read_text().splitlines():
        parts = line.split()
        if not parts:
            continue
        if parts[0] == "MARK":
            marks[" ".join(parts[2:])] = float(parts[1])
        elif len(parts) == 4:
            t, mem, anon, cpu = parts
            samples.append((float(t), int(mem), int(anon), int(cpu)))
    return samples, marks


def window(samples, start, end):
    return [s for s in samples if start <= s[0] <= end]


def cpu_cores(rows):
    if len(rows) < 2:
        return None
    (t0, *_, c0), (t1, *_, c1) = rows[0], rows[-1]
    return (c1 - c0) / 1e6 / (t1 - t0) if t1 > t0 else None


def summarize_run(path, samples, marks, endpoint, run):
    d = json.loads(path.read_text())
    s, p = d["summary"], d["latencyPercentiles"]
    codes = d.get("statusCodeDistribution", {})
    errors = {k: v for k, v in d.get("errorDistribution", {}).items() if k != "aborted due to deadline"}
    out = {
        "rps": s["requestsPerSec"],
        "p50_ms": p["p50"] * 1000,
        "p90_ms": p["p90"] * 1000,
        "p99_ms": p["p99"] * 1000,
        "p999_ms": p.get("p99.9", p["p99"]) * 1000,
        "requests": sum(codes.values()),
        "non_2xx": sum(v for k, v in codes.items() if not k.startswith("2")),
        "errors": sum(errors.values()),
        "bytes_per_request": s.get("sizePerRequest"),
    }
    begin, end = marks.get(f"begin {endpoint} {run}"), marks.get(f"end {endpoint} {run}")
    if begin and end:
        rows = window(samples, begin, end)
        if rows:
            out["cpu_cores"] = cpu_cores(rows)
            out["mem_peak_mib"] = max(r[1] for r in rows) / MiB
            if out["cpu_cores"]:
                out["rps_per_core"] = out["rps"] / out["cpu_cores"]
    return out


def median_of(runs, key):
    vals = [r[key] for r in runs if r.get(key) is not None]
    return statistics.median(vals) if vals else None


def load_mode(tag, mode):
    base = ROOT / "results" / "raw" / tag / mode
    result = {}
    if not base.exists():
        return result
    for stack in STACK_ORDER:
        samples, marks = parse_samples(base / f"{stack}.samples.log")
        stack_out = {}
        idle = window(samples, marks.get("idle-begin", 0), marks.get("idle-end", 0))
        if idle:
            stack_out["_idle_mem_mib"] = statistics.median(r[1] for r in idle) / MiB
        loaded = window(samples, marks.get("loaded-idle-begin", 0), marks.get("loaded-idle-end", 0))
        if loaded:
            stack_out["_after_load_mem_mib"] = statistics.median(r[1] for r in loaded) / MiB
        for endpoint in ENDPOINT_ORDER:
            files = sorted(base.glob(f"{stack}.{endpoint}.*.json"))
            if not files:
                continue
            runs = [summarize_run(f, samples, marks, endpoint, f.stem.split(".")[-1]) for f in files]
            keys = runs[0].keys() | {k for r in runs for k in r}
            stack_out[endpoint] = {k: median_of(runs, k) for k in sorted(keys)}
            stack_out[endpoint]["runs"] = len(runs)
            stack_out[endpoint]["rps_runs"] = [round(r["rps"], 1) for r in runs]
        if stack_out:
            result[stack] = stack_out
    return result


def load_coldstart(tag):
    base = ROOT / "results" / "raw" / tag / "coldstart"
    out = {}
    for stack in STACK_ORDER:
        f = base / f"{stack}.coldstart.txt"
        if f.exists():
            ms = [int(x) for x in f.read_text().split() if x.strip().isdigit()]
            if ms:
                out[stack] = {"median_ms": statistics.median(ms), "min_ms": min(ms), "max_ms": max(ms), "runs": len(ms)}
    return out


def fmt(v, digits=0):
    if v is None:
        return "–"
    return f"{v:,.{digits}f}"


def markdown(summary):
    lines = []
    tp = summary.get("throughput", {})
    if tp:
        lines += ["## Throughput (closed loop, median of runs)", "",
                  "| Endpoint | Stack | req/s | p50 ms | p99 ms | CPU cores | req/s per core | peak MiB |",
                  "|---|---|---:|---:|---:|---:|---:|---:|"]
        for ep in ENDPOINT_ORDER:
            for stack in STACK_ORDER:
                r = tp.get(stack, {}).get(ep)
                if r:
                    lines.append(f"| {ep} | {stack} | {fmt(r['rps'])} | {fmt(r['p50_ms'], 2)} | {fmt(r['p99_ms'], 2)} "
                                 f"| {fmt(r.get('cpu_cores'), 2)} | {fmt(r.get('rps_per_core'))} | {fmt(r.get('mem_peak_mib'))} |")
        lines += ["", "| Stack | idle MiB | after load MiB |", "|---|---:|---:|"]
        for stack in STACK_ORDER:
            r = tp.get(stack)
            if r:
                lines.append(f"| {stack} | {fmt(r.get('_idle_mem_mib'))} | {fmt(r.get('_after_load_mem_mib'))} |")
    rate = summary.get("rate", {})
    if rate:
        lines += ["", "## Fixed rate (latency-corrected)", "",
                  "| Endpoint | Stack | target req/s | achieved | p50 ms | p99 ms | p99.9 ms | CPU cores | peak MiB |",
                  "|---|---|---:|---:|---:|---:|---:|---:|---:|"]
        rates = summary.get("rates", {})
        for ep in ENDPOINT_ORDER:
            for stack in STACK_ORDER:
                r = rate.get(stack, {}).get(ep)
                if r:
                    lines.append(f"| {ep} | {stack} | {rates.get(ep, '–')} | {fmt(r['rps'])} | {fmt(r['p50_ms'], 2)} "
                                 f"| {fmt(r['p99_ms'], 2)} | {fmt(r['p999_ms'], 2)} | {fmt(r.get('cpu_cores'), 2)} "
                                 f"| {fmt(r.get('mem_peak_mib'))} |")
    cold = summary.get("coldstart", {})
    if cold:
        lines += ["", "## Cold start (docker start → first DB-backed 200)", "",
                  "| Stack | median ms | min | max | runs |", "|---|---:|---:|---:|---:|"]
        for stack in STACK_ORDER:
            r = cold.get(stack)
            if r:
                lines.append(f"| {stack} | {fmt(r['median_ms'])} | {r['min_ms']} | {r['max_ms']} | {r['runs']} |")
    return "\n".join(lines) + "\n"


def main():
    tag = sys.argv[1] if len(sys.argv) > 1 else "default"
    summary = {"tag": tag, "throughput": load_mode(tag, "throughput"), "rate": load_mode(tag, "rate"),
               "coldstart": load_coldstart(tag)}
    rates_file = ROOT / "bench" / "rates.env"
    if rates_file.exists():
        summary["rates"] = {
            line.split("=")[0].removeprefix("RATE_"): int(line.split("=")[1])
            for line in rates_file.read_text().splitlines()
            if line.startswith("RATE_")
        }
    out = ROOT / "results" / tag
    out.mkdir(parents=True, exist_ok=True)
    (out / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    (out / "summary.md").write_text(markdown(summary))
    print(markdown(summary))


if __name__ == "__main__":
    main()

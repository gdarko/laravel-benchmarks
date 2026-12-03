#!/usr/bin/env python3
"""Print a one-line digest of an oha JSON result."""
import json
import sys

d = json.load(open(sys.argv[1]))
s, p = d["summary"], d["latencyPercentiles"]
codes = d.get("statusCodeDistribution", {})
errors = sum(d.get("errorDistribution", {}).values())
non2xx = sum(v for k, v in codes.items() if not k.startswith("2"))
print(
    f"{s['requestsPerSec']:>9.0f} req/s  p50 {p['p50'] * 1000:7.2f} ms  p99 {p['p99'] * 1000:7.2f} ms"
    f"  ok {s['successRate'] * 100:.2f}%  non-2xx {non2xx}  errors {errors}"
)

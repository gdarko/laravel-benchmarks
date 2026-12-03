#!/usr/bin/env bash
# Delete everything infra/hetzner/up.sh created.
set -euo pipefail
for s in $(hcloud server list -l purpose=lrb-bench -o noheader -o columns=name); do hcloud server delete "$s"; done
hcloud firewall delete lrb-bench 2>/dev/null || true
hcloud network delete lrb-bench 2>/dev/null || true

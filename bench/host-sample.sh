#!/bin/sh
# Runs on the app host. Prints one line per sample for the running app container:
#   <epoch> <memory bytes, docker-style: current - inactive_file> <anon bytes> <cpu usec>
# Read straight from cgroup v2 so CPU time is exact and sampling costs nothing measurable.
id=$(docker ps -q --no-trunc --filter label=lrb.role=app | head -1)
[ -n "$id" ] || exit 0
cg=/sys/fs/cgroup/system.slice/docker-$id.scope
[ -d "$cg" ] || cg=/sys/fs/cgroup/docker/$id
[ -d "$cg" ] || exit 0
cur=$(cat "$cg/memory.current")
inactive=$(awk '$1=="inactive_file"{print $2}' "$cg/memory.stat")
anon=$(awk '$1=="anon"{print $2}' "$cg/memory.stat")
cpu=$(awk '$1=="usage_usec"{print $2}' "$cg/cpu.stat")
echo "$(date +%s.%N) $((cur - inactive)) $anon $cpu"

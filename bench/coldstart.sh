#!/usr/bin/env bash
# Runs on the app host: time from `docker start` to the first successful database-backed
# response, N times. Prints one millisecond value per line.
#   coldstart.sh "<compose command>" <stack> <n>
set -euo pipefail
compose=$1 stack=$2 n=${3:-10}
for _ in $(seq 1 "$n"); do
    $compose --profile "$stack" create "$stack" >/dev/null 2>&1
    id=$(docker ps -aq --filter label=lrb.role=app | head -1)
    t0=$(date +%s%N)
    docker start "$id" >/dev/null
    until curl -fs -o /dev/null -H 'Host: app' http://127.0.0.1:8000/api/posts/1; do sleep 0.002; done
    t1=$(date +%s%N)
    echo $(( (t1 - t0) / 1000000 ))
    $compose --profile "$stack" rm -sf "$stack" >/dev/null 2>&1
    sleep 1
done

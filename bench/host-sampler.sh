#!/bin/sh
# Runs on the app host: samples the app container twice a second into the given log.
log=$1
dir=$(dirname "$0")
while :; do
    "$dir/host-sample.sh" >> "$log"
    sleep 0.5
done

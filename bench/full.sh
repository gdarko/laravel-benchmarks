#!/usr/bin/env bash
# The published run: stock defaults and tuned settings, throughput then fixed rate, then cold start.
set -euo pipefail
cd "$(dirname "$0")/.."
export DURATION=${DURATION:-30} WARMUP=${WARMUP:-10} RUNS=${RUNS:-3}

# 1. Stock: framework and server defaults, nothing tuned.
TAG=stock bench/run.sh throughput
TAG=stock bench/run.sh rate
TAG=stock bench/run.sh coldstart

# 2. Tuned: the best setting the sweep found for each stack (see results/raw/sweep).
TAG=tuned FPM_CHILDREN=16 DB_PERSISTENT=1 PHP_JIT=tracing bench/run.sh throughput php-fpm
TAG=tuned FRANKENPHP_THREADS=${TUNED_FRANKENPHP_THREADS:-16} DB_PERSISTENT=1 PHP_JIT=tracing bench/run.sh throughput php-frankenphp
TAG=tuned OCTANE_WORKERS=16 PHP_JIT=tracing bench/run.sh throughput php-octane
TAG=tuned RUST_DB_MAX_CONNECTIONS=${TUNED_RUST_POOL:-64} bench/run.sh throughput rust
TAG=tuned GO_DB_MAX_CONNECTIONS=${TUNED_GO_POOL:-64} bench/run.sh throughput go

python3 bench/report.py stock
python3 bench/report.py tuned

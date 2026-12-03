#!/usr/bin/env bash
# Benchmark driver. Runs on your machine and drives the app and load hosts over SSH.
#
#   bench/run.sh throughput [stack...]   closed-loop max throughput, RUNS x DURATION per endpoint
#   bench/run.sh rate [stack...]         fixed request rate (bench/rates.env), latency + CPU + memory
#   bench/run.sh coldstart [stack...]    docker start -> first database-backed response
#
# Hosts come from .env.hosts (see .env.hosts.example). LOCAL=1 runs everything on this
# machine against compose.local.yaml, which is only good for checking the harness works.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f .env.hosts ] && . ./.env.hosts

MODE=${1:?mode: throughput | rate | coldstart}; shift || true
STACKS=("$@"); [ ${#STACKS[@]} -gt 0 ] || STACKS=(rust go php-octane php-frankenphp php-fpm)
ENDPOINTS=(${ENDPOINTS:-hello post list vote page})

LOCAL=${LOCAL:-0}
CONC=${CONC:-64}
DURATION=${DURATION:-30}
WARMUP=${WARMUP:-10}
RUNS=${RUNS:-3}
COLD_RUNS=${COLD_RUNS:-10}
TAG=${TAG:-default}
OUT=results/raw/$TAG/$MODE
OHA_IMAGE=${OHA_IMAGE:-ghcr.io/hatoo/oha:latest}
REMOTE_DIR=/opt/lrb
SSH="ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ControlMaster=auto -o ControlPath=/tmp/lrb-%r@%h -o ControlPersist=120"

# Tuning knobs forwarded to compose on the app host.
KNOBS="FPM_CHILDREN=${FPM_CHILDREN:-} OCTANE_WORKERS=${OCTANE_WORKERS:-auto} OCTANE_MAX_REQUESTS=${OCTANE_MAX_REQUESTS:-500} RUST_DB_MAX_CONNECTIONS=${RUST_DB_MAX_CONNECTIONS:-10} GO_DB_MAX_CONNECTIONS=${GO_DB_MAX_CONNECTIONS:-10} DB_PERSISTENT=${DB_PERSISTENT:-} PHP_JIT=${PHP_JIT:-} FRANKENPHP_THREADS=${FRANKENPHP_THREADS:-}"

if [ "$LOCAL" = 1 ]; then
    COMPOSE="env $KNOBS docker compose -f compose.yaml -f compose.db.yaml -f compose.local.yaml"
    LOAD_NET="--network lrb_default"
    on_app()  { bash -c "$1"; }
    on_load() { bash -c "$1"; }
else
    : "${APP_SSH:?}" "${LOAD_SSH:?}" "${APP_IP:?}" "${DB_IP:?}"
    COMPOSE="env DB_IP=$DB_IP $KNOBS docker compose -f compose.yaml -f compose.remote.yaml"
    LOAD_NET="--network host --add-host app:$APP_IP --ulimit nofile=65535:65535"
    on_app()  { $SSH "$APP_SSH" "cd $REMOTE_DIR && $1"; }
    on_load() { $SSH "$LOAD_SSH" "$1"; }
fi

BASE=http://app:8000
target() {
    case $1 in
        hello) echo "$BASE/api/hello" ;;
        post)  echo "--rand-regex-url '$BASE/api/posts/[1-9][0-9]{0,3}'" ;;
        list)  echo "$BASE/api/posts" ;;
        vote)  echo "-m POST --rand-regex-url '$BASE/api/posts/[1-9][0-9]{0,3}/vote'" ;;
        page)  echo "$BASE/posts" ;;
        *) echo "unknown endpoint $1" >&2; exit 1 ;;
    esac
}

oha() { # oha <extra args> <endpoint>  -> JSON on stdout
    on_load "docker run --rm $LOAD_NET $OHA_IMAGE --no-tui --output-format json --disable-compression -w -c $CONC $1 $(target "$2")"
}

start_stack() {
    on_app "$COMPOSE --profile $1 up -d $1 >/dev/null 2>&1"
    on_app "for i in \$(seq 1 600); do curl -fs -o /dev/null -H 'Host: app' http://127.0.0.1:8000/api/posts/1 && exit 0; sleep 0.1; done; echo 'stack did not come up' >&2; exit 1"
}
stop_stack() { on_app "$COMPOSE --profile $1 rm -sf $1 >/dev/null 2>&1"; }

LOG=/tmp/lrb-samples.log
sampler_start() { on_app ": > $LOG; nohup sh bench/host-sampler.sh $LOG >/dev/null 2>&1 & echo \$! > /tmp/lrb-sampler.pid"; }
sampler_stop()  { on_app "kill \$(cat /tmp/lrb-sampler.pid) 2>/dev/null; cat $LOG" > "$1"; }
mark() { on_app "echo \"MARK \$(date +%s.%N) $*\" >> $LOG"; }

mkdir -p "$OUT"
echo "mode=$MODE tag=$TAG stacks=${STACKS[*]} endpoints=${ENDPOINTS[*]} conc=$CONC duration=${DURATION}s runs=$RUNS knobs: $KNOBS"

for stack in "${STACKS[@]}"; do
    stop_stack "$stack" || true
    case $MODE in
    coldstart)
        on_app "bash bench/coldstart.sh '$COMPOSE' $stack $COLD_RUNS" | tee "$OUT/$stack.coldstart.txt"
        ;;
    throughput|rate)
        [ "$MODE" = rate ] && . bench/rates.env
        start_stack "$stack"
        sampler_start
        sleep 2; mark idle-begin; sleep 8; mark idle-end
        for ep in "${ENDPOINTS[@]}"; do
            if [ "$MODE" = rate ]; then
                rate_var=RATE_$ep; rate=${!rate_var}
                extra="-q $rate --latency-correction"; runs=1
            else
                extra=""; runs=$RUNS
            fi
            oha "-z ${WARMUP}s $extra" "$ep" > /dev/null
            sleep 2
            for run in $(seq 1 "$runs"); do
                mark "begin $ep $run"
                oha "-z ${DURATION}s $extra" "$ep" > "$OUT/$stack.$ep.$run.json"
                mark "end $ep $run"
                printf '%-11s %-6s run %s  ' "$stack" "$ep" "$run"
                python3 bench/oneline.py "$OUT/$stack.$ep.$run.json"
                sleep 3
            done
        done
        mark loaded-idle-begin; sleep 5; mark loaded-idle-end
        sampler_stop "$OUT/$stack.samples.log"
        stop_stack "$stack"
        ;;
    *) echo "unknown mode $MODE" >&2; exit 1 ;;
    esac
done

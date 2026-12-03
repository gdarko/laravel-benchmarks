#!/usr/bin/env bash
# Provision the three hosts, copy the project to the app and database hosts, build the images,
# start Postgres, run each framework's own migrations, and load the shared fixture data.
# Works with any provider: it only needs SSH to three Ubuntu or Debian hosts (.env.hosts).
set -euo pipefail
cd "$(dirname "$0")/.."
. ./.env.hosts
SSH="ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new"
R=/opt/lrb
COMPOSE="env DB_IP=$DB_IP docker compose -f compose.yaml -f compose.remote.yaml"

for h in "$APP_SSH" "$DB_SSH" "$LOAD_SSH"; do
    $SSH "$h" 'bash -s' < bench/provision.sh
done
for h in "$APP_SSH" "$DB_SSH"; do
    rsync -az --delete -e "$SSH" \
        --exclude target --exclude vendor --exclude node_modules --exclude results \
        --exclude .tools --exclude .git --exclude .env.hosts ./ "$h:$R/"
done

$SSH "$LOAD_SSH" 'docker pull -q ghcr.io/hatoo/oha:latest'
$SSH "$DB_SSH" "cd $R && DB_IP=$DB_IP docker compose -f compose.db.yaml -f compose.db.remote.yaml up -d && until docker exec lrb-db pg_isready -U bench -q; do sleep 1; done"
$SSH "$APP_SSH" "cd $R && $COMPOSE --profile rust --profile go --profile php-fpm --profile php-frankenphp --profile php-octane build -q"

sleep 3
$SSH "$APP_SSH" "cd $R && $COMPOSE --profile rust run --rm -T rust ./bench-rust migrate --force"
$SSH "$APP_SSH" "cd $R && $COMPOSE --profile go run --rm -T go ./bench-go migrate --force"
$SSH "$APP_SSH" "cd $R && $COMPOSE --profile php-fpm run --rm -T php-fpm php artisan migrate --force"
for d in bench_rust bench_go bench_php; do
    $SSH "$DB_SSH" "docker exec -i lrb-db psql -U bench -d $d -q" < bench/seed.sql
done
$SSH "$APP_SSH" 'docker image ls --format "{{.Repository}} {{.Size}}" | grep lrb-'

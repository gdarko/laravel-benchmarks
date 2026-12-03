#!/usr/bin/env bash
# One way to get the three hosts: Hetzner Cloud through the hcloud CLI. Any provider works;
# the harness only needs SSH access and the addresses in .env.hosts.
#   SSH_KEY=<hcloud ssh key name or id> infra/hetzner/up.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
: "${SSH_KEY:?set SSH_KEY to the name or id of your key in hcloud}"
LOCATION=${LOCATION:-fsn1}
APP_TYPE=${APP_TYPE:-ccx23} DB_TYPE=${DB_TYPE:-ccx23} LOAD_TYPE=${LOAD_TYPE:-cpx62}
IMAGE=${IMAGE:-ubuntu-24.04}
LABEL=purpose=lrb-bench

hcloud network describe lrb-bench >/dev/null 2>&1 || {
    hcloud network create --name lrb-bench --ip-range 10.77.0.0/16 --label $LABEL
    hcloud network add-subnet lrb-bench --type cloud --network-zone eu-central --ip-range 10.77.0.0/24
}
hcloud firewall describe lrb-bench >/dev/null 2>&1 || {
    printf '%s' '[{"direction":"in","protocol":"tcp","port":"22","source_ips":["0.0.0.0/0","::/0"]}]' > /tmp/lrb-fw.json
    hcloud firewall create --name lrb-bench --rules-file /tmp/lrb-fw.json --label $LABEL
}
create() { # name type private-ip
    hcloud server describe "$1" >/dev/null 2>&1 && return
    hcloud server create --name "$1" --type "$2" --image "$IMAGE" --location "$LOCATION" \
        --ssh-key "$SSH_KEY" --firewall lrb-bench --label $LABEL >/dev/null
    hcloud server attach-to-network "$1" --network lrb-bench --ip "$3" >/dev/null
}
create lrb-app "$APP_TYPE" 10.77.0.2
create lrb-db "$DB_TYPE" 10.77.0.3
create lrb-load "$LOAD_TYPE" 10.77.0.4

ip() { hcloud server ip "$1"; }
# Cloud IPs get reused: forget host keys left over from earlier servers at these addresses.
for s in lrb-app lrb-db lrb-load; do ssh-keygen -R "$(ip "$s")" >/dev/null 2>&1 || true; done
cat > .env.hosts <<HOSTS
APP_SSH=root@$(ip lrb-app)
DB_SSH=root@$(ip lrb-db)
LOAD_SSH=root@$(ip lrb-load)
APP_IP=10.77.0.2
DB_IP=10.77.0.3
HOSTS
cat .env.hosts
echo "Wait for SSH to come up, then run bench/deploy.sh"

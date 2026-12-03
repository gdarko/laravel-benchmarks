#!/usr/bin/env bash
# Prepare a fresh Ubuntu (22.04+) or Debian (12+) host for the benchmark. Runs on the host
# itself (deploy.sh pipes it over SSH), as root or as a user with passwordless sudo.
# Idempotent: safe to run again.
set -euo pipefail
SUDO=""; [ "$(id -u)" -eq 0 ] || SUDO="sudo"

. /etc/os-release
case "$ID" in ubuntu|debian) ;; *) echo "unsupported distribution: $ID (need Ubuntu or Debian)" >&2; exit 1 ;; esac

if ! docker compose version >/dev/null 2>&1; then
    # Docker's own apt repository, so every provider ends up on the same engine and compose.
    $SUDO apt-get update -q
    $SUDO apt-get install -y -q ca-certificates curl gnupg
    $SUDO install -m 0755 -d /etc/apt/keyrings
    $SUDO curl -fsSL "https://download.docker.com/linux/$ID/gpg" -o /etc/apt/keyrings/docker.asc
    $SUDO chmod a+r /etc/apt/keyrings/docker.asc
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/$ID $VERSION_CODENAME stable" \
        | $SUDO tee /etc/apt/sources.list.d/docker.list >/dev/null
    $SUDO apt-get update -q
    $SUDO apt-get install -y -q docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
$SUDO apt-get install -y -q rsync python3 >/dev/null
$SUDO systemctl enable --now docker >/dev/null 2>&1 || true
[ "$(id -u)" -eq 0 ] || $SUDO usermod -aG docker "$(id -un)"

# The harness samples the app container from cgroup v2.
[ -f /sys/fs/cgroup/cgroup.controllers ] || { echo "cgroup v2 is required" >&2; exit 1; }

# Room for tens of thousands of connections on every host.
$SUDO tee /etc/sysctl.d/90-lrb-bench.conf >/dev/null <<'SYSCTL'
net.core.somaxconn = 65535
net.ipv4.tcp_max_syn_backlog = 65535
net.ipv4.ip_local_port_range = 1024 65535
net.ipv4.tcp_tw_reuse = 1
SYSCTL
$SUDO sysctl -q --system

$SUDO mkdir -p /opt/lrb
$SUDO chown "$(id -un)" /opt/lrb
echo "$(hostname): $(nproc) vCPU, $(free -g | awk '/Mem/{print $2}') GB, docker $(docker --version | awk '{print $3}' | tr -d ,)"

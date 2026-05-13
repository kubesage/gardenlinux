#!/usr/bin/env bash
# RareCloud BMC self-bootstrap.
#
# Runs ONCE after K3s is up. Creates BMC user slot 3 = `metaloperator` with
# random password; writes credentials to /var/lib/rancher/bmc-self-creds.env;
# labels this node `rarecloud.io/bmc-creds=pending` so the existing Flux Job
# (flux/overlays/ro-buc/bmc-creds-picker-job.yaml from Plan 05-04.1) materializes
# the Secret in metal-operator-system/bmc-<host>-credentials.
#
# Verbatim port of Plan 05-04.1 cloud-init template § "BMC self-bootstrap" (lines
# 125-156). See .planning/phases/05-ha-cutover/05-04.1-revert-bmc-creds-and-add-
# cloud-init-template-SUMMARY.md for the trap-by-trap reasoning.
set -Eeuo pipefail

# Wait for /dev/ipmi0 (modprobe may lag on first boot)
for i in $(seq 1 30); do
  [ -e /dev/ipmi0 ] && break
  sleep 2
done
if [ ! -e /dev/ipmi0 ]; then
  echo "[bmc-self-bootstrap] FATAL: /dev/ipmi0 not present" >&2
  exit 1
fi

# Generate a 24-hex-char password (96 bits entropy)
PASS=$(openssl rand -hex 24)

# Create + enable + privilege user slot 3 (Supermicro: slots 1+2 reserved)
ipmitool user set name 3 metaloperator
ipmitool user set password 3 "$PASS"
ipmitool user enable 3
ipmitool user priv 3 4 1
ipmitool channel setaccess 1 3 callin=on ipmi=on link=on privilege=4

# Write env file (root-only, hostPath-readable by picker Job)
mkdir -p /var/lib/rancher
umask 077
cat > /var/lib/rancher/bmc-self-creds.env <<ENV
BMC_USERNAME=metaloperator
BMC_PASSWORD=$PASS
ENV
chmod 600 /var/lib/rancher/bmc-self-creds.env
echo "[bmc-self-bootstrap] wrote /var/lib/rancher/bmc-self-creds.env (mode 600)"

# Wait for K3s API + this node to be Ready (up to 5 minutes)
for i in $(seq 1 60); do
  KUBECONFIG=/etc/rancher/k3s/k3s.yaml /usr/local/bin/kubectl \
    get node "$(hostname)" >/dev/null 2>&1 && break
  sleep 5
done

KUBECONFIG=/etc/rancher/k3s/k3s.yaml /usr/local/bin/kubectl \
  label node "$(hostname)" rarecloud.io/bmc-creds=pending --overwrite

echo "[bmc-self-bootstrap] labeled node $(hostname) rarecloud.io/bmc-creds=pending"

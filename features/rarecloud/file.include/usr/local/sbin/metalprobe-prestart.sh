#!/usr/bin/env bash
# /usr/local/sbin/metalprobe-prestart.sh
#
# Phase 5 Plan 05-06 Path IV (PIV-04): writes /etc/metal-operator/probe.env
# with DMI system-uuid + registry URL for metalprobe.service.
#
# Runs ONLY on the default-image discovery boot (per-Server JOIN Ignition
# does NOT write probe.env, so the gating ConditionPathExists in
# metalprobe.service ensures the unit no-ops on subsequent boots).

set -Eeuo pipefail

UUID="$(dmidecode -s system-uuid | tr 'A-Z' 'a-z' | tr -d '[:space:]')"
if [ -z "$UUID" ] || [ "$UUID" = "notset" ] || [ "$UUID" = "notspecified" ]; then
  echo "FATAL: DMI system-uuid empty or unset" >&2
  exit 1
fi

REGISTRY_URL="${REGISTRY_URL:-http://37.120.140.206:30085/register}"

mkdir -p /etc/metal-operator
cat > /etc/metal-operator/probe.env <<EOF
REGISTRY_URL=${REGISTRY_URL}
SERVER_UUID=${UUID}
EOF
chmod 0644 /etc/metal-operator/probe.env

echo "Wrote /etc/metal-operator/probe.env (UUID=$UUID, URL=$REGISTRY_URL)"

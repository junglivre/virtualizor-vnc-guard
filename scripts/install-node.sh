#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

install -m 0755 "${PROJECT_DIR}/bin/virtualizor-vnc-guard" /usr/local/sbin/virtualizor-vnc-guard
install -m 0644 "${PROJECT_DIR}/systemd/virtualizor-vnc-guard.service" /etc/systemd/system/virtualizor-vnc-guard.service

systemctl daemon-reload
systemctl enable --now virtualizor-vnc-guard.service
systemctl restart virtualizor-vnc-guard.service

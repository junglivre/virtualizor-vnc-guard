#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

install -m 0755 "${PROJECT_DIR}/bin/virtualizor-vnc-export" /usr/local/sbin/virtualizor-vnc-export
install -m 0755 "${PROJECT_DIR}/bin/virtualizor-vnc-guard" /usr/local/sbin/virtualizor-vnc-guard
install -m 0644 "${PROJECT_DIR}/systemd/virtualizor-vnc-export.service" /etc/systemd/system/virtualizor-vnc-export.service
install -m 0644 "${PROJECT_DIR}/systemd/virtualizor-vnc-export.timer" /etc/systemd/system/virtualizor-vnc-export.timer
install -m 0644 "${PROJECT_DIR}/systemd/virtualizor-vnc-guard.service" /etc/systemd/system/virtualizor-vnc-guard.service

if [[ ! -f /etc/default/virtualizor-vnc-export ]]; then
    install -m 0600 "${PROJECT_DIR}/env/virtualizor-vnc-export.env.example" /etc/default/virtualizor-vnc-export
fi

systemctl daemon-reload
systemctl enable --now virtualizor-vnc-export.timer
systemctl enable --now virtualizor-vnc-guard.service
systemctl restart virtualizor-vnc-export.service
systemctl restart virtualizor-vnc-guard.service

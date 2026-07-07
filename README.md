# virtualizor-vnc-guard

**English** • [Português](README_br.md)

`virtualizor-vnc-guard` is a self-healing VNC repair layer for Proxmox clusters managed by Virtualizor.

It fixes the common failure mode where a VM boots or migrates successfully, but the Virtualizor / noVNC console stops working because the destination QEMU process is missing the expected TCP VNC listener and/or the runtime VNC password was not applied.

## What it solves

In affected environments, Virtualizor has the correct VNC state in its database, but the live QEMU process does not always match that state after boot, restart, or live migration.

Typical symptoms:

- Virtualizor admin panel shows VNC enabled, but console access fails.
- WHMCS end-user console opens, then fails with authentication errors.
- After migration, the VM is running on the correct node, but VNC password validation breaks.
- `qm pending <vmid>` shows the correct `args`, while the current runtime is still missing a usable VNC display.

## How it works

The project has two parts:

1. `virtualizor-vnc-export` runs on the Virtualizor master and exports VNC metadata from the Virtualizor database into a shared JSON file in PMXCFS.
2. `virtualizor-vnc-guard` runs on every Proxmox node and continuously reconciles the local runtime state of VNC-enabled VMs.

For each local VM, the guard:

- reads the shared VNC map from `/etc/pve/priv/virtualizor-vnc-map.json`
- checks whether the VM should have VNC enabled
- reconciles `qm set --args` when the config is missing the expected VNC definition
- restores the TCP VNC listener at runtime through QMP `display-update`
- discovers the real HMP display alias via `info vnc`
- reapplies the VNC password through HMP `set_password vnc ... -d <alias>`
- reacts aggressively for a short grace window after boot or migration to close the race quickly

## Why both QMP and HMP are used

- QMP is used to restore or expose the runtime TCP VNC listener.
- HMP is used to set the VNC password, because in real-world migrated runtimes the display alias is not always a simple `vncX`; it may appear as `default`, so the guard resolves the active alias first with `info vnc`.

This distinction matters. Reapplying the password against the wrong display name can fail even when VNC is already active.

## Requirements

- Proxmox VE cluster with PMXCFS working correctly
- Virtualizor using MySQL on the master node
- root access on the master and all Proxmox nodes
- Virtualizor VMID mapping compatible with `vmid = vpsid + 1000`

If your environment uses a different VMID offset, set `VIRT_VMID_OFFSET` accordingly.

## Repository layout

- `bin/virtualizor-vnc-export`
  Exports Virtualizor VNC metadata into the shared PMXCFS JSON map.
- `bin/virtualizor-vnc-guard`
  Repairs Proxmox/QEMU config drift and runtime VNC state on each node.
- `systemd/virtualizor-vnc-export.service`
  One-shot exporter service for the master node.
- `systemd/virtualizor-vnc-export.timer`
  Periodically refreshes the shared VNC map.
- `systemd/virtualizor-vnc-guard.service`
  Continuous guard daemon for each cluster node.
- `env/virtualizor-vnc-export.env.example`
  Example environment file for the exporter.
- `scripts/install-master.sh`
  Installs exporter and guard on the Virtualizor master.
- `scripts/install-node.sh`
  Installs the guard on a Proxmox node.

## Installation

### Master node

1. Copy or adapt `env/virtualizor-vnc-export.env.example` into:

```bash
/etc/default/virtualizor-vnc-export
```

2. Review at least:

- `VIRT_MYSQL_BIN`
- `VIRT_MYSQL_USER`
- `VIRT_MYSQL_PASSWORD`
- `VIRT_MYSQL_DB`
- `VIRT_VMID_OFFSET`
- `VIRT_VNC_MAP_PATH`

3. Run:

```bash
./scripts/install-master.sh
```

`VIRT_MYSQL_BIN` is optional. If unset, the exporter tries `/usr/local/emps/bin/mysql` first and then `mysql` from `PATH`.

### Other Proxmox nodes

Run on each node:

```bash
./scripts/install-node.sh
```

## Runtime tuning

The guard supports these environment variables:

- `VIRT_GUARD_LOOP_INTERVAL`
  Main polling interval in seconds. Default: `2`
- `VIRT_GUARD_CONFIG_RECONCILE_INTERVAL`
  How often the guard revisits `qm config` / `qm pending`. Default: `60`
- `VIRT_GUARD_PASSWORD_REFRESH_INTERVAL`
  How often the guard reapplies the runtime password outside the migration grace window. Default: `5`
- `VIRT_GUARD_MIGRATION_GRACE_WINDOW`
  Short aggressive refresh window after boot or migration. Default: `20`
- `VIRT_VNC_MAP_PATH`
  Shared VNC metadata file. Default: `/etc/pve/priv/virtualizor-vnc-map.json`

## Security notes

- The shared JSON contains plaintext VNC passwords because Virtualizor already stores them that way.
- Keep the map under `/etc/pve/priv` or an equivalently restricted root-only location.
- The example environment file is intentionally placeholder-only and must be adapted locally before use.

## Operational notes

- The shared JSON contains plaintext VNC passwords because Virtualizor stores them that way already.
- For that reason, the map lives under `/etc/pve/priv` and must remain root-restricted.
- This project does not patch Virtualizor itself; it repairs Proxmox/QEMU state around it.
- If `qm pending` shows the desired VNC `args` but the live VM is still broken, the guard is expected to repair the live runtime without requiring a reboot.

## Scope and limitations

This project is intended for operators who already understand Proxmox, Virtualizor, QEMU monitor behavior, and the security implications of handling VNC passwords.

It does not:

- replace Virtualizor's own provisioning logic
- encrypt or abstract VNC passwords
- guarantee compatibility with every Proxmox or Virtualizor build without validation

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE).

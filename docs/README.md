# Role Index

| Role                | FQCN                                   | Description                                                                                                                                                                         |
|---------------------|----------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| base                | `specsnl.specsops.base`                | apt update/upgrade, core packages (curl, git, jq, gnupg, ca-certificates, locales, acl, unzip), locale-gen, timezone UTC, sysctl tuning                                             |
| hardening           | `specsnl.specsops.hardening`           | sshd drop-in (`00-hardening.conf`): PermitRootLogin no, PasswordAuthentication no, MaxAuthTries 3; fail2ban install + enable                                                        |
| firewall            | `specsnl.specsops.firewall`            | ufw: default deny incoming / allow outgoing, allow SSH 22, source/interface/route rules and deletes, container-safe enable, `firewall_extra_rules` composition seam                 |
| unattended_upgrades | `specsnl.specsops.unattended_upgrades` | chrony + unattended-upgrades; `20auto-upgrades` and `50unattended-upgrades` apt config drop-ins                                                                                     |
| postgresql          | `specsnl.specsops.postgresql`          | PGDG apt repo + GPG key, `postgresql-{{ postgresql_version }}` install, optional data directory on a volume, tuning.conf template, `pg_hba` entries, systemd enable, ufw allow port |
| postgresql_apps     | `specsnl.specsops.postgresql_apps`     | per-app login role and password, owned database, `CONNECT` revoked from `PUBLIC`, own `pg_hba` block for the app CIDR, reload. `absent` disables login, never drops                 |
| swap                | `specsnl.specsops.swap`                | non-sparse swap file create/format, `/etc/fstab` persist, activate, `vm.swappiness` + `vm.vfs_cache_pressure` drop-in                                                               |
| logrotate           | `specsnl.specsops.logrotate`           | global `maxsize` + `compress` in `/etc/logrotate.conf`, plus per-file overrides for jobs that set their own                                                                         |
| cleanup             | `specsnl.specsops.cleanup`             | apt autoremove + clean, wipe `/tmp`, `/var/tmp`, `/var/lib/apt/lists`, delete `/var/lib/netbird` and `/var/lib/tailscale` — build-time only                                         |
| podman              | `specsnl.specsops.podman`              | Podman from the Ubuntu `universe` repo; Resolute's 5.7.x already bundles Quadlet, so no extra apt repo. Ships no unit files                                                         |
| caddy               | `specsnl.specsops.caddy`               | Cloudsmith apt repo + GPG key, Caddy install, service enable, optional ufw 80/443. Keeps the package's default Caddyfile                                                            |
| specsdeployd        | `specsnl.specsops.specsdeployd`        | system user, config dir, two-command sudoers drop-in and an enabled-but-dormant unit; `specsdeployd_version` opts into the `.deb`                                                   |
| ansible_pull        | `specsnl.specsops.ansible_pull`        | `ansible` package, `/etc/ansible-pull/env`, service + timer. Empty repo is a logged no-op; timer stays disabled unless enabled                                                      |
| cloud_init_user     | `specsnl.specsops.cloud_init_user`     | `99-zz-` cloud.cfg.d drop-in: `system_info.default_user` `specsops` with sudo and a locked password, `disable_root`, optional `ssh_import_id`                                       |
| block_volume        | `specsnl.specsops.block_volume`        | disk by UpCloud storage UUID, filesystem only when it has none, mounted by label without `nofail`, `RequiresMountsFor` drop-ins for `required_by` units                             |
| wireguard           | `specsnl.specsops.wireguard`           | `wireguard-tools`, `0600` interface config from a passed-in key, `wg-quick@` enable, peer-only changes via `wg syncconf`, ip_forward drop-in, MASQUERADE, ufw port and route rules  |
| upcloud_floating_ip | `specsnl.specsops.upcloud_floating_ip` | floating IPs from the metadata service (or a var) as `/32` on the public interface, found by MAC; `0600` netplan drop-in, generate + apply, removed when none is assigned           |
| netbird_client      | `specsnl.specsops.netbird_client`      | `pkgs.netbird.io` repo, `netbird` pinned by apt preference, `NB_LAZY_CONN=off` drop-in, `netbird up` with a setup key, else service off and `/var/lib/netbird` deleted; ufw port    |
| pocket_id           | `specsnl.specsops.pocket_id`           | `pocket-id.container` Quadlet on `127.0.0.1`, `0600` key file for `ENCRYPTION_KEY_FILE`, `PUID`/`PGID` system user, data dir on a mount, `/etc/caddy/sites/` site                   |
| netbird_server      | `specsnl.specsops.netbird_server`      | `netbird-server` and `netbird-dashboard` Quadlets on `127.0.0.1`, `0600` `config.yaml` with embedded IdP and proxy trust, data dir on a mount, Caddy site, ufw STUN                 |
| breakglass_user     | `specsnl.specsops.breakglass_user`     | `breakglass` user in `sudo` with a `$6$` password hash, `authorized_keys` removed, `DenyUsers` sshd drop-in, so the password works on the console only                              |
| docker              | `specsnl.specsops.docker`              | download.docker.com repo with the key pinned by sha256, Docker CE, containerd, buildx + compose plugins, json-file log rotation in `daemon.json`, existing users in `docker`        |
| chezmoi             | `specsnl.specsops.chezmoi`             | pinned release `.deb`, `chezmoi-update` user service/timer in `/etc/systemd/user`; with `chezmoi_repo`, `chezmoi init --apply` as the dev user and the timer enabled for them       |
| tailscale_client    | `specsnl.specsops.tailscale_client`    | `pkgs.tailscale.com` repo, `tailscale` pinned by apt preference, `tailscale up` with an auth key and own updater off, else service off and `/var/lib/tailscale` deleted; ufw port   |
| dev_user            | `specsnl.specsops.dev_user`            | `code` user, UID/GID `2000`, zsh, NOPASSWD sudo, existing `docker` group; Task `.deb` and bare mise pinned by sha256, inotify sysctls, `AllowTcpForwarding yes` drop-in             |
| herdr               | `specsnl.specsops.herdr`               | pinned `herdr` binary and herdr-core tarball by sha256, `/usr/local/bin/{herdr,herdr-core,hc}`, `loginctl enable-linger` for the dev user, `[update] version_check = false`         |
| autostop            | `specsnl.specsops.autostop`            | `herdr-autostop` script + 5-minute timer: power off after N idle hours or N hours after boot, warned 15 min ahead; `force: false` config, visudo-checked sudoers entry              |

Each role's own README documents its variables in full.

## Container safety

Roles that touch systemd services, swap or the firewall detect container environments and
skip the steps that are not container-compatible (`ufw enable`, `systemctl start`,
`swapon`, `sysctl reload`). Detection stats `/.dockerenv` and `/run/.containerenv` on the
**target** (a lookup would probe the controller, which is a container itself here, and
mark every host as one). Each such role derives its own `<role>_in_container` fact and
only when it is not already defined, so a playbook or Molecule inventory can override it —
for example `base_in_container: true`. This lets the same roles run inside Docker/Podman
containers during Packer builds and Molecule tests without error.

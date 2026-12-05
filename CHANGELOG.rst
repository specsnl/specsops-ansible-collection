========================================================
specsnl.specsops Collection Changelog 0.11 Release Notes
========================================================

.. contents:: Topics

v0.11.0
=======

Release Summary
---------------

Minor release: on herdr machines, herdr-core now belongs to the dev user, so a running box follows the laptop's hc. The Herdr app or ``hc machine update`` updates it in place, terminals kept, without a new image. The ``herdr`` role pins herdr-core ``0.1.23`` as the floor that ``herdr-core-seed.service`` raises the user's copy to at every boot.

Minor Changes
-------------

- herdr - herdr-core now belongs to ``herdr_user``, in ``~/.local/bin``, where hc updates itself, so a running box follows the laptop: the Herdr app or ``hc machine update`` updates it in place, terminals kept, without a new image. ``/usr/local/bin/herdr-core`` and ``hc`` link to that copy, so the laptop's ``herdr-core connect``, ``hc`` on the box and herdr-autostop all reach it, whatever the dotfiles do with the PATH. The pinned release in ``/usr/local/lib/herdr-core/<version>`` is its floor: ``herdr-core-seed.service`` installs it at boot when the copy is missing and swaps it in when the copy is older, and keeps a newer one. ``herdr_core_user_install: false`` keeps the pinned release on the PATH instead.
- herdr - pins herdr-core ``0.1.23`` (was ``0.1.22``), the floor the seed raises the dev user's copy to.

v0.10.0
=======

Release Summary
---------------

Minor release: ``autostop`` installs ``herdr-autostop`` as the pinned release binary of its Go port, `specsnl/herdr-autostop <https://github.com/specsnl/herdr-autostop>`__ ``0.1.0``, instead of the bash script. The modes, files, commands, output and the ``status --json`` contract stay the same, and the next run replaces an installed script.

Minor Changes
-------------

- autostop - installs the pinned `herdr-autostop <https://github.com/specsnl/herdr-autostop>`__ release binary (``autostop_version``, ``0.1.0``) instead of the bash script, checked against per-architecture checksums pinned in ``autostop_checksums``. The Go port keeps the script's modes, files, commands, output and ``status --json`` contract, and replaces an installed script on the next run. A run with the pinned version installed downloads nothing. The role no longer installs ``jq``.

v0.9.0
======

Release Summary
---------------

Feature release with six new roles for herdr machines, remote dev VMs on a thin host. ``dev_user`` creates the ``code`` user with Task and mise, ``docker`` installs Docker CE, and ``herdr`` installs the pinned herdr and herdr-core (``hc``) with terminals that survive logout. ``autostop`` powers an idle box off, controlled by the user, and ``herdr-autostop status --json`` reports its state. ``tailscale_client`` joins a host to a tailnet, inert in an image, and ``chezmoi`` applies a dotfiles repo for the dev user. ``cleanup`` now also deletes the Tailscale client's state.

Minor Changes
-------------

- autostop - new role that installs ``herdr-autostop``, a power-off the user controls, and a systemd timer that runs its check every 5 minutes. In ``idle`` mode the machine powers off after N hours without an SSH or mosh session (including the pty-less sessions of VS Code and Zed, but not the connection hc on another machine keeps open) and without a working local hc terminal; in ``after`` mode N hours after boot. A warning goes out through ``wall`` and an hc terminal 15 minutes ahead. ``herdr-autostop enable --idle 2h | --after 8h``, ``disable``, ``status`` and ``snooze 1h`` change it, through a sudoers entry for exactly this command for ``autostop_user``. ``status --json`` prints the same as one JSON object with a documented, versioned set of fields, for scripts such as a Herdr mod, without sudo. The role writes ``/etc/herdr-autostop.conf`` from ``autostop_mode`` and ``autostop_hours`` only when it does not exist yet.
- chezmoi - new role that installs a pinned chezmoi release ``.deb`` (``chezmoi_version``, checked against the release's checksums file) and ships a ``chezmoi-update`` systemd user service and timer in ``/etc/systemd/user``. With ``chezmoi_repo`` set it runs ``chezmoi init --apply`` as ``chezmoi_user`` (``dev_user_name``, else ``code``) on the first run and enables the timer for that user, which runs ``chezmoi update`` on ``chezmoi_update_interval`` (``hourly``). Without ``chezmoi_repo`` the user's home is left untouched.
- cleanup - ``cleanup_state_paths`` now also deletes ``/var/lib/tailscale`` by default, with the Tailscale client's machine key and log ID, as a second guard next to ``tailscale_client`` against baking a Tailscale identity into an image.
- dev_user - new role for the one interactive user of a thin dev host: ``code`` with a fixed UID and GID of ``2000`` (``dev_user_uid``, ``dev_user_gid``), so a kept home volume stays owned correctly, zsh, passwordless sudo through a validated ``/etc/sudoers.d/dev-user``, and the ``docker`` group. Groups in ``dev_user_groups`` must already exist; the role fails before changing anything when one does not. ``dev_user_ssh_keys`` is set at runtime. It installs the host basics, Task as a pinned release ``.deb`` and the bare mise binary, both checked against per-architecture checksums pinned in the defaults, raises the inotify limits in ``/etc/sysctl.d/60-dev-user.conf`` and sets ``AllowTcpForwarding yes`` in ``/etc/ssh/sshd_config.d/00-dev-user.conf``, which sorts before the hardening role's drop-in. No project runtimes are installed.
- docker - new role that installs Docker CE, containerd and the buildx and compose plugins from ``download.docker.com`` for dev hosts whose projects bring their toolchains as containers. The signing key is only accepted when it matches ``docker_repo_key_checksum``, and the repository is signed by that key file alone. ``/etc/docker/daemon.json`` sets json-file log rotation (``docker_log_max_size``, ``docker_log_max_file``), with ``docker_daemon_options`` merged over it, and ``docker_users`` adds existing users to the ``docker`` group. Molecule runs the ``podman`` role first to check that both runtimes install side by side.
- herdr - new role that installs the pinned ``herdr`` release binary (``herdr_version``) to ``/usr/local/bin`` and the pinned herdr-core release (``herdr_core_version``) from ``releases.herdr.dev/core``, linked onto the PATH as ``herdr-core`` and ``hc``. Both downloads are checked against per-architecture checksums pinned in the defaults. The role enables lingering for ``herdr_user`` (``dev_user_name``, else ``code``), so herdr and hc terminals survive logout, and sets ``version_check = false`` in the ``[update]`` section of that user's ``~/.config/herdr/config.toml``, leaving the rest of the file alone.
- tailscale_client - new role that installs the Tailscale client from ``pkgs.tailscale.com``, pinned at ``tailscale_client_version`` with an apt preference. Without ``tailscale_client_auth_key`` the client is left inert for an image: ``tailscaled`` is stopped and disabled and ``/var/lib/tailscale``, with the machine key in ``tailscaled.state`` and the log ID, is deleted. With a key the node logs in once with ``tailscale_client_hostname``, ``tailscale_client_tags`` and optional Tailscale SSH, and Tailscale's own updater is turned off so the pin decides. ``tailscale_client_port`` (``41641``) is opened in ufw.

v0.8.0
======

Release Summary
---------------

Feature release with four new roles for self-hosted admin access. ``netbird_server`` runs the NetBird control plane and ``pocket_id`` a passkey OIDC provider, both as Podman Quadlets behind Caddy. ``netbird_client`` joins a host to the NetBird network, and ``breakglass_user`` adds a console-only login for when NetBird is down.

Minor Changes
-------------

- breakglass_user - new role that creates a console-only login for when NetBird, the only admin door, is down. ``breakglass_user_name`` (``breakglass``) is put in ``sudo`` with ``breakglass_user_password_hash``, which must be a SHA-512 crypt hash, so only the hash reaches Ansible. Any ``authorized_keys`` are removed, and an sshd drop-in with ``DenyUsers`` keeps the password off SSH even if password login is ever enabled. ``hardening`` leaves the console's ``login`` PAM stack alone, which Molecule checks by authenticating through it after running ``hardening``.
- caddy - the README documents that roles such as ``pocket_id`` write their sites to ``/etc/caddy/sites/``, which the deployed Caddyfile has to import.
- cleanup - ``cleanup_state_paths`` (default ``[/var/lib/netbird]``) are deleted outright, as a second guard against baking the NetBird client's WireGuard key into an image.
- netbird_client - new role that installs the NetBird client from ``pkgs.netbird.io`` and pins ``netbird`` at ``netbird_client_version`` with an apt preference, so an upgrade never moves the client ahead of the server. With ``netbird_client_lazy_connections`` off (the default) a ``netbird.service`` drop-in sets ``NB_LAZY_CONN=off``, which wins over the account setting. With ``netbird_client_setup_key`` the service is enabled and ``netbird up`` runs with ``netbird_client_management_url``, ``netbird_client_hostname`` and ``netbird_client_wireguard_port`` while the client is not yet connected. Without a setup key the service is stopped and disabled and ``/var/lib/netbird`` is deleted, so VMs built from an image do not share the WireGuard key the package's post-install script generates. With ``netbird_client_manage_firewall`` the WireGuard port is opened in ufw, tagged ``specsnl.specsops.netbird_client`` so a rule for an old port is removed. No rules are added for ``wt0``: the client accepts tunnel traffic above ufw and enforces NetBird's policies itself.
- netbird_server - new role that runs the self-hosted NetBird control plane as Podman Quadlets: ``netbird-server.container`` from ``netbirdio/netbird-server`` (management, signal, relay and STUN with the embedded IdP) and ``netbird-dashboard.container`` from ``netbirdio/dashboard``, each pinned and published on ``127.0.0.1``, with STUN published on ``netbird_server_stun_port``. ``/etc/netbird-server/config.yaml`` (``0600``) sets the exposed address, the embedded IdP's issuer and redirect URIs, ``reverseProxy.trustedHTTPProxies`` and ``trustedPeers`` from ``netbird_server_trusted_proxies`` (Podman's gateway, ``10.88.0.1/32``, by default), the SQLite store with its encryption key, and ``disableAnonymousMetrics``. The data directory has to be on a mounted filesystem, like ``pocket_id``. A site file under ``/etc/caddy/sites/`` routes gRPC over h2c and the server's paths to the server and the rest to the dashboard. With ``netbird_server_manage_firewall`` the STUN port gets an ``allow`` and a ``route allow`` rule in ufw, since the published port is forwarded into the container. ``netbird_server_setup_pat_enabled`` sets ``NB_SETUP_PAT_ENABLED=true`` for an API-driven bootstrap.
- pocket_id - new role that runs the Pocket ID passkey OIDC provider as a Podman Quadlet, ``/etc/containers/systemd/pocket-id.container``, from ``ghcr.io/pocket-id/pocket-id`` at ``pocket_id_version``. The container is published on ``127.0.0.1:<pocket_id_port>`` with ``APP_URL``, ``TRUST_PROXY=true`` and ``ANALYTICS_DISABLED=true``, and keeps its SQLite data in ``pocket_id_data_dir``. The role fails when that directory would land on the root filesystem, like ``postgresql``. ``pocket_id_encryption_key`` is written to a ``0600`` file for ``ENCRYPTION_KEY_FILE``, owned by a ``pocket-id`` system user whose uid and gid the container gets as ``PUID`` and ``PGID``, since the image's entrypoint drops from root before the key is read. A site file under ``/etc/caddy/sites/`` proxies the app URL's host to the container.

v0.7.1
======

Release Summary
---------------

Bugfix release. The ``upcloud_floating_ip`` role now runs in check mode instead of failing every play that includes it under ``--check``.

Bugfixes
--------

- upcloud_floating_ip - the role now runs in check mode. ``ansible.builtin.uri`` does not support check mode, so under ``--check`` the metadata was never read and the next task failed on its undefined content, failing every play that includes the role. The metadata is now read in check mode too, and the role reports the drop-in it would write or remove without touching it.

v0.7.0
======

Release Summary
---------------

Release with a breaking change to ``postgresql``. The role now fails when ``postgresql_data_directory`` would land on the root filesystem, also when a volume failed to mount while its mount point exists on the OS disk. Set ``postgresql_data_directory_require_mount`` to ``false`` to keep the data there. The data directory may now sit more than one level below the mounted volume.

Breaking Changes / Porting Guide
--------------------------------

- postgresql - the role now fails when ``postgresql_data_directory`` would land on the root filesystem, checked with ``findmnt`` on the nearest directory on its path that exists. This also catches a volume that failed to mount while its mount point exists on the OS disk, which the old parent check let through. Set the new ``postgresql_data_directory_require_mount`` to ``false`` to keep the data on the root filesystem at a custom path.

Minor Changes
-------------

- postgresql - ``postgresql_data_directory`` may now sit more than one level below the mounted volume, such as ``/srv/pgdata/18/main``. The role creates the missing directories between the mount point and the data directory, owned by ``postgres`` with mode ``0755``, instead of failing when the parent does not exist.

v0.6.0
======

Release Summary
---------------

Feature release with two new roles. ``wireguard`` makes the host a WireGuard hub for admin access, and ``upcloud_floating_ip`` holds UpCloud floating IPs on the server they are assigned to. ``postgresql_apps`` no longer prints warnings on a run.

Bugfixes
--------

- postgresql_apps - no more warnings on a run. The ``postgresql_query`` tasks and handlers connect to the ``postgres`` database explicitly, and the role creates the ``postgres`` user's ``~/.ansible/tmp`` before its first module runs as that user.

Minor Changes
-------------

- upcloud_floating_ip - new role that holds UpCloud floating IPs on the server they are assigned to, so moving the IP to a replacement server needs no DNS change. It reads the UpCloud metadata service, takes the public interface with an IPv4 address, and finds it on the host by MAC address rather than by name. Each floating IP, from the metadata's ``floating`` entries or from ``upcloud_floating_ip_addresses``, is added as a ``/32`` through a ``0600`` netplan drop-in, ``/etc/netplan/60-upcloud-floating-ip.yaml`` by default, which a handler applies with ``netplan generate`` and then ``netplan apply``. Without floating IPs the drop-in is removed and netplan applied again, which is what the old server does after its IP moved. In containers the drop-in is written but netplan is not run.
- wireguard - new role that makes the host a WireGuard hub for admin access. It installs ``wireguard-tools``, writes ``/etc/wireguard/<wireguard_interface>.conf`` as ``0600`` root from ``wireguard_address``, ``wireguard_listen_port``, ``wireguard_private_key`` and ``wireguard_peers``, and enables ``wg-quick@<wireguard_interface>``. The private key is passed in, not generated, so a replacement host keeps its identity. When only the peers change they are applied with ``wg syncconf`` instead of a restart, so the admin's own session over the tunnel survives. ``wireguard_forward_cidrs`` enables ``net.ipv4.ip_forward`` through ``/etc/sysctl.d/99-wireguard.conf`` and, with ``wireguard_masquerade``, adds a ``PostUp``/``PostDown`` MASQUERADE rule per network. With ``wireguard_manage_firewall`` the role opens the port and a ``route allow in on`` rule per network in ufw itself, tagged ``specsnl.specsops.wireguard`` so stale ones are removed. In containers the interface is not started.

v0.5.0
======

Release Summary
---------------

Feature release with two new roles. ``block_volume`` mounts UpCloud block storage volumes by label, so a VM rebuilt from an image mounts the same data again. ``postgresql_apps`` gives each app on a local PostgreSQL server its own login role, database and ``pg_hba.conf`` line. The collection now depends on ``community.postgresql``.

Minor Changes
-------------

- The collection now depends on ``community.postgresql`` (``>=4.0.0,<6.0.0``), used by the ``postgresql_apps`` role.
- block_volume - new role that mounts UpCloud block storage volumes, so a VM rebuilt from an image mounts the same data again. Each entry in ``block_volume_devices`` names a ``storage_uuid``, ``label`` and ``mount_point``. The disk is found at ``/dev/disk/by-id/virtio-<first 20 characters of the UUID without dashes>``, and the role fails when it is not attached. A filesystem (``ext4`` by default) is created only when the disk has none, through ``community.general.filesystem`` with ``force: false``, and an existing filesystem without a label gets one. The role refuses a partitioned disk, a filesystem of another type, another label, and a label that a second disk also carries. The volume is mounted as ``LABEL=<label>`` without ``nofail``, so a missing volume stops the boot rather than letting services write to the OS disk. Units in ``required_by`` get a ``RequiresMountsFor`` drop-in. In containers only the fstab entry and the drop-ins are written.
- postgresql_apps - new role that gives each app on a local PostgreSQL server its own login role, a database owned by it, and a ``pg_hba.conf`` line that admits only that role, to only that database, from only ``allowed_cidr``. ``CONNECT`` on the database is revoked from ``PUBLIC``, so other apps' roles cannot connect either. The lines go in their own marker block, ``specsnl.specsops.postgresql_apps``, leaving the ``postgresql`` role's block alone, and the server is reloaded, not restarted, after ``pg_hba_file_rules`` is checked for errors. ``state: absent`` removes the line and sets ``NOLOGIN``, but never drops the database. Passwords are passed in; the role does no secret lookups.

v0.4.0
======

Release Summary
---------------

Feature release. ``firewall`` rules can now be limited to a source network or an interface, match routed traffic, or delete a rule applied earlier. ``postgresql`` can keep its cluster on a separate volume through ``postgresql_data_directory`` and limit its firewall rule to given sources through ``postgresql_firewall_sources``. The ``specsdeployd`` sudoers drop-in now parses under sudo-rs on Ubuntu 26.04.

Bugfixes
--------

- specsdeployd - the sudoers drop-in now parses under sudo-rs, which is ``sudo`` and ``visudo`` on Ubuntu 26.04. sudo-rs accepts only a lone trailing ``*`` in sudoers arguments and rejected ``systemctl restart app-*.service``, so ``visudo`` failed the role. The restart now goes through ``/usr/libexec/specsdeployd/restart-app``, a root-owned wrapper the role installs. It runs ``systemctl restart`` only for a single unit name matching ``^app-[a-z0-9][a-z0-9-]*\.service$`` and exits ``64`` for anything else, so specsdeployd still cannot restart units that are not apps.

Minor Changes
-------------

- firewall - rule entries in ``firewall_rules`` and ``firewall_extra_rules`` now also take ``direction``, ``interface``, ``interface_in``, ``interface_out``, ``from_ip``, ``from_port``, ``to_ip``, ``to_port``, ``route``, ``comment`` and ``delete``, so a rule can be limited to a source network or an interface, match routed traffic, or remove a rule applied earlier. Removing an entry from the list still leaves its rule active in ufw; closing it takes a ``delete: true`` entry. Existing ``{rule, port, proto}`` entries keep working, with ``port`` an alias of ``to_port``.
- postgresql - new ``postgresql_data_directory`` option that keeps the cluster on a separate volume, so the VM can be rebuilt and the data reattached. An empty target gets the image's default cluster copied in with ``rsync -a``. A target that already holds a cluster of the same major version is adopted as-is, and the role fails on a major-version mismatch. A non-empty target without ``PG_VERSION`` is never deleted or overwritten; the role fails instead, as it does when the parent directory is missing. ``data_directory`` is set in ``postgresql.conf``. The default, an empty string, keeps the Debian location.
- postgresql - new ``postgresql_firewall_sources`` limits the ufw rule for ``postgresql_port`` to given sources. Each entry has an optional ``from_ip`` and ``interface`` and becomes its own allow rule. The default ``[]`` keeps the port open to every source, and the role now warns about that when ``postgresql_listen_addresses`` is ``'*'``. Rules are tagged with the ufw comment ``specsnl.specsops.postgresql``, so rules for sources dropped from the list are removed. A non-empty list also removes the rule open to every source, which earlier releases added. The firewall tasks moved to ``tasks/firewall.yml``.

v0.3.2
======

Release Summary
---------------

Feature release. The new ``cloud_init_user`` role gives images a non-root cloud-init default login user, so VMs cloned from a template that ``hardening`` locks root out of can be logged into with the keys given at creation.

Minor Changes
-------------

- cloud_init_user - new role that bakes a cloud-init ``system_info.default_user`` drop-in into an image, so first boot creates a non-root sudo user (``specsops`` by default) and installs the metadata SSH keys on it rather than on ``root``, which ``hardening`` locks out with ``PermitRootLogin no``. Optional ``cloud_init_user_ssh_import_ids`` installs ``ssh-import-id`` and imports keys such as ``gh:<user>`` once per instance; they are written as a top-level ``ssh_import_id``, because ``cc_ssh_import_id`` ignores the key under ``default_user``. The drop-in is validated with ``cloud-init schema`` when cloud-init is installed.

v0.3.1
======

Release Summary
---------------

Bugfix release. The ``cleanup`` role no longer wipes ``cleanup_paths`` entries whose contents never reach the image, which broke Packer ``ansible-local`` builds by deleting Python's multiprocessing scratch directory from ``/tmp`` mid-run.

Bugfixes
--------

- cleanup - entries of ``cleanup_paths`` are now left alone when they are mounts whose contents never reach the image: a tmpfs anywhere, or any mount when running in a container, since ``docker commit`` captures neither tmpfs nor volumes. Wiping those saved nothing, and when Ansible runs on the target itself (Packer's ``ansible-local``) it deleted Python's multiprocessing scratch directory from ``/tmp`` mid-run, so the build ended in a ``FileNotFoundError`` traceback. A path on its own disk partition on a VM is still wiped. ``cleanup_skip_ephemeral: false`` restores the old behaviour.

v0.3.0
======

Release Summary
---------------

Adds the four app-image roles that build on the base host roles: ``podman``, ``caddy``, ``specsdeployd`` and ``ansible_pull``. Together they cover a Specs golden image that runs containerised applications behind Caddy, receives deploys over a webhook and reconciles itself with ansible-pull. All four are safe to run at image-build time — ``specsdeployd`` and ``ansible_pull`` ship inert, with no binary and no repository configured, so the same playbook bakes an image and provisions a live host.

Minor Changes
-------------

- ansible_pull - new role that installs the ``ansible`` package, ``/etc/ansible-pull/env`` and an ``ansible-pull.service`` / ``ansible-pull.timer`` pair. Both ship disabled and inert: an empty ``ANSIBLE_PULL_REPO`` makes the service exit 0 with a log line instead of running ``ansible-pull``, and the timer is only enabled by ``ansible_pull_enabled``. ``ansible_pull_interval`` is validated with ``systemd-analyze calendar``, since ``OnCalendar`` takes a calendar event and would otherwise park the timer forever on a timespan such as ``30min``.
- caddy - new role that adds the official Cloudsmith apt repository, installs Caddy, enables the service and optionally opens 80/443 in ufw. It does not depend on the ``firewall`` role, so the rules are skipped with a warning when ufw is missing rather than aborting the play with Caddy already listening. The package's default Caddyfile is left in place.
- podman - new role that installs Podman from the Ubuntu ``universe`` repository. Resolute ships 5.7.x, which already bundles the Quadlet generator, so no extra apt repository is needed. The role ships no unit files and enables neither ``podman.socket`` nor ``podman-auto-update.timer`` — Quadlet-managed containers are plain systemd units and need neither.
- specsdeployd - new role that lays down the scaffolding for the ``specsdeployd`` deploy webhook receiver: a system user, an empty config directory, a two-command sudoers drop-in written through ``visudo -cf``, and a systemd unit. The unit ships enabled but dormant behind ``ConditionPathExists``, so a golden image can carry it without collecting a failed unit on every boot. Installing the binary is opt-in via ``specsdeployd_version``, which fetches that release's ``.deb`` and verifies it against the release ``checksums.txt``.

v0.2.0
======

Release Summary
---------------

Retargets the collection at Ubuntu 26.04 LTS (Resolute Raccoon). Ubuntu 24.04 (Noble Numbat) is no longer a supported or tested platform. The roles carry no hardcoded codename, so the change is confined to platform metadata, the Molecule test image and the documentation.

Breaking Changes / Porting Guide
--------------------------------

- The collection now targets Ubuntu 26.04 LTS (Resolute Raccoon). Support for Ubuntu 24.04 (Noble Numbat) is dropped — role metadata, Molecule test images and documentation all reference 26.04. The roles themselves derive the release from facts and carry no hardcoded codename.

v0.1.0
======

Release Summary
---------------

First release of ``specsnl.specsops``. The collection provisions and hardens Specs Ubuntu 24.04 (noble) hosts: base system, hardening, firewall, unattended upgrades, swap, log rotation, image cleanup and PostgreSQL.

Major Changes
-------------

- Initial release of the ``specsnl.specsops`` collection — eight roles for provisioning and hardening Specs Ubuntu 24.04 (noble) hosts.

Minor Changes
-------------

- base - baseline system setup: apt update/upgrade, core packages, locale, timezone and ``sysctl`` tuning. Configures ``needrestart``, ``DPkg::Lock::Timeout`` and ``force-confdef,force-confold`` so an unattended apt upgrade cannot hang on a prompt or fail on a held lock. Optional ``base_prefer_ipv4`` prefers IPv4 in ``/etc/gai.conf``.
- cleanup - build-time image cleanup — apt autoremove/clean and temp directory wipe.
- firewall - ufw baseline — default deny incoming, allow outgoing, and configurable rules.
- hardening - OS hardening: an sshd drop-in that disables password and keyboard-interactive authentication, plus fail2ban. Installs ``openssh-server`` and prepares the host keys and ``/run/sshd`` itself, so the role is self-contained on minimal images.
- logrotate - caps rotated log size and enables compression globally in ``/etc/logrotate.conf``.
- postgresql - PostgreSQL installation from PGDG with tuning, ``listen_addresses``, ``port``, timezone and ``pg_hba.conf`` entries. Only opens a ufw rule when the server listens beyond loopback.
- swap - creates, formats, persists and activates a swap file, and applies the related sysctl tuning.
- unattended_upgrades - automatic security updates via unattended-upgrades and chrony, including the periodic download, autoclean and Ubuntu ESM origins.

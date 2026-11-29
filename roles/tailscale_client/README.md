# specsnl.specsops.tailscale_client

Tailscale client for Ubuntu 26.04. The role adds the Tailscale apt repository and installs
the `tailscale` package at a pinned version. With an auth key it logs the node in to the
tailnet; without one it only installs the client and leaves it inert, so the same role
prepares an image and enrols the VMs built from it. It has the same shape as
`netbird_client`, and both can run on one host.

## Variables

| Variable                           | Default                                    | Description                                       |
|------------------------------------|--------------------------------------------|---------------------------------------------------|
| `tailscale_client_version`         | —                                          | Package version to install and pin, e.g. 1.104.7  |
| `tailscale_client_repo_url`        | `https://pkgs.tailscale.com/stable/ubuntu` | Apt repository; the suite is the release codename |
| `tailscale_client_repo_key_url`    | `<repo_url>/<codename>.gpg`                | Repository signing key URL                        |
| `tailscale_client_auth_key`        | —                                          | Auth key to log in with; unset only installs      |
| `tailscale_client_hostname`        | `inventory_hostname_short`                 | Node name, and so its MagicDNS name               |
| `tailscale_client_tags`            | `[]`                                       | Tags to advertise, e.g. `[tag:herdr]`             |
| `tailscale_client_ssh`             | `false`                                    | Run Tailscale SSH                                 |
| `tailscale_client_up_extra_args`   | `[]`                                       | Extra `tailscale up` arguments                    |
| `tailscale_client_port`            | `41641`                                    | UDP port tailscaled listens on                    |
| `tailscale_client_manage_firewall` | `true`                                     | Open the UDP port in ufw                          |

`tailscale_client_version` is required. The auth key is only used in a task that runs with
`no_log`. The hostname must be a single DNS label: Tailscale rejects a dotted FQDN, which
is why the default is the short inventory name.

## The version pin

`/etc/apt/preferences.d/tailscale` pins the package at `tailscale_client_version` with
priority 1001, so neither `apt upgrade` nor unattended-upgrades moves the client. A lower
version downgrades it.

Tailscale also has an updater of its own, which installs an exact version and so goes
past the pin. A node whose preference is unset follows the tailnet's "auto-update new
devices" setting, and `tailscale up` resets the preference to unset. On an enrolled node
the role therefore runs `tailscale set --auto-update=false` whenever `tailscale debug
prefs` does not already show it off.

## Without an auth key: inert

The package's post-install script starts `tailscaled`, which writes
`/var/lib/tailscale/tailscaled.state` and a log ID in `tailscaled.log.conf` next to it.
Every VM built from an image that kept them would claim the same identity. Without an
auth key the role therefore stops and disables `tailscaled.service` and deletes
`/var/lib/tailscale`. The image is logged out, and `tailscaled` does not run on a VM built
from it until the role runs there with a key.

Do not drop the auth key from an enrolled host's inventory: the next run would delete its
state, and the node would have to log in again as a new one.

## With an auth key: enrol

The role enables and starts `tailscaled`, and runs

```bash
tailscale up --auth-key=<key> --hostname=<hostname> --timeout=2m \
  [--advertise-tags=<tag,tag>] [--ssh] [<extra args>]
```

only when `tailscale status --json` reports a `BackendState` other than `Running`,
`Starting` or `NeedsMachineAuth`. A node that is already logged in is left alone, so a
one-off auth key is used once. Since `up` does not run again, a new hostname, tag list or
extra argument only takes effect after `tailscale logout` on the host and another run, or
through `tailscale set`.

`--timeout` keeps a play from hanging when the node waits for a device approval. Every
tag must have the `tag:` prefix, which the role checks before it installs anything, and the
auth key must be allowed to apply them.

A change of `tailscale_client_port` restarts an enrolled `tailscaled`, which briefly
interrupts sessions over the tailnet, including the one running the play when it goes
through Tailscale.

## Firewall

Like `netbird_client`, the role does not depend on the `firewall` role but manages its own
ufw rule through `community.general.ufw`. With `tailscale_client_manage_firewall` on it adds
`allow <tailscale_client_port>/udp`, so peers connect directly instead of through a DERP
relay.

The rule carries the ufw comment `specsnl.specsops.tailscale_client`, and a rule for an old
port is removed on the next run. Rules without the tag are left alone, and nothing is
removed when `tailscale_client_manage_firewall` is turned off. When ufw is not installed the
rule is skipped with a warning. Run `specsnl.specsops.firewall` first.

The role adds no ufw rules for `tailscale0`. Limit who can reach a node, and on which
ports, with the tailnet policy.

## Containers

The role installs the client, writes the pin and the port and handles the service in a
container too, but does not touch ufw.

## Example

```yaml
# Image build: install only.
- hosts: all
  become: true
  roles:
    - specsnl.specsops.firewall
    - role: specsnl.specsops.tailscale_client
      vars:
        tailscale_client_version: 1.104.7
    - specsnl.specsops.cleanup

# Each VM: enrol.
- hosts: herdr
  become: true
  roles:
    - role: specsnl.specsops.tailscale_client
      vars:
        tailscale_client_version: 1.104.7
        tailscale_client_auth_key: "{{ vault_tailscale_auth_key }}"
        tailscale_client_tags: [tag:herdr]
        tailscale_client_ssh: true
```

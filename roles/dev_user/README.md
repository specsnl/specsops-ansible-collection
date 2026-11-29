# specsnl.specsops.dev_user

The one interactive user of a dev host on Ubuntu 26.04, `code` by default, on a thin
host. Projects bring their toolchains as containers (`task` / `task ssh`) and user tools
come from the dotfiles through chezmoi and mise, so the role installs no project
runtimes: no PHP, Go or Node.

The role creates the user with a fixed UID and GID, zsh, passwordless sudo and the
`docker` group, authorises its SSH keys, installs the host basics, a pinned Task and the
bare mise binary, raises the inotify limits for editor file watchers and keeps SSH TCP
forwarding on.

## Variables

| Variable                         | Default                                             | Description                                                    |
|----------------------------------|-----------------------------------------------------|----------------------------------------------------------------|
| `dev_user_name`                  | `code`                                              | User name, and the name of its primary group                   |
| `dev_user_uid`                   | `2000`                                              | Fixed UID                                                      |
| `dev_user_gid`                   | `2000`                                              | Fixed GID of the primary group                                 |
| `dev_user_shell`                 | `/usr/bin/zsh`                                      | Login shell                                                    |
| `dev_user_groups`                | `[docker]`                                          | Supplementary groups; each must already exist                  |
| `dev_user_sudo_nopasswd`         | `true`                                              | Passwordless sudo through `/etc/sudoers.d/dev-user`            |
| `dev_user_ssh_keys`              | `[]`                                                | Public keys for `authorized_keys`; empty leaves the file alone |
| `dev_user_ssh_keys_exclusive`    | `true`                                              | With keys given, remove every other key                        |
| `dev_user_packages`              | `zsh`, `sudo`, `git`, `mosh`, `tmux`, `curl`,…      | Host basics, including `unzip` and `ca-certificates`           |
| `dev_user_task_version`          | `3.54.0`                                            | Task release, without the leading `v`                          |
| `dev_user_task_checksums`        | `{x86_64: sha256:…, aarch64: sha256:…}`             | Checksum of the Task `.deb` per architecture                   |
| `dev_user_task_release_base_url` | `https://github.com/go-task/task/releases/download` | Override for a mirror of the Task releases                     |
| `dev_user_mise_version`          | `2026.11.15`                                        | mise release, without the leading `v`                          |
| `dev_user_mise_checksums`        | `{x86_64: sha256:…, aarch64: sha256:…}`             | Checksum of the mise binary per architecture                   |
| `dev_user_mise_release_base_url` | `https://github.com/jdx/mise/releases/download`     | Override for a mirror of the mise releases                     |
| `dev_user_sysctl_file`           | `/etc/sysctl.d/60-dev-user.conf`                    | sysctl drop-in                                                 |
| `dev_user_sysctl`                | inotify watches `524288`, instances `1024`          | sysctl settings in the drop-in                                 |
| `dev_user_sshd_dropin_path`      | `/etc/ssh/sshd_config.d/00-dev-user.conf`           | sshd drop-in with `AllowTcpForwarding yes`                     |

## The user

The UID and GID are fixed at `2000`, so a home volume kept across rebuilds stays owned
by the same user. A home that already exists is adopted as it is: `/etc/skel` is only
copied into a new one. The account has no password; it logs in with SSH keys, and the
sudo rule needs none.

`dev_user_ssh_keys` is meant to be set at runtime, not baked into an image. Empty, the
role leaves `authorized_keys` alone. With keys, it writes them and, unless
`dev_user_ssh_keys_exclusive` is false, removes any other key, so a revoked key goes on
the next run.

## The docker group

The user joins `docker` so it reaches the daemon without sudo; membership is
root-equivalent. The `docker` role creates the group, so run it first.

When a group in `dev_user_groups` does not exist, the role **fails before it changes
anything** rather than creating the group or skipping it:

- creating `docker` here would take the group away from the role that owns it, and
  docker-ce would then adopt whatever GID this role picked;
- skipping it would leave a user that only finds out at the first `permission denied`
  on the Docker socket.

On a host without Docker, drop `docker` from `dev_user_groups`.

## Task and mise

Task is installed from the release `.deb` (`/usr/bin/task`), mise as the bare release
binary (`/usr/local/bin/mise`). Both downloads are checked against checksums pinned in
the role's defaults, per architecture, rather than against the release's own checksums
file, so an artifact replaced on GitHub never installs. Bumping a version means bumping
its checksums with it.

mise comes without tools and without shell activation; the dotfiles decide both.

## inotify and SSH forwarding

VS Code and Zed watch every file of a project, so `fs.inotify.max_user_watches` and
`fs.inotify.max_user_instances` are raised in `dev_user_sysctl_file`. The drop-in is
written everywhere but applied live only outside containers.

VS Code Remote-SSH, Zed remote and `ssh -L` tunnel over the SSH connection, so
`AllowTcpForwarding yes` is set explicitly in an sshd drop-in. sshd keeps the first
value it reads and reads the drop-ins in name order, so `00-dev-user.conf` sorts before
the `hardening` role's `00-hardening.conf` and wins over it. The role asserts that its
drop-in still sorts first when either path is changed. The drop-in is validated with
`sshd -t` when sshd is installed, and sshd is reloaded outside containers.

## Containers

In a container, as during a Packer build, the sysctl values are not applied live and
sshd is not reloaded. Detection follows the collection's convention; set
`dev_user_in_container` to override it.

## Example

```yaml
- hosts: herdr
  become: true
  roles:
    - specsnl.specsops.base
    - specsnl.specsops.hardening
    - specsnl.specsops.docker
    - role: specsnl.specsops.dev_user
      vars:
        dev_user_ssh_keys:
          - ssh-ed25519 AAAA… user@example.com
```

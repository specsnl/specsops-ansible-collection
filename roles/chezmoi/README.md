# specsnl.specsops.chezmoi

Installs a pinned [chezmoi](https://www.chezmoi.io/) on Ubuntu 26.04 and, when a
dotfiles repository is configured, applies it for the dev user and keeps it current with
a systemd **user** timer. Without a repository the role installs chezmoi and nothing
else changes: the box stays fully usable, since Docker, Task, git and herdr come from
the image, not from the dotfiles.

## Variables

| Variable                   | Default                                                | Description                                      |
|----------------------------|--------------------------------------------------------|--------------------------------------------------|
| `chezmoi_version`          | `2.74.2`                                               | Release to install, without the leading `v`      |
| `chezmoi_repo`             | `""`                                                   | Dotfiles repository; empty leaves the user alone |
| `chezmoi_user`             | `{{ dev_user_name \| default('code') }}`               | User the dotfiles are applied and timed for      |
| `chezmoi_update_interval`  | `hourly`                                               | Timer `OnCalendar` expression                    |
| `chezmoi_release_base_url` | `https://github.com/twpayne/chezmoi/releases/download` | Override for a mirror of the GitHub releases     |

## What the role does

| Step                                                          | Without `chezmoi_repo` | With `chezmoi_repo` |
|---------------------------------------------------------------|------------------------|---------------------|
| Install the release `.deb` (`/usr/bin/chezmoi`)               | yes                    | yes                 |
| Ship `chezmoi-update.{service,timer}` in `/etc/systemd/user/` | yes, enabled for none  | yes                 |
| `chezmoi init --apply <repo>` as `chezmoi_user`               | no                     | first run only      |
| Enable `chezmoi-update.timer` for `chezmoi_user`              | no                     | yes                 |

The `.deb` name is derived from the version and the host's architecture
(`x86_64` → `amd64`, `aarch64` → `arm64`), and the download is checked against the
release's `chezmoi_<version>_checksums.txt`. dpkg then owns the binary, so a re-run
reports a change only when the version differs.

## The first apply

`chezmoi init --apply` runs as `chezmoi_user`, which must already exist (run the
`dev_user` role first). It runs only while `~/.local/share/chezmoi` is absent. After
that the timer's `chezmoi update` owns the checkout, so a kept home volume keeps its
source directory, and changing `chezmoi_repo` later does **not** re-point it — run
`chezmoi init <new-repo>` by hand, or remove the source directory first.

The repository must apply without prompts: there is no TTY, so a `promptString` in a
config template fails the run. Use `promptStringOnce` with a default, or `.chezmoidata`.

Becoming an unprivileged user needs the `acl` package when Ansible connects as a
non-root user; the `base` role installs it.

## The update timer

The units live in `/etc/systemd/user/`, so the image's role run, not the home volume,
decides what they contain. The role enables the timer for `chezmoi_user` by writing the
symlink `systemctl --user enable` would create, in
`~/.config/systemd/user/timers.target.wants/`, which works whether or not the user's
systemd manager is running. When it is running (a logged-in or lingering user), the role
also reloads it and starts the timer straight away.

A user timer fires only while the user's manager runs: during a login, or always once
lingering is enabled, which the `herdr` role does for the dev user.

| Unit                     | Behaviour                                                                   |
|--------------------------|-----------------------------------------------------------------------------|
| `chezmoi-update.timer`   | `OnCalendar=hourly`, `RandomizedDelaySec=10min`, `Persistent=true`          |
| `chezmoi-update.service` | oneshot `chezmoi update --no-tty`; skipped without `~/.local/share/chezmoi` |

`Persistent=true` catches up on a missed run after the box was powered off. A managed
file the user edited by hand makes the update fail rather than overwriting the edit;
`chezmoi diff` and `chezmoi apply` resolve it. The service has no `[Install]` section,
so it shows as `static`; `systemctl --user start chezmoi-update.service` forces an
update.

## Example

Install only, as for an image:

```yaml
- hosts: herdr
  become: true
  roles:
    - specsnl.specsops.chezmoi
```

With dotfiles, at runtime:

```yaml
- hosts: herdr
  become: true
  roles:
    - role: specsnl.specsops.chezmoi
      vars:
        chezmoi_repo: https://github.com/example/dotfiles.git
```

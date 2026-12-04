# specsnl.specsops.herdr

Installs [herdr](https://github.com/herdrdev/herdr), the terminal workspace for coding
agents, and [herdr-core](https://github.com/herdrdev/herdr-core) (`hc`), the terminals
it runs on, on Ubuntu 26.04 dev hosts. Both are pinned release binaries checked against
pinned checksums. herdr-core then belongs to the dev user, so the box follows the
laptop's hc: the Herdr app or `hc machine update` updates it in place, terminals kept. The role enables lingering for the dev user, so herdr and hc
terminals keep running after the last SSH session ends, and turns off herdr's
background version check, as the image pins the version.

## Variables

| Variable                      | Default                                               | Description                                                                               |
|-------------------------------|-------------------------------------------------------|-------------------------------------------------------------------------------------------|
| `herdr_version`               | `0.9.5`                                               | herdr release, without the leading `v`                                                    |
| `herdr_checksums`             | `{x86_64: sha256:…, aarch64: sha256:…}`               | Checksum of the `herdr-linux-<arch>` binary                                               |
| `herdr_release_base_url`      | `https://github.com/herdrdev/herdr/releases/download` | Override for a mirror of the herdr releases                                               |
| `herdr_core_version`          | `0.1.22`                                              | herdr-core (`hc`) release                                                                 |
| `herdr_core_checksums`        | `{x86_64: sha256:…, aarch64: sha256:…}`               | Checksum of the `herdr-core-linux-<arch>.tar.gz` archive                                  |
| `herdr_core_release_base_url` | `https://releases.herdr.dev/core`                     | Override for a mirror of the herdr-core releases                                          |
| `herdr_user`                  | `{{ dev_user_name \| default('code') }}`              | User that lingers and whose herdr config is written                                       |
| `herdr_linger`                | `true`                                                | Enable lingering for `herdr_user`; false disables it                                      |
| `herdr_disable_version_check` | `true`                                                | Set `[update] version_check = false` in its config                                        |
| `herdr_core_user_install`     | `true`                                                | herdr-core belongs to `herdr_user` and follows the laptop; false links the pinned release |

## Where the releases come from

| Program           | Release                                                                      | Installed as                                                                                                                                |
|-------------------|------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------|
| herdr             | GitHub release `v<version>`, asset `herdr-linux-{x86_64,aarch64}`            | `/usr/local/bin/herdr`                                                                                                                      |
| herdr-core (`hc`) | `releases.herdr.dev/core/<version>/herdr-core-linux-{x86_64,aarch64}.tar.gz` | `/usr/local/lib/herdr-core/<version>/herdr-core`, the seed of `~/.local/bin/herdr-core`, which `/usr/local/bin/herdr-core` and `hc` link to |

herdr-core is not published as GitHub releases. Its static Linux builds are listed, with
their sha256, in `https://releases.herdr.dev/core/<version>/manifest.json`, which is what
its own installer reads. The role pins those checksums in its defaults rather than
reading them from the manifest at run time, so an artifact replaced on the server never
installs. Bumping a version means bumping its checksums with it.

Each herdr-core version gets its own directory, so a newer image keeps an older seed
next to its own.

## The dev user's herdr-core

hc updates itself only where it lives in `~/.local/bin`; a copy in a folder its user
cannot write counts as a package manager's, and `hc update` refuses it. So with
`herdr_core_user_install` (the default):

- `/usr/local/bin/herdr-core` and `/usr/local/bin/hc` link to
  `~herdr_user/.local/bin/herdr-core`. Every route reaches that copy, whatever the
  dotfiles do with the PATH: hc on a laptop running `herdr-core connect`, `hc` in a
  shell on the box, and herdr-autostop's `hc ls`. hc does not depend on the name it
  is started by.
- `/usr/local/libexec/herdr-core-seed` makes that copy at least the pinned release: it
  installs it when there is none, swaps it in when the copy is older (through
  `hc update --from` while a core runs, so the core restarts with its terminals), and
  keeps a newer one. The role runs it, and `herdr-core-seed.service` runs it at every
  boot, after the home is mounted, for a home volume from an older image.

The dev user has passwordless sudo through the `dev_user` role, so a binary it owns
gives it nothing new. With `herdr_core_user_install: false` the links point at the
pinned release, which nothing on the box can update; set it on a new host, as the role
leaves an earlier user copy and the seed unit in place.

## hc on other machines

hc on a Mac reaches this machine's core over SSH by running `herdr-core connect`, found
with `command -v herdr-core` and else in `~/.local/bin`. Both lead to the dev user's
copy, so `hc machine add` uses it and does not need `--install`.

## Lingering

`loginctl enable-linger` keeps the user's systemd manager running without a session, so
herdr and hc terminals survive logout, and user timers such as `chezmoi-update.timer`
keep firing. hc would try to enable it on its own, which an unprivileged user may not be
allowed to do. It does not keep anything running across a reboot.

## Updates

herdr-core follows the laptop: when the Herdr app or `hc machine update <box>` finds the
box's hc older, it copies its own release build there, checked against the release's
sha256, and restarts the core with every terminal kept. No new image is needed; a new
image only raises the floor that the seed keeps.

herdr itself is pinned: updating it means building a new image or re-running the role
with a new version and checksums.

- herdr checks herdr.dev for new versions in the background and announces them. The
  role sets `version_check = false` in the `[update]` section of
  `~/.config/herdr/config.toml`, touching no other key, and creates the file when it
  does not exist. Manual `herdr update` and the agent-detection manifest check
  (`manifest_check`) are left alone.
- `/usr/local/bin/herdr` belongs to root, so `herdr update` fails for the dev user
  rather than replacing it.

If the dotfiles manage herdr's `config.toml`, put `version_check = false` in it there and
set `herdr_disable_version_check: false`: chezmoi refuses to update a file changed
behind its back.

## Example

```yaml
- hosts: herdr
  become: true
  roles:
    - specsnl.specsops.dev_user
    - specsnl.specsops.herdr
```

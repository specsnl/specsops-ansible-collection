# specsnl.specsops.herdr

Installs [herdr](https://github.com/herdrdev/herdr), the terminal workspace for coding
agents, and [herdr-core](https://github.com/herdrdev/herdr-core) (`hc`), the terminals
it runs on, on Ubuntu 26.04 dev hosts. Both are pinned release binaries checked against
pinned checksums. The role enables lingering for the dev user, so herdr and hc
terminals keep running after the last SSH session ends, and turns off herdr's
background version check, as the image pins the version.

## Variables

| Variable                      | Default                                               | Description                                              |
|-------------------------------|-------------------------------------------------------|----------------------------------------------------------|
| `herdr_version`               | `0.9.5`                                               | herdr release, without the leading `v`                   |
| `herdr_checksums`             | `{x86_64: sha256:…, aarch64: sha256:…}`               | Checksum of the `herdr-linux-<arch>` binary              |
| `herdr_release_base_url`      | `https://github.com/herdrdev/herdr/releases/download` | Override for a mirror of the herdr releases              |
| `herdr_core_version`          | `0.1.22`                                              | herdr-core (`hc`) release                                |
| `herdr_core_checksums`        | `{x86_64: sha256:…, aarch64: sha256:…}`               | Checksum of the `herdr-core-linux-<arch>.tar.gz` archive |
| `herdr_core_release_base_url` | `https://releases.herdr.dev/core`                     | Override for a mirror of the herdr-core releases         |
| `herdr_user`                  | `{{ dev_user_name \| default('code') }}`              | User that lingers and whose herdr config is written      |
| `herdr_linger`                | `true`                                                | Enable lingering for `herdr_user`; false disables it     |
| `herdr_disable_version_check` | `true`                                                | Set `[update] version_check = false` in its config       |

## Where the releases come from

| Program           | Release                                                                      | Installed as                                                                                     |
|-------------------|------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------|
| herdr             | GitHub release `v<version>`, asset `herdr-linux-{x86_64,aarch64}`            | `/usr/local/bin/herdr`                                                                           |
| herdr-core (`hc`) | `releases.herdr.dev/core/<version>/herdr-core-linux-{x86_64,aarch64}.tar.gz` | `/usr/local/lib/herdr-core/<version>/herdr-core`, linked as `/usr/local/bin/herdr-core` and `hc` |

herdr-core is not published as GitHub releases. Its static Linux builds are listed, with
their sha256, in `https://releases.herdr.dev/core/<version>/manifest.json`, which is what
its own installer reads. The role pins those checksums in its defaults rather than
reading them from the manifest at run time, so an artifact replaced on the server never
installs. Bumping a version means bumping its checksums with it.

Each herdr-core version gets its own directory, so a core started from an older version
keeps its binary after an upgrade; it runs that version until `hc server restart` or a
reboot.

## hc on other machines

hc on a Mac reaches this machine's core over SSH by running `herdr-core connect`, found
with `command -v herdr-core` and else in `~/.local/bin`. The system install comes first
on the PATH, so `hc machine add` uses it and does not need `--install`.

When the Mac's hc is newer than the one in the image and too new to talk to it,
`hc machine add --install` copies hc from the Mac into `~/.local/bin`, but the system
herdr-core still comes first. Keep `herdr_core_version` at least as new as the hc on the
connecting machines, and bump it in the image instead.

## Lingering

`loginctl enable-linger` keeps the user's systemd manager running without a session, so
herdr and hc terminals survive logout, and user timers such as `chezmoi-update.timer`
keep firing. hc would try to enable it on its own, which an unprivileged user may not be
allowed to do. It does not keep anything running across a reboot.

## Updates

The image pins both versions, so updating means building a new image or re-running the
role with new versions and checksums:

- herdr checks herdr.dev for new versions in the background and announces them. The
  role sets `version_check = false` in the `[update]` section of
  `~/.config/herdr/config.toml`, touching no other key, and creates the file when it
  does not exist. Manual `herdr update` and the agent-detection manifest check
  (`manifest_check`) are left alone.
- hc has no background update; `hc update` is manual.

Both binaries belong to root, so `herdr update` and `hc update` fail for the dev user
rather than replacing them.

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

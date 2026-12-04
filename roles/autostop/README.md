# specsnl.specsops.autostop

`herdr-autostop`: a power-off the user controls, for dev hosts on Ubuntu 26.04. On
UpCloud Cloud Native plans a stopped server bills no CPU or RAM, so a forgotten box
should switch itself off. A guest power-off leaves the UpCloud server `stopped`.

The role installs the pinned [herdr-autostop](https://github.com/specsnl/herdr-autostop)
release binary to `/usr/local/bin/herdr-autostop` and a systemd timer that runs its check
every 5 minutes, writes the default mode once, and lets the dev user run exactly this
command as root through sudo. The command's own documentation and tests are in that
repository.

## Variables

| Variable                    | Default                                                       | Description                                                                  |
|-----------------------------|---------------------------------------------------------------|------------------------------------------------------------------------------|
| `autostop_version`          | `0.1.0`                                                       | herdr-autostop release to install                                            |
| `autostop_checksums`        | see `defaults/main.yml`                                       | `sha256:<hex>` of the release archive per architecture (`x86_64`, `aarch64`) |
| `autostop_release_base_url` | `https://github.com/specsnl/herdr-autostop/releases/download` | Override for a mirror of the releases                                        |
| `autostop_mode`             | `idle`                                                        | Mode of a new config: `off`, `idle` or `after`                               |
| `autostop_hours`            | `3`                                                           | Hours of a new config, 1–168                                                 |
| `autostop_user`             | `{{ dev_user_name \| default('code') }}`                      | User whose hc terminals count, and who may run the command as root           |

`autostop_mode` and `autostop_hours` only seed `/etc/herdr-autostop.conf`: the file is
written with `force: false`, so once it exists it belongs to the user and later runs
leave it alone.

## Modes

| Mode         | Powers off                                                                     |
|--------------|--------------------------------------------------------------------------------|
| `off`        | never                                                                          |
| `idle <N>h`  | after N hours without an SSH or mosh session and without a working hc terminal |
| `after <N>h` | N hours after boot, whatever is running                                        |

## Commands

```sh
herdr-autostop status               # mode, current activity, when it powers off
herdr-autostop status --json        # the same as one JSON object
herdr-autostop enable --idle 2h     # power off after 2 idle hours
herdr-autostop enable --after 8h    # power off 8 hours after boot
herdr-autostop disable              # never power off
herdr-autostop snooze 1h            # put the power-off back to an hour from now
```

`status` and `status --json` need no privileges. The others write `/etc/herdr-autostop.conf` or the state in
`/var/lib/herdr-autostop` and re-run themselves through `sudo`, which the sudoers entry
allows for `autostop_user` without a password. The entry names this command and nothing
else, and `sudo` resets the environment, so the paths the command reads cannot be
redirected. Every argument is checked: hours are whole numbers from 1 to 168.

## JSON status

`herdr-autostop status --json` is for scripts, such as a Herdr mod on a laptop that reads
it with `hc exec` and toggles with `sudo -n herdr-autostop enable|disable|snooze`. It runs
as the dev user without sudo and exits 0 in every mode, including with a missing or broken
config (which counts as `off`; the warning goes to stderr). stdout is one JSON object on
one line:

```json
{"version":1,"mode":"idle","hours":3,"activity":null,"deadline":1800010800,"snoozed_until":null,"warned_at":null,"now":1800000000}
```

These fields are a stable contract, exported for Go readers as the package
`github.com/specsnl/herdr-autostop/status`. Later versions only add fields; a change to
an existing one raises `version`. Times are epoch seconds.

| Field           | Type           | Meaning                                                                                                 |
|-----------------|----------------|---------------------------------------------------------------------------------------------------------|
| `version`       | number         | Contract version, `1`                                                                                   |
| `mode`          | string         | `off`, `idle` or `after`                                                                                |
| `hours`         | number \| null | The limit in hours; `null` when `off`                                                                   |
| `activity`      | string \| null | In `idle` mode, what keeps the machine up, e.g. `1 terminal session(s)`; `null` when idle or not `idle` |
| `deadline`      | number \| null | When it powers off; `null` when `off` or while activity holds it up                                     |
| `snoozed_until` | number \| null | The snooze, while it is in the future                                                                   |
| `warned_at`     | number \| null | When the power-off warning went out, since the last boot                                                |
| `now`           | number         | The machine's clock, to compare the times with                                                          |

`deadline` already includes a snooze and the 15 minutes a warning guarantees; the timer
acts on it within its 5-minute interval. The `activity` text is for display only.

## What counts as activity

In `idle` mode the check counts:

- **logins with a terminal**, from `who`: SSH with a pty, mosh (through utempter) and
  the console;
- **SSH sessions without a terminal**, the `sshd-session: <user>@notty` processes, which
  is how VS Code Remote-SSH and Zed remote connect. `who` does not list them;
- **hc terminals whose agent is `working`**, from `hc ls --json` run as `autostop_user`.
  Only local terminals count, not ones on other machines.

Two exceptions keep an idle box from looking busy:

- the SSH connection hc on a laptop keeps to this machine (it ends in `herdr-core
  connect`) does not count, as it stays up as long as the laptop is open;
- hc is only asked while the user's core runs, as an hc command would otherwise start
  one. No core means no terminals.

When hc does not answer, the check counts that as activity: a monitoring failure never
powers off a machine with work running. The idle clock starts at boot, or at the first
check after `enable --idle`, and restarts at every check that sees activity.

## The warning

15 minutes before the power-off the check warns with `wall` and, while the user's core
runs, a short-lived hc terminal named `herdr-autostop` that shows the message in Herdr.
A power-off always follows a warning at least 15 minutes old, so a check that comes late
(after a suspend, say) warns first. Activity, `snooze` or `disable` in the meantime
cancel it.

## Files

| Path                                       | Content                                                             |
|--------------------------------------------|---------------------------------------------------------------------|
| `/usr/local/bin/herdr-autostop`            | the binary, from the pinned release                                 |
| `/etc/herdr-autostop.conf`                 | `mode=` and `hours=`; written once by the role, then by the command |
| `/var/lib/herdr-autostop/`                 | `last-active`, `snooze-until`, `warned-at` (epoch seconds)          |
| `/etc/systemd/system/herdr-autostop.timer` | `OnBootSec=5min`, `OnUnitActiveSec=5min`                            |
| `/etc/sudoers.d/herdr-autostop`            | `<user> ALL=(root) NOPASSWD: /usr/local/bin/herdr-autostop`         |

A config the command cannot parse counts as `off`, so the machine is never powered off
because of a broken file. State from before the last boot is ignored.

## Releases

The archive is downloaded from the GitHub release and checked against the checksum
pinned in `autostop_checksums`, so a replaced artifact never installs. To move to a new
release, change `autostop_version` and both checksums together, from the release's
`checksums.txt`. A run with the pinned version installed downloads nothing; any other
binary at the path, such as the bash script of collection 0.9.0, is replaced.

## Tests

The command's tests, among them the ones of the earlier bash script, live in
[specsnl/herdr-autostop](https://github.com/specsnl/herdr-autostop). Molecule checks the
installed release: the version, replacing an earlier script, the timer, the sudoers
entry, `status --json`, and `enable`, `snooze` and `disable` through `sudo -n`.

## Containers

In a container, as during a Packer build, the timer is enabled but not started.
Detection follows the collection's convention; set `autostop_in_container` to override
it.

## Example

```yaml
- hosts: herdr
  become: true
  roles:
    - specsnl.specsops.dev_user
    - specsnl.specsops.herdr
    - specsnl.specsops.autostop
```

# specsnl.specsops.docker

Docker CE for dev hosts on Ubuntu 26.04. Projects bring their toolchains as containers,
so these hosts need the real Docker engine and the compose plugin. Podman stays the
platform runtime for Quadlet services; the two run side by side.

The role adds the Docker apt repository with a pinned signing key, installs Docker CE,
containerd and the buildx and compose plugins, writes `/etc/docker/daemon.json` with log
rotation, enables the service and adds existing users to the `docker` group.

## Variables

| Variable                   | Default                                         | Description                                        |
|----------------------------|-------------------------------------------------|----------------------------------------------------|
| `docker_repo_url`          | `https://download.docker.com/linux/ubuntu`      | Repository URL                                     |
| `docker_repo_key_url`      | `https://download.docker.com/linux/ubuntu/gpg`  | Repository signing key URL                         |
| `docker_repo_key_checksum` | `sha256:1500c1f5…`                              | Checksum the key file must match                   |
| `docker_repo_suite`        | `ansible_facts['distribution_release']`         | Repository suite, e.g. `resolute`                  |
| `docker_packages`          | `docker-ce`, `docker-ce-cli`, `containerd.io`,… | Packages to install, including the compose plugin  |
| `docker_users`             | `[]`                                            | Existing users to add to the `docker` group        |
| `docker_log_max_size`      | `10m`                                           | `max-size` of the json-file log driver             |
| `docker_log_max_file`      | `3`                                             | `max-file` of the json-file log driver             |
| `docker_daemon_options`    | `{}`                                            | Further `daemon.json` settings, merged recursively |

## The pinned key and repository

The key is downloaded to `/etc/apt/keyrings/docker.asc` only when it matches
`docker_repo_key_checksum`, so a key swapped on the server never becomes trusted. The
repository lives in `/etc/apt/sources.list.d/docker.sources`, signed by that key file
alone. Should Docker ever reissue its key, update the checksum after checking the new
key's fingerprint.

`docker_repo_suite` follows the host's release. Set it to an older codename when Docker
does not publish one for a new release yet.

## daemon.json

```json
{
  "log-driver": "json-file",
  "log-opts": {
    "max-file": "3",
    "max-size": "10m"
  }
}
```

`docker_daemon_options` is merged over this, so it can add keys or override the log
settings. A change restarts the daemon, which stops running containers unless
`live-restore` is set.

## Docker users

Membership of the `docker` group is root-equivalent: it reaches the daemon's socket. The
role only adds users that already exist and fails before installing anything when one
does not, so a typo never creates an account. Membership takes effect at the user's
next login.

## Containers

In a container, as during a Packer build, the service is enabled but not started.
Detection follows the collection's convention; set `docker_in_container` to override it.

## Example

```yaml
- hosts: herdr
  become: true
  roles:
    - specsnl.specsops.base
    - specsnl.specsops.podman
    - role: specsnl.specsops.docker
      vars:
        docker_users:
          - code
```

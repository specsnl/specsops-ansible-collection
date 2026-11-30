#!/bin/bash
# Unit tests for herdr-autostop: a fake clock and fake who, ps, pgrep and hc ls
# on PATH, so every decision runs without a real machine to power off.
#
#   bash test-herdr-autostop.sh path/to/herdr-autostop
#
# Run as a user other than root: the sudo re-run is only tested for one. The
# fakes live in a temp dir under $TMPDIR, which must allow executables.
set -u

[[ $# -eq 1 ]] || {
  echo "usage: $0 path/to/herdr-autostop" >&2
  exit 2
}
SCRIPT=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")

WORK=$(mktemp -d)
trap 'chmod -R u+w "$WORK"; rm -rf "$WORK"' EXIT
BIN=$WORK/bin
mkdir -p "$BIN"

# Every fake reads its answer from $FAKE and logs its call to $FAKE/calls.
fake() {
  printf '#!/bin/bash\necho "%s $*" >>"$FAKE/calls"\n%s\n' "$1" "$2" >"$BIN/$1"
  chmod +x "$BIN/$1"
}
fake date '
case $1 in
  +%s) cat "$FAKE/now" ;;
  -d) echo "${2#@}" ;;
  *) exit 1 ;;
esac'
fake who 'cat "$FAKE/who"'
fake ps 'cat "$FAKE/ps"'
fake pgrep '[[ -e $FAKE/core ]]'
fake timeout 'shift; exec "$@"'
fake hc '
case $1 in
  ls) [[ ! -e $FAKE/hc-fail ]] || exit 1; cat "$FAKE/hc-ls" ;;
  run) exit 0 ;;
esac'
fake wall 'exit 0'
fake systemctl 'exit 0'
fake sudo 'exit 0'
fake runuser 'exit 1'

# A noexec temp dir would quietly hand every call to the real commands.
if [[ $(PATH="$BIN:$PATH" command -v sudo) != "$BIN/sudo" ]]; then
  echo "the fakes in $BIN cannot run (noexec?); point TMPDIR elsewhere" >&2
  exit 2
fi

FAILS=0
TESTS=0
H=3600
T0=1800000000

# A fresh machine: config absent, booted an hour before T0, nobody logged in.
setup() {
  export FAKE=$WORK/case-$TESTS
  rm -rf "$FAKE"
  mkdir -p "$FAKE/state" "$FAKE/etc"
  echo "$T0" >"$FAKE/now"
  echo "$H.25 1000.00" >"$FAKE/uptime"
  : >"$FAKE/who" >"$FAKE/ps" >"$FAKE/calls"
  echo '{"terminals":[]}' >"$FAKE/hc-ls"
}

clock() {
  local up
  read -r up _ <"$FAKE/uptime"
  echo $(($(cat "$FAKE/now") + $1)) >"$FAKE/now"
  echo "$((${up%%.*} + $1)).00 1000.00" >"$FAKE/uptime"
}

run() {
  : >"$FAKE/calls"
  PATH="$BIN:$PATH" \
    HERDR_AUTOSTOP_CONF="$FAKE/etc/herdr-autostop.conf" \
    HERDR_AUTOSTOP_STATE_DIR="$FAKE/state" \
    HERDR_AUTOSTOP_UPTIME_FILE="$FAKE/uptime" \
    HERDR_AUTOSTOP_USER="$(id -un)" \
    "$SCRIPT" "$@" >"$FAKE/out" 2>"$FAKE/err"
  RC=$?
}

fail() {
  echo "  FAIL: $*"
  echo "    output: $(tr '\n' '|' <"$FAKE/out")"
  echo "    stderr: $(tr '\n' '|' <"$FAKE/err")"
  echo "    calls:  $(tr '\n' '|' <"$FAKE/calls")"
  FAILED=1
}
assert_rc() { [[ $RC -eq $1 ]] || fail "exit code $RC, expected $1"; }
assert_out() { grep -qE -- "$1" "$FAKE/out" || fail "output lacks /$1/"; }
assert_called() { grep -qE -- "$1" "$FAKE/calls" || fail "no call matching /$1/"; }
assert_not_called() { ! grep -qE -- "$1" "$FAKE/calls" || fail "unexpected call matching /$1/"; }
assert_state() { [[ $(cat "$FAKE/state/$1" 2>/dev/null) == "$2" ]] || fail "state $1 is '$(cat "$FAKE/state/$1" 2>/dev/null)', expected '$2'"; }
assert_no_state() { [[ ! -e $FAKE/state/$1 ]] || fail "state $1 exists"; }
# stdout must be exactly one JSON object, for which the jq filter holds.
assert_json() {
  [[ $(wc -l <"$FAKE/out") -eq 1 ]] || fail "stdout is not one line"
  jq -e 'type == "object"' "$FAKE/out" >/dev/null 2>&1 || fail "stdout is not a JSON object"
  jq -e "$1" "$FAKE/out" >/dev/null 2>&1 || fail "JSON does not satisfy: $1"
}
assert_conf() { grep -qx -- "$1" "$FAKE/etc/herdr-autostop.conf" || fail "config lacks '$1'"; }

t() {
  TESTS=$((TESTS + 1))
  FAILED=0
  setup
  "$1"
  if [[ $FAILED -eq 0 ]]; then
    echo "ok   $1"
  else
    echo "FAIL $1"
    FAILS=$((FAILS + 1))
  fi
}

conf() { printf 'mode=%s\nhours=%s\n' "$1" "$2" >"$FAKE/etc/herdr-autostop.conf"; }
powered_off() { assert_called '^systemctl poweroff'; }
not_powered_off() { assert_not_called '^systemctl'; }

test_status_without_config_is_off() {
  run status
  assert_rc 0
  assert_out '^mode: +off'
}

test_enable_idle_writes_config_and_starts_the_clock() {
  run enable --idle 2h
  assert_rc 0
  assert_conf mode=idle
  assert_conf hours=2
  assert_state last-active "$T0"
  assert_out 'idle 2h'
}

test_enable_after_accepts_bare_hours() {
  run enable --after 8
  assert_rc 0
  assert_conf mode=after
  assert_conf hours=8
}

test_enable_rejects_bad_input() {
  conf idle 3
  local args
  for args in "--idle 0h" "--idle 169h" "--idle abc" "--idle -1h" "--sometimes 2h" "--idle" "--idle 2h extra"; do
    # shellcheck disable=SC2086
    run enable $args
    assert_rc 2
  done
  assert_conf mode=idle
  assert_conf hours=3
}

test_disable_keeps_the_hours() {
  conf idle 5
  run disable
  assert_rc 0
  assert_conf mode=off
  assert_conf hours=5
}

test_off_never_powers_off() {
  conf off 3
  echo $((T0 - 100 * H)) >"$FAKE/state/last-active"
  clock $((100 * H))
  run check
  assert_rc 0
  not_powered_off
  assert_not_called '^wall'
}

test_broken_config_counts_as_off() {
  printf 'mode=sometimes\nhours=1\n' >"$FAKE/etc/herdr-autostop.conf"
  clock $((10 * H))
  run check
  assert_rc 0
  not_powered_off
  run status
  assert_out '^mode: +off'
}

test_idle_first_check_starts_the_clock() {
  conf idle 3
  run check
  assert_rc 0
  assert_state last-active "$T0"
  not_powered_off
  assert_not_called '^wall'
}

test_idle_quiet_before_the_warning_window() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  clock $((2 * H + 44 * 60))
  run check
  assert_not_called '^wall'
  not_powered_off
}

test_idle_warns_fifteen_minutes_ahead() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  touch "$FAKE/core"
  clock $((2 * H + 45 * 60))
  run check
  assert_called '^wall herdr-autostop: this machine powers off at'
  assert_called '^hc run --bg .*--name herdr-autostop'
  assert_state warned-at $((T0 + 2 * H + 45 * 60))
  not_powered_off
}

test_idle_powers_off_after_the_warning() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  clock $((2 * H + 45 * 60))
  run check
  clock $((10 * 60))
  run check
  not_powered_off
  clock $((5 * 60))
  run check
  powered_off
  assert_no_state warned-at
}

test_late_check_warns_before_powering_off() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  clock $((5 * H))
  run check
  assert_called '^wall'
  not_powered_off
  clock $((15 * 60))
  run check
  powered_off
}

test_tty_session_is_activity() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  echo "$T0" >"$FAKE/state/warned-at"
  echo 'code     pts/0        2027-01-15 08:00 (mosh [1234])' >"$FAKE/who"
  clock $((5 * H))
  run check
  not_powered_off
  assert_state last-active $((T0 + 5 * H))
  assert_no_state warned-at
}

test_ssh_without_a_terminal_is_activity() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  cat >"$FAKE/ps" <<'EOF'
    1     0 /sbin/init
  500     1 sshd: /usr/sbin/sshd -D [listener] 0 of 10-100 startups
  700   500 sshd-session: code [priv]
  701   700 sshd-session: code@notty
  702   701 bash
  703   702 /home/code/.vscode-server/bin/abc/node server.js
EOF
  clock $((5 * H))
  run check
  not_powered_off
  assert_state last-active $((T0 + 5 * H))
}

test_hc_connection_from_another_machine_is_not_activity() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  cat >"$FAKE/ps" <<'EOF'
    1     0 /sbin/init
  500     1 sshd: /usr/sbin/sshd -D [listener] 0 of 10-100 startups
  800   500 sshd-session: code [priv]
  801   800 sshd-session: code@notty
  802   801 /usr/local/bin/herdr-core connect
  900   500 sshd-session: code [priv]
EOF
  clock $((3 * H))
  run check
  assert_called '^wall'
  assert_state last-active "$T0"
}

test_working_hc_terminal_is_activity() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  touch "$FAKE/core"
  echo '{"terminals":[{"address":"t1","status":"idle"},{"address":"t2","status":"working"}]}' >"$FAKE/hc-ls"
  clock $((5 * H))
  run check
  assert_called '^hc ls --json'
  not_powered_off
  assert_state last-active $((T0 + 5 * H))
}

test_idle_remote_and_own_terminals_are_not_activity() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  touch "$FAKE/core"
  echo '{"terminals":[{"address":"t1","status":"idle"},{"address":"t2","status":"done"},{"address":"t3"},
    {"address":"box/t4","status":"working"},{"address":"t5","name":"herdr-autostop","status":"working"}]}' >"$FAKE/hc-ls"
  clock $((3 * H))
  run check
  assert_called '^wall'
  assert_state last-active "$T0"
}

test_hc_not_answering_is_activity() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  touch "$FAKE/core" "$FAKE/hc-fail"
  clock $((5 * H))
  run check
  not_powered_off
  assert_not_called '^wall'
  assert_state last-active $((T0 + 5 * H))
}

test_no_core_means_hc_is_not_asked() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  clock $((3 * H))
  run check
  assert_not_called '^hc '
  assert_called '^wall'
}

test_snooze_puts_the_power_off_back() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  clock $((2 * H + 50 * 60))
  run check
  assert_called '^wall'
  run snooze 1h
  assert_rc 0
  assert_state snooze-until $((T0 + 3 * H + 50 * 60))
  assert_no_state warned-at
  clock $((20 * 60))
  run check
  not_powered_off
  assert_not_called '^wall'
  clock $((30 * 60))
  run check
  assert_called '^wall'
  clock $((15 * 60))
  run check
  powered_off
}

test_snooze_rejects_bad_hours() {
  conf idle 3
  run snooze 0h
  assert_rc 2
  assert_no_state snooze-until
}

test_after_counts_from_boot_regardless_of_activity() {
  conf after 8
  echo 'code     pts/0        2027-01-15 08:00 (192.0.2.1)' >"$FAKE/who"
  # Booted an hour before T0: the deadline is T0 + 7h.
  clock $((6 * H + 44 * 60))
  run check
  assert_not_called '^wall'
  clock $((60))
  run check
  assert_called '^wall'
  clock $((15 * 60))
  run check
  powered_off
}

test_activity_from_before_the_boot_is_ignored() {
  conf idle 3
  # Last active two days ago, then powered off; booted an hour ago.
  echo $((T0 - 48 * H)) >"$FAKE/state/last-active"
  run check
  assert_not_called '^wall'
  not_powered_off
  run status
  assert_out "power-off: $((T0 - H + 3 * H))"
}

test_warning_from_before_the_boot_is_ignored() {
  conf after 2
  echo $((T0 - 48 * H)) >"$FAKE/state/warned-at"
  # Deadline is T0 + 1h; a stale warning must not skip the fresh one.
  clock $((H))
  run check
  not_powered_off
  assert_called '^wall'
}

test_status_shows_activity_and_deadline() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  run status
  assert_rc 0
  assert_out '^mode: +idle 3h'
  assert_out '^activity: none'
  assert_out "^power-off: $((T0 + 3 * H))"
  echo 'code     pts/0        2027-01-15 08:00 (192.0.2.1)' >"$FAKE/who"
  run status
  assert_out '^activity: 1 terminal session'
}

test_write_without_permission_reruns_through_sudo() {
  conf idle 3
  chmod 0555 "$FAKE/state"
  run enable --after 4h
  assert_called "^sudo -- $SCRIPT enable --after 4h"
  assert_conf mode=idle
  run status
  assert_not_called '^sudo'
  chmod 0755 "$FAKE/state"
}

test_json_off() {
  conf off 5
  echo $((T0 - 100)) >"$FAKE/state/warned-at"
  run status --json
  assert_rc 0
  assert_json '. == {version: 1, mode: "off", hours: null, activity: null, deadline: null, snoozed_until: null, warned_at: null, now: '"$T0"'}'
}

test_json_without_config_is_off() {
  run status --json
  assert_rc 0
  assert_json '.mode == "off" and .hours == null and .deadline == null'
}

test_json_broken_config_is_off_with_clean_stdout() {
  printf 'mode=sometimes\nhours=1\n' >"$FAKE/etc/herdr-autostop.conf"
  run status --json
  assert_rc 0
  assert_json '.mode == "off"'
  grep -q "ignoring" "$FAKE/err" || fail "no warning on stderr"
}

test_json_idle_without_activity() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  run status --json
  assert_rc 0
  assert_json '. == {version: 1, mode: "idle", hours: 3, activity: null, deadline: '"$((T0 + 3 * H))"', snoozed_until: null, warned_at: null, now: '"$T0"'}'
}

test_json_idle_with_activity() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  echo 'code     pts/0        2027-01-15 08:00 (192.0.2.1)' >"$FAKE/who"
  touch "$FAKE/core"
  echo '{"terminals":[{"address":"t1","status":"working"}]}' >"$FAKE/hc-ls"
  run status --json
  assert_rc 0
  assert_json '.mode == "idle" and .deadline == null and (.activity | test("1 terminal session")) and (.activity | test("1 working hc terminal"))'
}

test_json_idle_snoozed() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  echo $((T0 + 5 * H)) >"$FAKE/state/snooze-until"
  run status --json
  assert_rc 0
  assert_json '.snoozed_until == '"$((T0 + 5 * H))"' and .deadline == '"$((T0 + 5 * H))"' and .warned_at == null'
}

test_json_past_snooze_is_null() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  echo $((T0 - 60)) >"$FAKE/state/snooze-until"
  run status --json
  assert_json '.snoozed_until == null and .deadline == '"$((T0 + 3 * H))"
}

test_json_idle_warned() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  clock $((3 * H))
  run check
  assert_called '^wall'
  local warned=$((T0 + 3 * H))
  run status --json
  assert_rc 0
  assert_json '.warned_at == '"$warned"' and .deadline == '"$((warned + 900))"' and .now == '"$warned"
}

test_json_warning_from_before_the_boot_is_null() {
  conf after 8
  echo $((T0 - 48 * H)) >"$FAKE/state/warned-at"
  run status --json
  assert_json '.warned_at == null'
}

test_json_after_ignores_activity() {
  conf after 8
  echo 'code     pts/0        2027-01-15 08:00 (192.0.2.1)' >"$FAKE/who"
  run status --json
  assert_rc 0
  # Booted an hour before T0.
  assert_json '. == {version: 1, mode: "after", hours: 8, activity: null, deadline: '"$((T0 + 7 * H))"', snoozed_until: null, warned_at: null, now: '"$T0"'}'
}

test_json_activity_does_not_echo_who_output() {
  conf idle 3
  # A count, never the login lines themselves, so nothing from who reaches the JSON.
  printf 'a "quoted" \\ line\n' >"$FAKE/who"
  run status --json
  assert_rc 0
  assert_json '.activity == "1 terminal session(s)"'
}

test_json_needs_no_write_access() {
  conf idle 3
  echo "$T0" >"$FAKE/state/last-active"
  chmod 0555 "$FAKE/state" "$FAKE/etc"
  run status --json
  assert_rc 0
  assert_not_called '^sudo'
  assert_json '.mode == "idle"'
  chmod 0755 "$FAKE/state" "$FAKE/etc"
}

test_status_rejects_unknown_arguments() {
  conf idle 3
  run status --yaml
  assert_rc 2
  run status --json extra
  assert_rc 2
}

if [[ $(id -u) -eq 0 ]]; then
  echo "run these tests as a user other than root" >&2
  exit 2
fi

for name in $(declare -F | awk '{print $3}' | grep '^test_'); do
  t "$name"
done

echo "$((TESTS - FAILS))/$TESTS passed"
[[ $FAILS -eq 0 ]]

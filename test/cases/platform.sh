# shellcheck shell=bash
# Area: platform - rule 68, the CLI refuses to run outside Linux and WSL.

MSG_DARWIN="claude-pm: error: macOS not supported yet; claude-pm runs on Linux and WSL only"

msg_generic() {
  printf '%s' "claude-pm: error: unsupported operating system '$1'; claude-pm runs on Linux and WSL only"
}

# Commands exercised under every unsupported system; an empty line is "no arguments".
platform_command_lines() {
  cat <<'LINES'

help
--help
--version
__accounts
run
run work
work
wrok
add work
adopt x /tmp/d
list
use
pin
unpin
which
env work
exec work -- env
exec -- env
exec -- sh
@WRAPPER@ -p
share
remove work -y
doctor
init bash
init vscode
update
uninstall
uninstall --purge -y
LINES
}

# platform_seed: state on disk, created without the CLI.
platform_seed() {
  mkdir -p -- "$HOME/.local/share/claude-pm/accounts/work" "$HOME/dev/client-claude" "$HOME/.config/claude-pm"
  ln -s -- "$HOME/dev/client-claude" "$HOME/.local/share/claude-pm/accounts/client"
  printf '%s\n' "default=work" >"$HOME/.config/claude-pm/config"
  printf '%s\n' "work" >"$HOME/.claude-account"
  copy_cli
}

# platform_refuses <expected stderr>: every command refuses with that stderr.
platform_refuses() {
  local want=$1 line n=0 check_log=${2:-yes}
  platform_seed
  snapshot_tree "$HOME"
  while IFS= read -r line; do
    n=$((n + 1))
    : >"$UNAME_LOG"
    set -f
    # shellcheck disable=SC2086
    set -- $line
    set +f
    if [ "${1-}" = @WRAPPER@ ]; then
      shift
      set -- "$SANDBOX_BIN/sh" ${1+"$@"}
    fi
    cli_copy ${1+"$@"}
    [ "$CODE" = 1 ] || fail "[$line] expected exit 1, got $CODE
$(_show)"
    [ "$ERR" = "$want" ] || fail "[$line] stderr differs
expected: [$want]
$(_show)"
    assert_out_empty
    assert_tree_unchanged "$HOME"
    assert_claude_not_called
    assert_no_net
    if [ "$check_log" = yes ]; then
      assert_uname_called
    fi
  done < <(platform_command_lines)
  [ "$n" -gt 20 ] || fail "command list was not exercised ($n)"
}

test_platform_darwin() {
  fake_uname Darwin
  platform_refuses "$MSG_DARWIN"
}

test_platform_freebsd() {
  fake_uname FreeBSD
  platform_refuses "$(msg_generic FreeBSD)"
}

test_platform_mingw() {
  fake_uname MINGW64_NT-10.0
  platform_refuses "$(msg_generic MINGW64_NT-10.0)"
}

test_platform_cygwin() {
  fake_uname CYGWIN_NT-10.0
  platform_refuses "$(msg_generic CYGWIN_NT-10.0)"
}

test_platform_empty_uname_is_unknown() {
  fake_uname ""
  platform_refuses "$(msg_generic unknown)"
}

test_platform_failing_uname_is_unknown() {
  fake_uname --fail
  platform_refuses "$(msg_generic unknown)"
}

test_platform_missing_uname_is_unknown() {
  sandbox_without uname
  platform_refuses "$(msg_generic unknown)" nolog
}

test_platform_name_has_no_control_chars() {
  fake_uname $'Free\001BSD\033[31m'
  cli --version
  assert_code 1
  assert_out_empty
  assert_err_eq "$(msg_generic 'FreeBSD[31m')"
}

test_platform_linux_continues() {
  fake_uname Linux
  cli --version
  assert_code 0
  assert_out_eq "claude-pm $(repo_version)"
  assert_uname_called
}

test_platform_empty_home_reports_platform_first() {
  local saved=$HOME
  fake_uname Darwin
  copy_cli
  HOME=
  export HOME
  cli_copy --version
  HOME=$saved
  export HOME
  assert_code 1
  assert_err_eq "$MSG_DARWIN"
}

test_platform_empty_home_on_linux_reports_home() {
  fake_uname Linux
  HOME='' cli --version
  assert_code 1
  assert_err_eq "claude-pm: error: HOME is not set"
}

# shellcheck shell=bash
# Area: cli - help, version, dispatch, colors and message prefixes.

ESC=$(printf '\033')

test_cli_help_forms_are_identical() {
  local first
  cli help
  assert_code 0
  assert_no_err
  first=$OUT
  cli -h
  assert_code 0
  [ "$OUT" = "$first" ] || fail "-h differs from help"
  cli --help
  assert_code 0
  [ "$OUT" = "$first" ] || fail "--help differs from help"
}

test_cli_help_content() {
  cli --help
  assert_out_has "Usage:"
  assert_out_has "Choosing the account:"
  assert_out_has "Examples:"
  assert_out_has ".claude-account"
  assert_out_has "CLAUDE_PM_ACCOUNT"
  assert_out_has "claude-pm use"
  assert_out_has "5. main"
  assert_out_has "claude-pm work -- -p"
  assert_out_has "exec [name] -- <cmd> [args...]"
  assert_out_has "/path/to/claude [args...]"
  assert_out_has "claude-pm init vscode"
  assert_out_has "init <bash|zsh|fish|vscode> [--wrapper]"
  assert_out_has "1. an account chosen by name in a parent claude-pm"
  assert_out_has "drop the account chosen in a parent claude-pm"
  assert_out_has "claude-pm exec -- nvim"
  local c
  for c in run add adopt login logout status list use pin unpin which env exec share remove doctor init update uninstall; do
    assert_out_has "  $c"
  done
  assert_claude_not_called
}

test_cli_version() {
  local v
  v=$(repo_version)
  [ -n "$v" ] || fail "VERSION line not found"
  cli --version
  assert_code 0
  assert_out_eq "claude-pm $v"
  assert_no_err
}

test_cli_unknown_command_is_usage_error() {
  cli wrok
  assert_code 2
  assert_out_empty
  assert_err_eq "claude-pm: error: unknown command or account: 'wrok' (see: claude-pm help, claude-pm list)"
  assert_claude_not_called
}

test_cli_unknown_command_strips_control_chars() {
  cli $'wr\033ok'
  assert_code 2
  assert_err_eq "claude-pm: error: unknown command or account: 'wrok' (see: claude-pm help, claude-pm list)"
}

test_cli_home_unset_is_runtime_error() {
  HOME='' cli --version
  assert_code 1
  assert_out_empty
  assert_err_eq "claude-pm: error: HOME is not set"
}

test_cli_no_ansi_without_tty() {
  unset NO_COLOR
  cli wrok
  case $ERR in *"$ESC"*) fail "stderr has ANSI escapes without a TTY" ;; esac
  cli --version
  case $OUT in *"$ESC"*) fail "stdout has ANSI escapes without a TTY" ;; esac
}

test_cli_no_color_disables_color_on_tty() {
  NO_COLOR=1
  run_tty "$REPO/bin/claude-pm" wrok
  case $OUT in *"$ESC"*) fail "NO_COLOR set but output has escapes" ;; esac
  assert_err_has "claude-pm: error: unknown command or account: 'wrok'"
}

test_cli_term_dumb_disables_color_on_tty() {
  unset NO_COLOR
  TERM=dumb
  run_tty "$REPO/bin/claude-pm" wrok
  case $OUT in *"$ESC"*) fail "TERM=dumb but output has escapes" ;; esac
}

test_cli_color_on_tty() {
  unset NO_COLOR
  run_tty "$REPO/bin/claude-pm" wrok
  case $OUT in
    *"${ESC}[31merror${ESC}[0m"*) ;;
    *) fail "expected a red 'error' on a TTY, got: $OUT" ;;
  esac
}

test_cli_empty_no_color_still_colors_on_tty() {
  export NO_COLOR=
  run_tty "$REPO/bin/claude-pm" wrok
  case $OUT in *"${ESC}[31m"*) ;; *) fail "empty NO_COLOR should not disable color" ;; esac
}

test_cli_run_wrok_is_1_and_wrok_is_2_without_claude() {
  cli wrok
  assert_code 2
  cli run wrok
  assert_code 1
  assert_claude_not_called
}

test_cli_dash_argument_becomes_run() {
  cli --continue
  assert_code 0
  assert_out_has "CONFIG=<unset> ACCOUNT=main ARGS=[--continue]"
}

test_cli_no_arguments_uses_main() {
  cli
  assert_code 0
  assert_out_has "CONFIG=<unset> ACCOUNT=main ARGS="
}

test_cli_account_shortcut_with_arguments() {
  cli add work
  cli work -p "a b"
  assert_code 0
  assert_out_has "ACCOUNT=work"
  assert_claude_args -p "a b"
}

test_cli_banner_and_color_on_tty() {
  unset NO_COLOR
  run_tty "$REPO/bin/claude-pm"
  assert_code 0
  assert_out_has "[claude-pm] account: main"
}

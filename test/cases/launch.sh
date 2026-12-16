# shellcheck shell=bash
# Area: launch - run, shortcut, login, logout, status, exec (rules 26, 27, 28, 31, 37, 49).

test_launch_run_exports_account_and_canonical_dir() {
  cli add work
  cli run work
  assert_code 0
  assert_out_has "CONFIG=$HOME/.local/share/claude-pm/accounts/work ACCOUNT=work ARGS="
  assert_no_err
}

test_launch_canonical_dir_through_symlinked_xdg() {
  mkdir -p -- "$HOME/real data"
  ln -s -- "$HOME/real data" "$HOME/linked"
  XDG_DATA_HOME=$HOME/linked
  export XDG_DATA_HOME
  cli add work
  cli run work
  assert_out_has "CONFIG=$HOME/real data/claude-pm/accounts/work ACCOUNT=work"
}

test_launch_main_has_no_config_dir() {
  CLAUDE_CONFIG_DIR=$HOME/other CLAUDE_PM_ACCOUNT=x cli run main
  assert_code 0
  assert_out_has "CONFIG=<unset> ACCOUNT=main ARGS="
}

test_launch_default_to_main() {
  cli run
  assert_code 0
  assert_out_has "CONFIG=<unset> ACCOUNT=main"
}

test_launch_args_with_spaces_pass_through() {
  cli run -- "prompt com espaco" -p
  assert_code 0
  assert_claude_args "prompt com espaco" -p
}

test_launch_double_dash_equals_plain() {
  cli add work
  cli run work --continue
  assert_claude_args --continue
  cli run work -- --continue
  assert_claude_args --continue
}

test_launch_name_then_double_dash_keeps_second_dash_dash() {
  cli add work
  cli run work -- -- x
  assert_claude_args -- x
}

test_launch_run_without_name_forwards_flags() {
  cli run --continue
  assert_code 0
  assert_claude_args --continue
}

test_launch_exit_code_of_claude() {
  FAKE_CLAUDE_EXIT=7
  export FAKE_CLAUDE_EXIT
  cli run
  assert_code 7
}

test_launch_run_unknown_account_is_1_without_claude() {
  cli run wrok
  assert_code 1
  assert_out_empty
  assert_err_eq "claude-pm: error: account 'wrok' does not exist; create it with 'claude-pm add wrok' or see the accounts with 'claude-pm list'"
  assert_claude_not_called
}

test_launch_run_invalid_name_is_2() {
  cli run Work
  assert_code 2
  assert_claude_not_called
}

test_launch_resolved_missing_account_is_1() {
  cli use main
  printf 'default=ghost\n' >"$HOME/.config/claude-pm/config"
  cli run
  assert_code 1
  assert_err_has "account 'ghost' from config"
  assert_claude_not_called
  CLAUDE_PM_ACCOUNT=ghost2 cli run
  assert_code 1
  assert_err_has "account 'ghost2' from CLAUDE_PM_ACCOUNT does not exist"
  printf 'ghost3\n' >"$HOME/.claude-account"
  cli run
  assert_code 1
  assert_err_has "account 'ghost3' from pin"
  assert_claude_not_called
}

test_launch_resolution_picks_pin() {
  cli add work
  cli add other
  cli use other
  printf 'work\n' >"$HOME/.claude-account"
  cli run
  assert_out_has "ACCOUNT=work"
}

test_launch_shortcut_runs_account() {
  cli add work
  cli work --continue
  assert_code 0
  assert_out_has "ACCOUNT=work"
  assert_claude_args --continue
  cli work -- -p "a b"
  assert_claude_args -p "a b"
}

test_launch_shortcut_main() {
  cli main -p x
  assert_code 0
  assert_out_has "CONFIG=<unset> ACCOUNT=main"
  assert_claude_args -p x
}

test_launch_shortcut_unknown_is_2() {
  cli wrok
  assert_code 2
  assert_claude_not_called
}

test_launch_login_logout_status() {
  cli add work
  cli login work
  assert_code 0
  assert_claude_args auth login
  cli logout work
  assert_claude_args auth logout
  cli status work
  assert_claude_args auth status --text
  cli status work --json
  assert_claude_args auth status --text --json
  cli login work -- --email a@b.c
  assert_claude_args auth login --email a@b.c
  assert_out_has "CONFIG=$HOME/.local/share/claude-pm/accounts/work ACCOUNT=work"
}

test_launch_login_resolves_without_name() {
  cli add work
  cli use work
  cli login
  assert_claude_args auth login
  assert_out_has "ACCOUNT=work"
  cli login ghost
  assert_code 1
}

test_launch_exec_inherits_environment() {
  cli add work
  # shellcheck disable=SC2016 # single quotes intentional: the inner sh must expand the variables
  cli exec work -- sh -c 'printf "%s|%s\n" "$CLAUDE_CONFIG_DIR" "$CLAUDE_PM_ACCOUNT"'
  assert_code 0
  assert_out_eq "$HOME/.local/share/claude-pm/accounts/work|work"
  # shellcheck disable=SC2016 # single quotes intentional: the inner sh must expand the variables
  cli exec work sh -c 'printf "%s|%s\n" "${CLAUDE_CONFIG_DIR-unset}" "$CLAUDE_PM_ACCOUNT"'
  assert_out_eq "$HOME/.local/share/claude-pm/accounts/work|work"
  # shellcheck disable=SC2016 # single quotes intentional: the inner sh must expand the variables
  cli exec main -- sh -c 'printf "%s|%s\n" "${CLAUDE_CONFIG_DIR-unset}" "$CLAUDE_PM_ACCOUNT"'
  assert_out_eq "unset|main"
  assert_claude_not_called
}

test_launch_exec_exit_code() {
  cli exec main -- sh -c 'exit 5'
  assert_code 5
}

test_launch_exec_usage_errors_are_2() {
  cli exec
  assert_code 2
  cli exec work
  assert_code 2
  cli exec work --
  assert_code 2
  cli exec --
  assert_code 2
  cli exec -x
  assert_code 2
  assert_err_has "usage: claude-pm exec <name> [--] <command> [args...] | exec -- <command> [args...]"
  cli exec Bad -- sh
  assert_code 2
}

test_launch_exec_without_name_uses_pin() {
  cli add work
  mkdir -p -- "$HOME/p/sub"
  printf '%s\n' work >"$HOME/p/.claude-account"
  cd "$HOME/p/sub" || fail "cd"
  # shellcheck disable=SC2016 # the inner sh expands it
  cli exec -- sh -c 'printf "%s|%s" "$CLAUDE_PM_ACCOUNT" "${CLAUDE_PM_CHOSEN-<unset>}"'
  assert_code 0
  assert_out_eq "work|<unset>"
}

test_launch_exec_without_name_uses_main_and_creates_nothing() {
  snapshot_tree "$HOME"
  # shellcheck disable=SC2016 # the inner sh expands it
  cli exec -- sh -c 'printf "%s|%s" "$CLAUDE_PM_ACCOUNT" "${CLAUDE_CONFIG_DIR-unset}"'
  assert_code 0
  assert_out_eq "main|unset"
  assert_tree_unchanged "$HOME"
}

test_launch_exec_name_beats_pin() {
  cli add work
  cli add other
  mkdir -p -- "$HOME/p"
  printf '%s\n' other >"$HOME/p/.claude-account"
  cd "$HOME/p" || fail "cd"
  # shellcheck disable=SC2016 # the inner sh expands it
  cli exec work -- sh -c 'printf "%s" "$CLAUDE_PM_ACCOUNT"'
  assert_out_eq "work"
}

test_launch_exec_without_name_unknown_command_is_1() {
  cli exec -- no-such-command-xyz
  assert_code 1
  assert_err_has "command not found: no-such-command-xyz"
  cli exec -- ./nothing
  assert_code 1
}

test_launch_exec_unknown_account_or_command_is_1() {
  cli exec ghost -- sh
  assert_code 1
  cli add work
  cli exec work -- no-such-command-xyz
  assert_code 1
  assert_err_has "command not found: no-such-command-xyz"
  cli exec work -- ./nothing
  assert_code 1
}

test_launch_exec_warns_credentials() {
  cli add work
  ANTHROPIC_API_KEY=sk-secret cli exec work -- sh -c 'exit 0'
  assert_code 0
  assert_err_has "warning: ANTHROPIC_API_KEY is set and takes precedence over the login of account 'work'"
}

test_launch_claude_absent_is_1_but_other_commands_work() {
  PATH=$SANDBOX_BIN
  export PATH
  cli add work
  assert_code 0
  cli run work
  assert_code 1
  assert_err_eq "claude-pm: error: claude not found in PATH"
  cli login work
  assert_code 1
  cli status work
  assert_code 1
  cli use work
  assert_code 0
  cli pin work
  assert_code 0
  cli list
  assert_code 0
  cli env work
  assert_code 0
  cli which
  assert_code 0
}

test_launch_rule27_warns_with_ignored_value() {
  cli add work
  CLAUDE_CONFIG_DIR=/elsewhere cli run work
  assert_code 0
  assert_err_eq "claude-pm: warning: ignoring CLAUDE_CONFIG_DIR=/elsewhere set outside claude-pm; using account 'work'"
  assert_out_has "CONFIG=$HOME/.local/share/claude-pm/accounts/work ACCOUNT=work"
  CLAUDE_CONFIG_DIR=/elsewhere cli run main
  assert_err_has "using account 'main'"
  assert_out_has "CONFIG=<unset>"
}

test_launch_rule27_applies_to_auth_and_exec() {
  cli add work
  CLAUDE_CONFIG_DIR=/elsewhere cli login work
  assert_err_has "ignoring CLAUDE_CONFIG_DIR=/elsewhere"
  CLAUDE_CONFIG_DIR=/elsewhere cli exec work -- sh -c 'exit 0'
  assert_err_has "ignoring CLAUDE_CONFIG_DIR=/elsewhere"
}

test_launch_rule27_no_warning_when_account_var_set() {
  cli add work
  CLAUDE_CONFIG_DIR=/elsewhere CLAUDE_PM_ACCOUNT=work cli run work
  assert_code 0
  assert_no_err
}

test_launch_rule27_strips_control_chars() {
  cli add work
  CLAUDE_CONFIG_DIR=$'/a\033b' cli run work
  assert_err_has "CLAUDE_CONFIG_DIR=/ab set"
}

test_launch_rule49_warns_each_variable_without_value() {
  local v
  for v in CLAUDE_CODE_OAUTH_TOKEN ANTHROPIC_AUTH_TOKEN ANTHROPIC_API_KEY ANTHROPIC_PROFILE \
    CLAUDE_CODE_USE_BEDROCK CLAUDE_CODE_USE_VERTEX CLAUDE_CODE_USE_FOUNDRY; do
    env_run "$v" cli run
    assert_code 0
    assert_err_eq "claude-pm: warning: $v is set and takes precedence over the login of account 'main'"
    case $ERR in *s3cr3t*) fail "$v value leaked" ;; esac
  done
}

# env_run <VAR> cli args: runs with VAR=s3cr3t.
env_run() {
  local v=$1
  shift
  export "$v=s3cr3t"
  "$@"
  unset "$v"
}

test_launch_rule49_empty_variable_is_silent_and_several_warn() {
  ANTHROPIC_API_KEY='' cli run
  assert_no_err
  ANTHROPIC_API_KEY=a ANTHROPIC_PROFILE=b cli run
  assert_err_has "ANTHROPIC_API_KEY is set"
  assert_err_has "ANTHROPIC_PROFILE is set"
}

test_launch_banner_only_on_tty() {
  cli add work
  cli run work
  assert_no_err
  run_tty "$REPO/bin/claude-pm" run work
  assert_code 0
  assert_out_has "[claude-pm] account: work"
}

test_launch_broken_adopted_account_is_1() {
  mkdir -p -- "$HOME/.local/share/claude-pm/accounts"
  ln -s -- "$HOME/gone" "$HOME/.local/share/claude-pm/accounts/dead"
  cli run dead
  assert_code 1
  assert_err_eq "claude-pm: error: adopted directory for 'dead' is missing: $HOME/gone"
  cli login dead
  assert_code 1
  cli exec dead -- sh -c 'exit 0'
  assert_code 1
  assert_claude_not_called
  cli list
  assert_code 0
}

test_launch_exported_function_claude_is_ignored() {
  # shellcheck disable=SC2329 # never called directly: exported to check the launch ignores it
  claude() { printf '%s\n' "FUNCTION CLAUDE"; }
  export -f claude
  cli run -- x
  assert_code 0
  case $OUT in *FUNCTION*) fail "the exported function was used" ;; esac
  assert_claude_args x
}

test_launch_never_touches_main_dir() {
  mkdir -p -- "$HOME/.claude"
  printf '{}\n' >"$HOME/.claude.json"
  cli add work
  snapshot_tree "$HOME/.claude"
  cli run work
  cli run main
  assert_tree_unchanged "$HOME/.claude"
}

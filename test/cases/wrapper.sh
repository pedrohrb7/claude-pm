# shellcheck shell=bash
# Area: wrapper - '<claude-pm> <absolute path> [args]', for an editor that starts the claude binary (rules 8 to 17).

WRAP_PREFIX="claude-pm: error: "

wrap_pin() {
  mkdir -p -- "$1"
  printf '%s\n' "$2" >"$1/.claude-account"
}

# wrap_out <args...>: the stdout the fake binary prints for these args.
wrap_out() {
  local a args=
  for a in "$@"; do
    args="${args}[$a]"
  done
  printf '%s' "EXT-OUT ARGS=$args"
}

test_wrapper_passes_args_cwd_and_account_of_the_pin() {
  make_ext_bin
  cli add work
  wrap_pin "$HOME/p" work
  cd "$HOME/p" || fail "cd"
  cli "$EXT_BIN" --output-format stream-json -- x
  assert_code 0
  assert_out_eq "$(wrap_out --output-format stream-json -- x)"
  assert_ext_called_with --output-format stream-json -- x
  assert_ext_field CWD "$HOME/p"
  assert_ext_field CONFIG "$HOME/.local/share/claude-pm/accounts/work"
  assert_ext_field ACCOUNT work
  assert_ext_field CHOSEN "<unset>"
  assert_claude_not_called
}

test_wrapper_auth_status_json_passes() {
  make_ext_bin
  cli add work
  wrap_pin "$HOME/p" work
  cd "$HOME/p" || fail "cd"
  cli "$EXT_BIN" auth status --json
  assert_code 0
  assert_out_eq "$(wrap_out auth status --json)"
  assert_ext_called_with auth status --json
}

test_wrapper_stdin_and_exit_code() {
  make_ext_bin
  cli add work
  cli use work
  FAKE_EXT_STDIN=1 FAKE_EXT_EXIT=7 cli_in "hello" "$EXT_BIN" -p
  assert_code 7
  assert_out_eq "$(wrap_out -p)
hello"
}

test_wrapper_without_pin_default_and_main() {
  make_ext_bin
  cli "$EXT_BIN"
  assert_code 0
  assert_ext_field ACCOUNT main
  assert_ext_field CONFIG "<unset>"
  cli add work
  cli use work
  cli "$EXT_BIN"
  assert_ext_field ACCOUNT work
  assert_ext_field CONFIG "$HOME/.local/share/claude-pm/accounts/work"
  assert_ext_field CHOSEN "<unset>"
}

test_wrapper_inherited_choice_wins_over_pin() {
  make_ext_bin
  cli add work
  cli add other
  wrap_pin "$HOME/p" other
  cd "$HOME/p" || fail "cd"
  CLAUDE_PM_ACCOUNT=work CLAUDE_PM_CHOSEN=work cli "$EXT_BIN" x
  assert_code 0
  assert_ext_field ACCOUNT work
  assert_ext_field CHOSEN work
}

test_wrapper_stdout_is_only_the_binary_with_all_warnings() {
  make_ext_bin
  cli add work
  wrap_pin "$HOME/p" work
  cd "$HOME/p" || fail "cd"
  CLAUDE_CONFIG_DIR=/outside CLAUDE_CODE_OAUTH_TOKEN=x ANTHROPIC_AUTH_TOKEN=x ANTHROPIC_API_KEY=x \
    ANTHROPIC_PROFILE=x CLAUDE_CODE_USE_BEDROCK=1 CLAUDE_CODE_USE_VERTEX=1 CLAUDE_CODE_USE_FOUNDRY=1 \
    cli "$EXT_BIN" a
  assert_code 0
  assert_out_eq "$(wrap_out a)"
  assert_err_has "ignoring CLAUDE_CONFIG_DIR=/outside"
  assert_err_has "CLAUDE_CODE_OAUTH_TOKEN is set"
  assert_err_has "CLAUDE_CODE_USE_FOUNDRY is set"
  assert_ext_field CONFIG "$HOME/.local/share/claude-pm/accounts/work"
}

test_wrapper_stdout_with_invalid_pin() {
  make_ext_bin
  wrap_pin "$HOME/p" "Bad Name"
  cd "$HOME/p" || fail "cd"
  cli "$EXT_BIN" a
  assert_code 0
  assert_out_eq "$(wrap_out a)"
  assert_ext_field ACCOUNT main
}

test_wrapper_stale_pwd_does_not_change_the_account() {
  make_ext_bin
  cli add work
  wrap_pin "$HOME/p" work
  cd "$HOME/p" || fail "cd"
  PWD=/ cli "$EXT_BIN" a
  assert_code 0
  assert_ext_field ACCOUNT work
  assert_ext_field CWD "$HOME/p"
}

test_wrapper_not_an_executable_is_1_without_calling() {
  make_ext_bin
  local d=$HOME/d f=$HOME/f
  mkdir -p -- "$d"
  : >"$f"
  chmod 644 "$f"
  ln -s -- "$HOME/gone" "$HOME/broken"
  local p
  for p in "$HOME/missing" "$d" "$f" "$HOME/broken"; do
    cli "$p"
    assert_code 1
    assert_out_empty
    assert_err_eq "${WRAP_PREFIX}not an executable: $p"
    assert_ext_not_called
  done
  # no account is resolved: a missing pin does not change the message
  wrap_pin "$HOME/p" ghost
  cd "$HOME/p" || fail "cd"
  cli "$d"
  assert_code 1
  assert_err_eq "${WRAP_PREFIX}not an executable: $d"
}

test_wrapper_missing_account_hints() {
  make_ext_bin
  wrap_pin "$HOME/p" ghost
  cd "$HOME/p" || fail "cd"
  cli "$EXT_BIN" x
  assert_code 1
  assert_out_empty
  assert_err_eq "${WRAP_PREFIX}account 'ghost' from pin $HOME/p/.claude-account does not exist; create it with 'claude-pm add ghost' or run 'claude-pm unpin' in $HOME/p"
  assert_ext_not_called
  cd "$HOME" || fail "cd"
  CLAUDE_PM_ACCOUNT=ghost cli "$EXT_BIN" x
  assert_code 1
  assert_out_empty
  assert_err_eq "${WRAP_PREFIX}account 'ghost' from CLAUDE_PM_ACCOUNT does not exist; create it with 'claude-pm add ghost' or remove CLAUDE_PM_ACCOUNT from the environment VS Code was started with"
  assert_ext_not_called
  mkdir -p -- "$HOME/.config/claude-pm"
  printf '%s\n' "default=ghost" >"$HOME/.config/claude-pm/config"
  cli "$EXT_BIN" x
  assert_code 1
  assert_out_empty
  assert_err_has "account 'ghost' from config"
  assert_err_has "does not exist; create it with 'claude-pm add ghost' or choose another default with 'claude-pm use <name>'"
  assert_ext_not_called
}

test_wrapper_broken_adopted_account_is_1() {
  make_ext_bin
  mkdir -p -- "$HOME/ad"
  cli adopt ext "$HOME/ad"
  assert_code 0
  rm -rf -- "$HOME/ad"
  cli use ext
  cli "$EXT_BIN" x
  assert_code 1
  assert_out_empty
  assert_err_eq "${WRAP_PREFIX}adopted directory for 'ext' is missing: $HOME/ad"
  assert_ext_not_called
}

test_wrapper_banner_only_on_a_terminal_never_on_stdout() {
  make_ext_bin
  cli add work
  cli use work
  cli "$EXT_BIN" a
  assert_code 0
  assert_out_eq "$(wrap_out a)"
  assert_no_err
  run_tty "$REPO/bin/claude-pm" "$EXT_BIN" a
  assert_code 0
  assert_out_has "[claude-pm] account: work"
}

test_wrapper_creates_nothing() {
  make_ext_bin
  cli add work
  wrap_pin "$HOME/p" work
  cd "$HOME/p" || fail "cd"
  snapshot_tree "$HOME"
  cli "$EXT_BIN" a
  cli "$EXT_BIN" b -- c
  CLAUDE_PM_CHOSEN=work CLAUDE_PM_ACCOUNT=work cli "$EXT_BIN" d
  assert_tree_unchanged "$HOME"
}

test_wrapper_relative_path_is_not_wrapper_mode() {
  make_ext_bin
  cli ./x
  assert_code 2
  assert_ext_not_called
}

test_wrapper_dash_and_no_args_stay_in_run() {
  cli add work
  cli use work
  cli --continue
  assert_code 0
  assert_claude_args --continue
  cli
  assert_code 0
  assert_claude_args
}

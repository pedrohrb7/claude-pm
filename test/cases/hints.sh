# shellcheck shell=bash
# Area: hints - the fix hint of a missing account in commands that start processes (rules 50 and 51).

HINT_PREFIX="claude-pm: error: "
HINT_LIST="see the accounts with 'claude-pm list'"

hints_pin() {
  mkdir -p -- "$1"
  printf '%s\n' "$2" >"$1/.claude-account"
}

test_hints_argument_missing_for_each_command() {
  local c
  for c in run login logout status; do
    cli "$c" ghost
    assert_code 1
    assert_out_empty
    assert_err_eq "${HINT_PREFIX}account 'ghost' does not exist; create it with 'claude-pm add ghost' or $HINT_LIST"
    assert_claude_not_called
  done
  cli exec ghost -- sh
  assert_code 1
  assert_out_empty
  assert_err_eq "${HINT_PREFIX}account 'ghost' does not exist; create it with 'claude-pm add ghost' or $HINT_LIST"
}

test_hints_invalid_name_is_still_2() {
  local c
  for c in run login logout status; do
    cli "$c" Ghost
    assert_code 2
    assert_claude_not_called
  done
  cli exec Ghost -- sh
  assert_code 2
}

test_hints_reserved_name_omits_add() {
  cli run list
  assert_code 1
  assert_err_eq "${HINT_PREFIX}account 'list' does not exist; $HINT_LIST"
  assert_claude_not_called
}

test_hints_pin_missing_names_the_pin_folder() {
  hints_pin "$HOME/proj" ghost
  mkdir -p -- "$HOME/proj/sub"
  cd "$HOME/proj/sub" || fail "cd"
  cli run
  assert_code 1
  assert_out_empty
  assert_err_eq "${HINT_PREFIX}account 'ghost' from pin $HOME/proj/.claude-account does not exist; create it with 'claude-pm add ghost' or run 'claude-pm unpin' in $HOME/proj"
  assert_claude_not_called
  cli login
  assert_code 1
  assert_err_has "run 'claude-pm unpin' in $HOME/proj"
  cli
  assert_code 1
  assert_err_has "run 'claude-pm unpin' in $HOME/proj"
}

test_hints_pin_path_has_no_control_characters() {
  local d esc
  esc=$(printf '\033')
  d="$HOME/p${esc}]0;owned${esc}x"
  hints_pin "$d" ghost
  cd "$d" || fail "cd"
  cli run
  assert_code 1
  case $ERR in *"$esc"*) fail "escape reached the terminal
$(_show)" ;; esac
  assert_err_has "run 'claude-pm unpin' in $HOME/p]0;ownedx"
  cli doctor
  case $ERR$OUT in *"$esc"*) fail "escape reached doctor output
$(_show)" ;; esac
}

test_hints_pin_reserved_name_omits_add() {
  hints_pin "$HOME/proj" list
  cd "$HOME/proj" || fail "cd"
  cli run
  assert_code 1
  assert_err_eq "${HINT_PREFIX}account 'list' from pin $HOME/proj/.claude-account does not exist; run 'claude-pm unpin' in $HOME/proj"
}

test_hints_env_missing() {
  CLAUDE_PM_ACCOUNT=ghost cli run
  assert_code 1
  assert_out_empty
  assert_err_eq "${HINT_PREFIX}account 'ghost' from CLAUDE_PM_ACCOUNT does not exist; create it with 'claude-pm add ghost' or unset CLAUDE_PM_ACCOUNT"
  assert_claude_not_called
}

test_hints_config_default_missing() {
  mkdir -p -- "$HOME/.config/claude-pm"
  printf '%s\n' '# c' 'default=ghost' >"$HOME/.config/claude-pm/config"
  cli run
  assert_code 1
  assert_out_empty
  assert_err_eq "${HINT_PREFIX}account 'ghost' from config $HOME/.config/claude-pm/config line 2 does not exist; create it with 'claude-pm add ghost' or choose another default with 'claude-pm use <name>'"
  assert_claude_not_called
}

test_hints_exec_single_argument_is_usage_error() {
  cli exec nvim
  assert_code 2
}

test_hints_exec_without_name_each_origin() {
  hints_pin "$HOME/proj" ghost
  mkdir -p -- "$HOME/proj/sub"
  (
    cd "$HOME/proj/sub" || exit 1
    cli exec -- sh
    assert_code 1
    assert_out_empty
    assert_err_eq "${HINT_PREFIX}account 'ghost' from pin $HOME/proj/.claude-account does not exist; create it with 'claude-pm add ghost' or run 'claude-pm unpin' in $HOME/proj"
  ) || fail "pin"
  CLAUDE_PM_ACCOUNT=ghost cli exec -- sh
  assert_code 1
  assert_err_eq "${HINT_PREFIX}account 'ghost' from CLAUDE_PM_ACCOUNT does not exist; create it with 'claude-pm add ghost' or unset CLAUDE_PM_ACCOUNT"
  CLAUDE_PM_CHOSEN=ghost CLAUDE_PM_ACCOUNT=ghost cli exec -- sh
  assert_code 1
  assert_err_eq "${HINT_PREFIX}account 'ghost' chosen by name in a parent claude-pm does not exist; create it with 'claude-pm add ghost' or start the program again without that name"
  mkdir -p -- "$HOME/.config/claude-pm"
  printf '%s\n' 'default=ghost' >"$HOME/.config/claude-pm/config"
  cli exec -- sh
  assert_code 1
  assert_err_has "from config $HOME/.config/claude-pm/config line 1 does not exist"
}

test_hints_shortcut_typo_is_still_2() {
  cli wrok
  assert_code 2
  assert_claude_not_called
}

test_hints_other_commands_keep_v1_messages() {
  local c
  for c in use pin "env" share remove which; do
    cli "$c" ghost
    assert_code 1
    assert_err_eq "${HINT_PREFIX}account 'ghost' does not exist (see: claude-pm list)"
  done
}

test_hints_list_which_doctor_with_missing_pin_have_no_hint() {
  hints_pin "$HOME/proj" ghost
  cd "$HOME/proj" || fail "cd"
  cli list
  assert_code 0
  cli which
  assert_code 0
  cli doctor
  assert_code 0
  case $ERR in
    *"claude-pm add ghost"*) fail "doctor printed the hint: $ERR" ;;
  esac
}

test_hints_inherited_missing() {
  hints_pin "$HOME/proj" other
  cd "$HOME/proj" || fail "cd"
  CLAUDE_PM_CHOSEN=ghost CLAUDE_PM_ACCOUNT=ghost cli run
  assert_code 1
  assert_out_empty
  assert_err_eq "${HINT_PREFIX}account 'ghost' chosen by name in a parent claude-pm does not exist; create it with 'claude-pm add ghost' or start the program again without that name"
  assert_claude_not_called
  CLAUDE_PM_CHOSEN=ghost CLAUDE_PM_ACCOUNT=ghost cli login
  assert_code 1
  assert_err_has "start the program again without that name"
}

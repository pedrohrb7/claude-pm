# shellcheck shell=bash
# Area: remove - `remove` / `rm` (rule 39).

RM_ACC=
rm_setup() {
  RM_ACC=$HOME/.local/share/claude-pm/accounts
  cli add work
  printf '{}\n' >"$RM_ACC/work/.credentials.json"
  mkdir -p -- "$RM_ACC/work/sub"
  : >"$MOCK_LOG"
}

rm_adopted() {
  mkdir -p -- "$HOME/ext"
  printf 'keep\n' >"$HOME/ext/file"
  cli adopt ext "$HOME/ext"
  : >"$MOCK_LOG"
}

assert_gone() {
  [ ! -e "$1" ] && [ ! -L "$1" ] || fail "$1 still exists"
}

test_remove_n_cancels_with_0() {
  rm_setup
  cli_in $'n\n' remove work
  assert_code 0
  assert_out_eq "Cancelled"
  assert_err_eq "Delete account 'work' and ~/.local/share/claude-pm/accounts/work? [y/N] "
  [ -f "$RM_ACC/work/.credentials.json" ] || fail "account was deleted"
  assert_claude_not_called
}

test_remove_eof_cancels_with_0() {
  rm_setup
  cli remove work
  assert_code 0
  assert_out_eq "Cancelled"
  [ -d "$RM_ACC/work" ] || fail "account was deleted"
  assert_claude_not_called
}

test_remove_empty_and_other_answers_cancel() {
  rm_setup
  local ans
  for ans in $'\n' $'yes\n' $'no\n'; do
    cli_in "$ans" remove work
    assert_code 0
    assert_out_eq "Cancelled"
    [ -d "$RM_ACC/work" ] || fail "account was deleted by answer '$ans'"
  done
  assert_claude_not_called
}

test_remove_y_logs_out_in_the_right_directory_and_deletes() {
  rm_setup
  cli_in $'y\n' remove work
  assert_code 0
  assert_out_eq "Removed account 'work' and ~/.local/share/claude-pm/accounts/work"
  assert_claude_args auth logout
  case $(<"$MOCK_LOG") in
    "CONFIG=$RM_ACC/work ACCOUNT=work ARGS=[auth][logout]") ;;
    *) fail "logout env differs: $(<"$MOCK_LOG")" ;;
  esac
  assert_gone "$RM_ACC/work"
}

test_remove_upper_y_confirms() {
  rm_setup
  cli_in $'Y\n' remove work
  assert_code 0
  assert_gone "$RM_ACC/work"
}

test_remove_yes_flags_skip_the_question() {
  rm_setup
  cli remove work -y
  assert_code 0
  assert_no_err
  assert_gone "$RM_ACC/work"
  cli add work
  cli remove --yes work
  assert_code 0
  assert_no_err
  assert_gone "$RM_ACC/work"
  cli add work
  cli rm -y work
  assert_code 0
  assert_gone "$RM_ACC/work"
}

test_remove_logout_failure_warns_and_continues() {
  rm_setup
  FAKE_CLAUDE_EXIT=1
  export FAKE_CLAUDE_EXIT
  cli remove work -y
  assert_code 0
  assert_err_has "claude-pm: warning: logout failed for 'work'"
  assert_gone "$RM_ACC/work"
}

test_remove_without_claude_warns_and_continues() {
  rm_setup
  PATH=$SANDBOX_BIN
  cli remove work -y
  assert_code 0
  assert_err_eq "claude-pm: warning: claude not found; skipped logout for 'work'"
  assert_gone "$RM_ACC/work"
}

test_remove_logout_does_not_change_own_environment() {
  rm_setup
  CLAUDE_CONFIG_DIR=/elsewhere
  export CLAUDE_CONFIG_DIR
  cli remove work -y
  assert_code 0
  case $(<"$MOCK_LOG") in
    "CONFIG=$RM_ACC/work ACCOUNT=work ARGS=[auth][logout]") ;;
    *) fail "logout env differs: $(<"$MOCK_LOG")" ;;
  esac
}

test_remove_default_account_clears_default_and_warns() {
  rm_setup
  cli use work
  cli add other
  cli remove work -y
  assert_code 0
  assert_err_eq "claude-pm: warning: 'work' was the default account; the default is now main"
  [ -f "$HOME/.config/claude-pm/config" ] || fail "config disappeared"
  case $(<"$HOME/.config/claude-pm/config") in
    *default=*) fail "default line still in config" ;;
  esac
  cli list
  assert_out_has "main"
}

test_remove_other_account_keeps_default() {
  rm_setup
  cli add other
  cli use other
  cli remove work -y
  assert_code 0
  assert_no_err
  case $(<"$HOME/.config/claude-pm/config") in
    *default=other*) ;;
    *) fail "default was changed" ;;
  esac
}

test_remove_adopted_removes_only_the_link() {
  rm_adopted
  cli remove ext
  assert_code 0
  assert_no_err
  assert_out_eq "Removed account 'ext'; kept the adopted directory $HOME/ext"
  assert_gone "$RM_ACC/ext"
  [ "$(<"$HOME/ext/file")" = keep ] || fail "adopted directory content changed"
  assert_claude_not_called
}

test_remove_adopted_default_clears_default() {
  rm_adopted
  cli use ext
  cli remove ext
  assert_code 0
  assert_err_eq "claude-pm: warning: 'ext' was the default account; the default is now main"
  assert_gone "$RM_ACC/ext"
}

test_remove_broken_adopted_removes_the_link() {
  mkdir -p -- "$HOME/gone"
  cli adopt dead "$HOME/gone"
  rmdir -- "$HOME/gone"
  : >"$MOCK_LOG"
  cli remove dead
  assert_code 0
  assert_out_eq "Removed account 'dead'; kept the adopted directory $HOME/gone"
  assert_gone "$RM_ACC/dead"
  assert_claude_not_called
}

test_remove_never_follows_links_inside_the_account() {
  rm_setup
  mkdir -p -- "$HOME/.claude/agents"
  printf 'x\n' >"$HOME/.claude/agents/a.md"
  printf 'y\n' >"$HOME/.claude/CLAUDE.md"
  cli share work
  assert_code 0
  cli remove work -y
  assert_code 0
  assert_gone "$RM_ACC/work"
  [ "$(<"$HOME/.claude/agents/a.md")" = x ] || fail "link target content changed"
  [ "$(<"$HOME/.claude/CLAUDE.md")" = y ] || fail "link target content changed"
}

test_remove_main_is_2() {
  mkdir -p -- "$HOME/.claude"
  printf '{}\n' >"$HOME/.claude.json"
  snapshot_tree "$HOME"
  cli remove main -y
  assert_code 2
  assert_err_has "main"
  assert_out_empty
  assert_tree_unchanged "$HOME"
  assert_claude_not_called
}

test_remove_unknown_account_is_1() {
  cli remove ghost -y
  assert_code 1
  assert_err_eq "claude-pm: error: account 'ghost' does not exist (see: claude-pm list)"
  assert_claude_not_called
}

test_remove_invalid_name_is_2() {
  cli remove 'Bad Name' -y
  assert_code 2
  assert_err_has "invalid account name"
  cli remove ../x -y
  assert_code 2
  assert_claude_not_called
}

test_remove_usage_errors_are_2() {
  rm_setup
  cli remove
  assert_code 2
  assert_err_eq "claude-pm: error: usage: claude-pm remove <name> [-y|--yes]"
  cli remove -y
  assert_code 2
  cli remove work extra -y
  assert_code 2
  cli remove --bogus work
  assert_code 2
  [ -d "$RM_ACC/work" ] || fail "account was deleted"
  assert_claude_not_called
}

test_remove_keeps_main_files_intact() {
  rm_setup
  mkdir -p -- "$HOME/.claude"
  printf 'c\n' >"$HOME/.claude/settings.json"
  printf '{}\n' >"$HOME/.claude.json"
  snapshot_tree "$HOME/.claude"
  cli remove work -y
  assert_code 0
  assert_tree_unchanged "$HOME/.claude"
  [ "$(<"$HOME/.claude.json")" = '{}' ] || fail ".claude.json changed"
}

test_remove_unwritable_accounts_dir_is_1() {
  need_non_root
  rm_setup
  chmod 555 "$RM_ACC"
  cli remove work -y
  local rc=$CODE
  chmod 755 "$RM_ACC"
  [ "$rc" = 1 ] || fail "expected 1, got $rc"
  assert_err_has "cannot remove"
  [ -d "$RM_ACC/work" ] || fail "account vanished"
}

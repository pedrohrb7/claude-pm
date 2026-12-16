# shellcheck shell=bash
# Area: inherit - the account chosen by name is inherited by child claude-pm processes (rules 39 to 48).

INH_SRC="chosen by name in a parent claude-pm"

inherit_pin() {
  mkdir -p -- "$1"
  printf '%s\n' "$2" >"$1/.claude-account"
}

# --- creating the marker ---

test_inherit_explicit_name_creates_marker() {
  cli add work
  cli run work
  assert_code 0
  assert_claude_chosen work
  cli work
  assert_claude_chosen work
  cli login work
  assert_claude_chosen work
  cli main
  assert_claude_chosen main
  # shellcheck disable=SC2016 # the inner sh expands it
  cli exec work -- sh -c 'printf "%s" "${CLAUDE_PM_CHOSEN-<unset>}"'
  assert_out_eq "work"
}

test_inherit_exec_without_name_does_not_create_marker() {
  cli add work
  inherit_pin "$HOME/p" work
  cd "$HOME/p" || fail "cd"
  # shellcheck disable=SC2016 # the inner sh expands it
  CLAUDE_PM_CHOSEN=stale cli exec -- sh -c 'printf "%s" "${CLAUDE_PM_CHOSEN-<unset>}"'
  assert_code 0
  assert_out_eq "<unset>"
}

test_inherit_exec_without_name_inherits() {
  cli add work
  cli add other
  inherit_pin "$HOME/p" other
  cd "$HOME/p" || fail "cd"
  # shellcheck disable=SC2016 # the inner sh expands it
  cli exec work -- sh -c "\"$REPO/bin/claude-pm\" exec -- sh -c 'printf \"%s|%s\" \"\$CLAUDE_PM_ACCOUNT\" \"\$CLAUDE_PM_CHOSEN\"'"
  assert_code 0
  assert_out_eq "work|work"
}

test_inherit_resolved_account_does_not_create_marker() {
  cli add work
  inherit_pin "$HOME/p" work
  ( cd "$HOME/p" && cli run && assert_claude_chosen "<unset>" ) || fail "pin"
  CLAUDE_PM_ACCOUNT=work cli run
  assert_claude_chosen "<unset>"
  cli use work
  cli run
  assert_claude_chosen "<unset>"
  cli use main
  cli run
  assert_claude_chosen "<unset>"
}

test_inherit_stale_marker_is_cleared() {
  cli add work
  cli add other
  CLAUDE_PM_CHOSEN=work CLAUDE_PM_ACCOUNT=other cli run
  assert_code 0
  assert_out_has "ACCOUNT=other"
  assert_claude_chosen "<unset>"
}

# --- inheriting ---

test_inherit_child_claude_pm_keeps_account_over_pin() {
  cli add work
  cli add other
  inherit_pin "$HOME/p" other
  cli exec work -- sh -c "cd \"\$HOME/p\" && \"$REPO/bin/claude-pm\" which"
  assert_code 0
  assert_out_has "account:   work"
  assert_out_has "source:    $INH_SRC"
}

test_inherit_child_run_list_doctor_and_exec() {
  local base
  cli add work
  cli add other
  inherit_pin "$HOME/p" other
  base="cd \"\$HOME/p\" && \"$REPO/bin/claude-pm\""
  cli exec work -- sh -c "$base run"
  assert_code 0
  assert_out_has "ACCOUNT=work"
  assert_claude_chosen work
  cli exec work -- sh -c "$base list"
  assert_code 0
  assert_out_has "> used here: work ($INH_SRC)"
  cli exec work -- sh -c "$base doctor"
  assert_out_has "[ok]    account used here: work (source: $INH_SRC)"
}

test_inherit_explicit_name_wins_and_children_inherit_it() {
  cli add work
  cli add other
  cli exec work -- sh -c "\"$REPO/bin/claude-pm\" run other"
  assert_code 0
  assert_out_has "ACCOUNT=other"
  assert_claude_chosen other
}

test_inherit_rule_43_changed_or_removed_account_is_ignored() {
  cli add work
  cli add other
  inherit_pin "$HOME/p" work
  cd "$HOME/p" || fail "cd"
  CLAUDE_PM_CHOSEN=work CLAUDE_PM_ACCOUNT=other cli which
  assert_out_has "account:   work"
  assert_out_has "source:    pin $HOME/p/.claude-account"
  CLAUDE_PM_CHOSEN=work cli which
  assert_out_has "source:    pin $HOME/p/.claude-account"
}

test_inherit_rule_44_env_removes_marker() {
  cli add work
  CLAUDE_PM_CHOSEN=work CLAUDE_PM_ACCOUNT=work cli env work --shell sh
  assert_out_has "unset CLAUDE_PM_CHOSEN"
  cli env main --shell sh
  assert_out_has "unset CLAUDE_PM_CHOSEN"
  cli env --reset --shell fish
  assert_out_has "set -e CLAUDE_PM_CHOSEN"
}

test_inherit_rule_45_missing_inherited_is_an_error_without_fallback() {
  cli add work
  inherit_pin "$HOME/p" work
  cd "$HOME/p" || fail "cd"
  CLAUDE_PM_CHOSEN=ghost CLAUDE_PM_ACCOUNT=ghost cli run
  assert_code 1
  assert_out_empty
  assert_err_eq "claude-pm: error: account 'ghost' $INH_SRC does not exist; create it with 'claude-pm add ghost' or start the program again without that name"
  assert_claude_not_called
}

test_inherit_reserved_missing_inherited_omits_add() {
  CLAUDE_PM_CHOSEN=list CLAUDE_PM_ACCOUNT=list cli run
  assert_code 1
  assert_err_eq "claude-pm: error: account 'list' $INH_SRC does not exist; start the program again without that name"
}

test_inherit_rule_47_pin_and_unpin_warn_inside_the_tree() {
  cli add work
  cli add other
  mkdir -p -- "$HOME/p"
  cd "$HOME/p" || fail "cd"
  CLAUDE_PM_CHOSEN=work CLAUDE_PM_ACCOUNT=work cli pin other
  assert_code 0
  assert_out_eq "Pinned other in $HOME/p/.claude-account"
  assert_err_eq "claude-pm: warning: this terminal keeps using account 'work' ($INH_SRC); the pin applies outside it"
  [ -f "$HOME/p/.claude-account" ] || fail "pin not written"
  CLAUDE_PM_CHOSEN=work CLAUDE_PM_ACCOUNT=work cli unpin
  assert_code 0
  assert_err_eq "claude-pm: warning: this terminal keeps using account 'work' ($INH_SRC); removing the pin applies outside it"
  [ ! -e "$HOME/p/.claude-account" ] || fail "pin not removed"
}

test_inherit_rule_47_no_warning_outside_the_tree() {
  cli add other
  mkdir -p -- "$HOME/p"
  cd "$HOME/p" || fail "cd"
  cli pin other
  assert_code 0
  assert_no_err
  cli unpin
  assert_code 0
  assert_no_err
  cli unpin
  assert_code 1
  CLAUDE_PM_CHOSEN=other CLAUDE_PM_ACCOUNT=other cli unpin
  assert_code 1
  case $ERR in
    *"keeps using"*) fail "warned on a failed unpin: $ERR" ;;
  esac
}

test_inherit_logout_on_remove_runs_without_marker() {
  cli add work
  CLAUDE_PM_CHOSEN=work CLAUDE_PM_ACCOUNT=work cli remove work -y
  assert_code 0
  assert_claude_chosen "<unset>"
}

test_inherit_invalid_marker_only_warns_about_the_account() {
  CLAUDE_PM_CHOSEN=Bad CLAUDE_PM_ACCOUNT=Bad cli run
  assert_code 0
  assert_err_has "CLAUDE_PM_ACCOUNT: invalid account name 'Bad', ignoring"
  case $ERR in
    *CHOSEN*) fail "warned about CLAUDE_PM_CHOSEN: $ERR" ;;
  esac
  assert_claude_chosen "<unset>"
}

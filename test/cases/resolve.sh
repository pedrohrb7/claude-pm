# shellcheck shell=bash
# Area: resolve - pin, unpin, which and the resolution order (rules 22 to 25, 34 to 36).

RES_DATA=
resolve_setup() {
  RES_DATA=$HOME/.local/share/claude-pm
}

# pin_file <dir> <content>: writes <dir>/.claude-account directly.
pin_file() {
  mkdir -p -- "$1"
  printf '%s\n' "$2" >"$1/.claude-account"
}

test_resolve_pin_in_directory() {
  cli add work
  pin_file "$HOME/proj" work
  cd "$HOME/proj" || fail "cd"
  cli which
  assert_code 0
  assert_out_has "account:   work"
  assert_out_has "source:    pin $HOME/proj/.claude-account"
}

test_resolve_pin_in_parent_directory() {
  cli add work
  pin_file "$HOME/proj" work
  mkdir -p -- "$HOME/proj/a/b"
  cd "$HOME/proj/a/b" || fail "cd"
  cli which
  assert_code 0
  assert_out_has "account:   work"
  assert_out_has "source:    pin $HOME/proj/.claude-account"
}

test_resolve_pin_uses_logical_pwd() {
  cli add work
  pin_file "$HOME/real" work
  mkdir -p -- "$HOME/other"
  ln -s -- "$HOME/real" "$HOME/other/link"
  cd "$HOME/other/link" || fail "cd"
  cli which
  assert_out_has "account:   work"
  # the physical parent has no pin: the logical path is what the user sees
  pin_file "$HOME/other" main
  cli which
  assert_out_has "account:   work"
}

test_resolve_pin_trims_and_reads_first_line() {
  cli add work
  mkdir -p -- "$HOME/proj"
  printf '  work \r\nsecond\n' >"$HOME/proj/.claude-account"
  cd "$HOME/proj" || fail "cd"
  cli which
  assert_code 0
  assert_out_has "account:   work"
  assert_no_err
}

test_resolve_pin_without_newline() {
  cli add work
  mkdir -p -- "$HOME/proj"
  printf 'work' >"$HOME/proj/.claude-account"
  cd "$HOME/proj" || fail "cd"
  cli which
  assert_out_has "account:   work"
}

test_resolve_invalid_pin_warns_and_continues() {
  cli add work
  cli add envacc
  pin_file "$HOME/proj" 'Bad Name'
  pin_file "$HOME" work
  cd "$HOME/proj" || fail "cd"
  CLAUDE_PM_ACCOUNT=envacc cli which
  assert_code 0
  assert_err_has "invalid account name in $HOME/proj/.claude-account"
  case $ERR in *"Bad Name"*) fail "the pin content was printed
$(_show)" ;; esac
  # the search goes to the next rule, not to the pin in a parent directory
  assert_out_has "account:   envacc"
  assert_out_has "source:    CLAUDE_PM_ACCOUNT"
}

test_resolve_empty_pin_warns_and_falls_back() {
  mkdir -p -- "$HOME/proj"
  : >"$HOME/proj/.claude-account"
  cd "$HOME/proj" || fail "cd"
  cli which
  assert_code 0
  assert_err_has "invalid account name in $HOME/proj/.claude-account"
  assert_out_has "account:   main"
  assert_out_has "source:    fallback"
}

test_resolve_pin_directory_is_not_a_pin() {
  mkdir -p -- "$HOME/proj/.claude-account"
  cd "$HOME/proj" || fail "cd"
  cli which
  assert_code 0
  assert_no_err
  assert_out_has "source:    fallback"
}

test_resolve_precedence_pin_env_config_main() {
  cli add pinned
  cli add envacc
  cli add confacc
  pin_file "$HOME/proj" pinned
  cd "$HOME/proj" || fail "cd"
  CLAUDE_PM_ACCOUNT=envacc cli which
  assert_out_has "account:   pinned"
  cd "$HOME" || fail "cd"
  cli use confacc
  CLAUDE_PM_ACCOUNT=envacc cli which
  assert_out_has "account:   envacc"
  assert_out_has "source:    CLAUDE_PM_ACCOUNT"
  cli which
  assert_out_has "account:   confacc"
  assert_out_has "source:    config $HOME/.config/claude-pm/config line 1"
  rm -f -- "$HOME/.config/claude-pm/config"
  cli which
  assert_out_has "account:   main"
  assert_out_has "source:    fallback"
}

test_resolve_env_is_trimmed_and_invalid_warns() {
  cli add work
  CLAUDE_PM_ACCOUNT='  work  ' cli which
  assert_out_has "account:   work"
  assert_no_err
  CLAUDE_PM_ACCOUNT='Bad Name' cli which
  assert_code 0
  assert_err_has "CLAUDE_PM_ACCOUNT: invalid account name 'Bad Name', ignoring"
  assert_out_has "source:    fallback"
}

test_resolve_empty_env_is_ignored() {
  CLAUDE_PM_ACCOUNT='   ' cli which
  assert_no_err
  assert_out_has "source:    fallback"
}

test_resolve_missing_account_from_pin() {
  pin_file "$HOME/proj" ghost
  cd "$HOME/proj" || fail "cd"
  cli which
  assert_code 0
  assert_out_eq "account:   ghost (does not exist)
source:    pin $HOME/proj/.claude-account"
  assert_claude_not_called
}

test_resolve_missing_account_from_env() {
  CLAUDE_PM_ACCOUNT=ghost cli which
  assert_code 0
  assert_out_eq "account:   ghost (does not exist)
source:    CLAUDE_PM_ACCOUNT"
}

test_resolve_missing_account_from_config() {
  mkdir -p -- "$HOME/.config/claude-pm"
  printf '%s\n' '# c' 'default=ghost' >"$HOME/.config/claude-pm/config"
  cli which
  assert_code 0
  assert_out_eq "account:   ghost (does not exist)
source:    config $HOME/.config/claude-pm/config line 2"
  assert_claude_not_called
}

test_resolve_missing_main_never_errors() {
  CLAUDE_PM_ACCOUNT=main cli which
  assert_code 0
  assert_out_has "account:   main"
}

test_resolve_which_main_block() {
  write_login "$HOME/.claude.json" me@example.com Acme
  cli which
  assert_code 0
  assert_no_err
  assert_out_eq "account:   main
login:     me@example.com (Acme)
source:    fallback
directory: ~/.claude (no CLAUDE_CONFIG_DIR)"
}

test_resolve_which_explicit_name() {
  resolve_setup
  cli add work
  write_login "$RES_DATA/accounts/work/.claude.json" w@corp.com Corp
  CLAUDE_PM_ACCOUNT=other cli which work
  assert_code 0
  assert_out_eq "account:   work
login:     w@corp.com (Corp)
source:    argument
directory: $RES_DATA/accounts/work"
}

test_resolve_current_alias_and_explicit_main() {
  cli current main
  assert_code 0
  assert_out_has "source:    argument"
}

test_resolve_which_pin_block() {
  resolve_setup
  cli add work
  write_login "$RES_DATA/accounts/work/.claude.json" w@corp.com Corp
  pin_file "$HOME/repo" work
  cd "$HOME/repo" || fail "cd"
  cli which
  assert_out_eq "account:   work
login:     w@corp.com (Corp)
source:    pin $HOME/repo/.claude-account
directory: $RES_DATA/accounts/work"
}

test_resolve_which_adopted_shows_canonical_dir() {
  mkdir -p -- "$HOME/dev/client"
  cli adopt client "$HOME/dev/client"
  cli which client
  assert_code 0
  assert_out_has "directory: $HOME/dev/client"
}

test_resolve_which_broken_adopted() {
  mkdir -p -- "$HOME/dev/gone"
  cli adopt gone "$HOME/dev/gone"
  rm -rf -- "$HOME/dev/gone"
  cli which gone
  assert_code 0
  assert_out_has "login:     (missing directory)"
  assert_out_has "directory: $HOME/dev/gone (missing)"
}

test_resolve_which_explicit_errors() {
  cli which ghost
  assert_code 1
  assert_err_has "account 'ghost' does not exist"
  cli which 'Bad Name'
  assert_code 2
  cli which a b
  assert_code 2
}

test_resolve_which_does_not_call_claude_or_create_files() {
  cli which
  cli list
  assert_claude_not_called
  [ ! -e "$HOME/.local/share/claude-pm" ] || fail "data dir created by which/list"
  [ ! -e "$HOME/.config/claude-pm" ] || fail "config dir created by which/list"
}

test_resolve_list_marks_used_here_with_pin() {
  resolve_setup
  cli add work
  cli add other
  cli use other
  pin_file "$HOME/repo" work
  cd "$HOME/repo" || fail "cd"
  cli list
  assert_code 0
  assert_out_eq "   ACCOUNT  LOGIN            DIRECTORY
   main     (not logged in)  ~/.claude
*  other    (not logged in)  ~/.local/share/claude-pm/accounts/other
 > work     (not logged in)  ~/.local/share/claude-pm/accounts/work

* default account (~/.config/claude-pm/config)   > used here: work (pin ~/repo/.claude-account)"
}

test_resolve_list_default_and_used_on_same_row() {
  cli add work
  cli use work
  cli list
  assert_out_has "*> work"
  assert_out_has "> used here: work (config ~/.config/claude-pm/config line 1)"
}

test_resolve_list_fallback_footer() {
  cli add work
  cli list
  assert_code 0
  assert_out_has " > main"
  assert_out_has "> used here: main (fallback)"
}

test_resolve_list_env_footer() {
  cli add work
  CLAUDE_PM_ACCOUNT=work cli list
  assert_out_has " > work"
  assert_out_has "> used here: work (CLAUDE_PM_ACCOUNT)"
}

test_resolve_list_missing_account_has_no_marker() {
  cli add work
  pin_file "$HOME/repo" ghost
  cd "$HOME/repo" || fail "cd"
  cli list
  assert_code 0
  case $OUT in
    *">"*"used here"*) fail "no used-here marker expected: $OUT" ;;
  esac
  case $OUT in
    *" > "* | *'*>'*) fail "marker > must not appear: $OUT" ;;
  esac
  assert_out_has "! account 'ghost' from pin $HOME/repo/.claude-account does not exist"
  assert_claude_not_called
}

test_resolve_list_missing_default_keeps_error_footer() {
  cli add work
  mkdir -p -- "$HOME/.config/claude-pm"
  printf '%s\n' 'default=ghost' >"$HOME/.config/claude-pm/config"
  pin_file "$HOME/repo" work
  cd "$HOME/repo" || fail "cd"
  cli list
  assert_code 0
  assert_out_has " > work"
  assert_out_has "> used here: work (pin ~/repo/.claude-account)"
  assert_out_has "! account 'ghost' from config $HOME/.config/claude-pm/config line 1 does not exist"
}

test_resolve_pin_creates_file() {
  cli add work
  mkdir -p -- "$HOME/proj"
  cd "$HOME/proj" || fail "cd"
  cli pin work
  assert_code 0
  assert_no_err
  assert_out_eq "Pinned work in $HOME/proj/.claude-account"
  [ "$(<"$HOME/proj/.claude-account")" = work ] || fail "pin content differs"
  cli add other
  cli pin other
  [ "$(<"$HOME/proj/.claude-account")" = other ] || fail "pin was not overwritten"
}

test_resolve_pin_main() {
  cli pin main
  assert_code 0
  [ "$(<"$HOME/.claude-account")" = main ] || fail "pin main content differs"
}

test_resolve_pin_errors() {
  cli pin ghost
  assert_code 1
  assert_err_has "account 'ghost' does not exist"
  [ ! -e "$HOME/.claude-account" ] || fail "pin created for a missing account"
  cli pin 'Bad Name'
  assert_code 2
  cli pin
  assert_code 2
  assert_err_has "usage: claude-pm pin <name>"
  cli pin a b
  assert_code 2
}

test_resolve_pin_unwritable_directory() {
  need_non_root
  mkdir -p -- "$HOME/ro"
  chmod 500 "$HOME/ro"
  cd "$HOME/ro" || fail "cd"
  cli pin main
  chmod 700 "$HOME/ro"
  assert_code 1
  assert_err_has "cannot write $HOME/ro/.claude-account"
}

test_resolve_unpin_removes_file() {
  mkdir -p -- "$HOME/proj"
  pin_file "$HOME/proj" main
  cd "$HOME/proj" || fail "cd"
  cli unpin
  assert_code 0
  assert_out_eq "Removed $HOME/proj/.claude-account"
  [ ! -e "$HOME/proj/.claude-account" ] || fail "pin still there"
}

test_resolve_unpin_without_file() {
  mkdir -p -- "$HOME/proj"
  cd "$HOME/proj" || fail "cd"
  cli unpin
  assert_code 1
  assert_out_empty
  assert_err_eq "claude-pm: error: no .claude-account in $HOME/proj"
}

test_resolve_unpin_shows_pin_above_without_removing() {
  pin_file "$HOME/proj" main
  mkdir -p -- "$HOME/proj/sub"
  cd "$HOME/proj/sub" || fail "cd"
  cli unpin
  assert_code 1
  assert_err_has "no .claude-account in $HOME/proj/sub"
  assert_err_has "the account here comes from $HOME/proj/.claude-account"
  [ -f "$HOME/proj/.claude-account" ] || fail "the pin above was removed"
}

test_resolve_unpin_usage() {
  cli unpin extra
  assert_code 2
}

test_resolve_symlinked_pin_is_never_read() {
  mkdir -p -- "$HOME/proj"
  printf '%s\n' 'SECRET-TOKEN-VALUE' >"$HOME/secret"
  ln -s -- "$HOME/secret" "$HOME/proj/.claude-account"
  cd "$HOME/proj" || fail "cd"
  cli which
  assert_code 0
  assert_err_has "ignoring .claude-account at $HOME/proj/.claude-account: symlinks are not allowed"
  case $ERR$OUT in *SECRET-TOKEN*) fail "the symlink target was printed
$(_show)" ;; esac
  assert_out_has "account:   main"
  assert_out_has "source:    fallback"
}

test_resolve_dangling_symlinked_pin_is_ignored() {
  mkdir -p -- "$HOME/proj"
  ln -s -- "$HOME/nowhere" "$HOME/proj/.claude-account"
  cd "$HOME/proj" || fail "cd"
  cli which
  assert_code 0
  assert_err_has "symlinks are not allowed"
  assert_out_has "source:    fallback"
}

test_resolve_unreadable_pin_warns() {
  need_non_root
  cli add work
  pin_file "$HOME/proj" work
  chmod 000 "$HOME/proj/.claude-account"
  cd "$HOME/proj" || fail "cd"
  cli which
  assert_code 0
  assert_err_has "cannot read $HOME/proj/.claude-account"
  assert_out_has "source:    fallback"
}

test_resolve_pin_refuses_symlink_and_keeps_target() {
  cli add work
  mkdir -p -- "$HOME/proj"
  printf '%s\n' 'keep me' >"$HOME/target"
  ln -s -- "$HOME/target" "$HOME/proj/.claude-account"
  cd "$HOME/proj" || fail "cd"
  cli pin work
  assert_code 1
  assert_err_has "is a symlink"
  [ "$(<"$HOME/target")" = 'keep me' ] || fail "the symlink target was changed"
  [ -L "$HOME/proj/.claude-account" ] || fail "the symlink was replaced"
}

test_resolve_pin_leaves_no_temp_files() {
  cli add work
  mkdir -p -- "$HOME/proj"
  cd "$HOME/proj" || fail "cd"
  cli pin work
  assert_code 0
  local f n=0
  for f in "$HOME/proj"/.[!.]* "$HOME/proj"/*; do
    [ -e "$f" ] || continue
    n=$((n + 1))
  done
  [ "$n" = 1 ] || fail "expected only .claude-account in the directory"
}

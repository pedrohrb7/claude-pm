# shellcheck shell=bash
# Area: accounts - add, adopt, list, read_login and __accounts (rules 2, 3, 5, 6, 14 to 16, 29, 30, 32, 40).

ACC_DATA=
accounts_setup() {
  ACC_DATA=$HOME/.local/share/claude-pm
}

test_accounts_add_creates_with_mode_700() {
  accounts_setup
  cli add work
  assert_code 0
  assert_no_err
  assert_out_eq "Created account 'work' at ~/.local/share/claude-pm/accounts/work
Next: claude-pm login work"
  assert_mode_700 "$ACC_DATA"
  assert_mode_700 "$ACC_DATA/accounts"
  assert_mode_700 "$ACC_DATA/accounts/work"
  assert_claude_not_called
}

test_accounts_add_second_keeps_first() {
  accounts_setup
  cli add work
  cli add other
  assert_code 0
  [ -d "$ACC_DATA/accounts/work" ] && [ -d "$ACC_DATA/accounts/other" ] || fail "accounts missing"
}

test_accounts_add_invalid_names_exit_2() {
  local n long
  long=$(printf 'a%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40 41)
  for n in Work "$long" -x a/b '' 'a b' _x; do
    cli add "$n"
    assert_code 2
    assert_out_empty
  done
  [ ! -e "$HOME/.local/share/claude-pm" ] || fail "data dir created for an invalid name"
}

test_accounts_add_accepts_40_characters() {
  local n
  n=$(printf 'a%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40)
  cli add "$n"
  assert_code 0
}

test_accounts_add_reserved_names_exit_2() {
  local n
  for n in main run add adopt login logout status list ls use pin unpin which current env exec share remove rm doctor init update uninstall help __accounts; do
    cli add "$n"
    assert_code 2
    [ "$n" = __accounts ] || assert_err_has "reserved"
  done
  [ ! -e "$HOME/.local/share/claude-pm" ] || fail "data dir created for a reserved name"
}

test_accounts_add_duplicate_exit_1() {
  cli add work
  cli add work
  assert_code 1
  assert_err_has "account 'work' already exists"
}

test_accounts_add_usage_errors() {
  cli add
  assert_code 2
  assert_err_has "usage: claude-pm add <name> [--share]"
  cli add a b
  assert_code 2
  cli add a --nope
  assert_code 2
}

test_accounts_add_unwritable_data_exit_1() {
  need_non_root
  mkdir -p -- "$HOME/.local/share"
  chmod 500 "$HOME/.local/share"
  cli add work
  chmod 700 "$HOME/.local/share"
  assert_code 1
  assert_err_has "cannot create directory"
}

test_accounts_relative_xdg_data_home_is_ignored() {
  XDG_DATA_HOME=rel/data
  export XDG_DATA_HOME
  cli add work
  assert_code 0
  [ -d "$HOME/.local/share/claude-pm/accounts/work" ] || fail "did not fall back to ~/.local/share"
  [ ! -e "$HOME/rel" ] || fail "relative path used"
}

test_accounts_xdg_data_home_via_symlink_is_canonical() {
  local real=$HOME/real\ data
  mkdir -p -- "$real"
  ln -s -- "$real" "$HOME/linked"
  XDG_DATA_HOME=$HOME/linked
  export XDG_DATA_HOME
  cli add work
  assert_code 0
  [ -d "$real/claude-pm/accounts/work" ] || fail "account not created in the target"
  cli list
  # shellcheck disable=SC2088
  assert_out_has "~/real data/claude-pm/accounts/work"
}

test_accounts_claude_pm_home_is_ignored() {
  CLAUDE_PM_HOME=$HOME/elsewhere
  export CLAUDE_PM_HOME
  cli add work
  assert_code 0
  [ ! -e "$HOME/elsewhere" ] || fail "CLAUDE_PM_HOME was used"
  [ -d "$HOME/.local/share/claude-pm/accounts/work" ] || fail "account not created in the default place"
}

test_accounts_adopt_records_canonical_target() {
  accounts_setup
  mkdir -p -- "$HOME/dev/client"
  cli adopt client "$HOME/dev/client"
  assert_code 0
  assert_no_err
  assert_out_eq "Adopted ~/dev/client as account 'client'
Next: claude-pm login client"
  assert_link_to "$ACC_DATA/accounts/client" "$HOME/dev/client"
  assert_mode_700 "$ACC_DATA/accounts"
}

test_accounts_adopt_through_symlink_and_relative() {
  accounts_setup
  mkdir -p -- "$HOME/dev/real"
  ln -s -- "$HOME/dev/real" "$HOME/dev/alias"
  cli adopt client "$HOME/dev/alias"
  assert_code 0
  assert_link_to "$ACC_DATA/accounts/client" "$HOME/dev/real"
  cli adopt rel dev/real
  assert_code 1
  assert_err_has "already adopted as account 'client'"
}

test_accounts_adopt_refuses_missing_directory() {
  cli adopt x "$HOME/nope"
  assert_code 1
  assert_err_has "does not exist"
  [ ! -e "$HOME/.local/share/claude-pm" ] || fail "data dir created"
}

test_accounts_adopt_refuses_main_directory() {
  mkdir -p -- "$HOME/.claude"
  cli adopt x "$HOME/.claude"
  assert_code 1
  assert_err_has "'main'"
  ln -s -- "$HOME/.claude" "$HOME/via"
  cli adopt x "$HOME/via"
  assert_code 1
}

test_accounts_adopt_refuses_inside_data_dir() {
  accounts_setup
  cli add work
  cli adopt x "$ACC_DATA/accounts/work"
  assert_code 1
  assert_err_has "inside the claude-pm data directory"
  cli adopt y "$ACC_DATA"
  assert_code 1
}

test_accounts_adopt_refuses_already_adopted() {
  mkdir -p -- "$HOME/dev/one"
  cli adopt first "$HOME/dev/one"
  assert_code 0
  cli adopt second "$HOME/dev/one"
  assert_code 1
  assert_err_has "already adopted as account 'first'"
}

test_accounts_adopt_refuses_used_and_invalid_names() {
  mkdir -p -- "$HOME/dev/one" "$HOME/dev/two"
  cli add work
  cli adopt work "$HOME/dev/one"
  assert_code 1
  cli adopt Bad "$HOME/dev/one"
  assert_code 2
  cli adopt list "$HOME/dev/one"
  assert_code 2
  cli adopt x
  assert_code 2
  assert_err_has "usage: claude-pm adopt <name> <dir>"
}

test_accounts_list_only_main() {
  cli list
  assert_code 0
  assert_no_err
  assert_out_eq "   ACCOUNT  LOGIN            DIRECTORY
 > main     (not logged in)  ~/.claude

> used here: main (fallback)
No accounts yet. Create one with: claude-pm add <name>"
  [ ! -e "$HOME/.local/share" ] || fail "list created data"
  assert_claude_not_called
}

test_accounts_list_logins_and_markers() {
  accounts_setup
  mkdir -p -- "$HOME/dev/client"
  write_login "$HOME/.claude.json" me@example.com Acme
  cli add work
  cli add solo
  cli add blank
  cli add weird
  write_login "$ACC_DATA/accounts/work/.claude.json" w@corp.com Corp
  write_login "$ACC_DATA/accounts/solo/.claude.json" s@x.com
  printf '%s\n' '{"oauthAccount": {}}' >"$ACC_DATA/accounts/blank/.claude.json"
  cli adopt client "$HOME/dev/client"
  cli use work
  cli list
  assert_code 0
  assert_no_err
  assert_out_eq "   ACCOUNT  LOGIN                  DIRECTORY
   main     me@example.com (Acme)  ~/.claude
   blank    (unknown)              ~/.local/share/claude-pm/accounts/blank
   client   (not logged in)        ~/dev/client (adopted)
   solo     s@x.com                ~/.local/share/claude-pm/accounts/solo
   weird    (not logged in)        ~/.local/share/claude-pm/accounts/weird
*> work     w@corp.com (Corp)      ~/.local/share/claude-pm/accounts/work

* default account (~/.config/claude-pm/config)   > used here: work (config ~/.config/claude-pm/config line 1)"
  assert_claude_not_called
}

test_accounts_list_ls_alias_and_main_default() {
  cli use main
  cli ls
  assert_code 0
  assert_out_has "*> main"
}

test_accounts_list_missing_adopted_directory() {
  mkdir -p -- "$HOME/dev/gone"
  cli adopt gone "$HOME/dev/gone"
  rm -rf -- "$HOME/dev/gone"
  cli list
  assert_code 0
  assert_out_has "(missing directory)"
  # shellcheck disable=SC2088
  assert_out_has "~/dev/gone (adopted)"
}

test_accounts_list_unreadable_login() {
  need_non_root
  accounts_setup
  cli add work
  write_login "$ACC_DATA/accounts/work/.claude.json" w@corp.com
  chmod 000 "$ACC_DATA/accounts/work/.claude.json"
  cli list
  chmod 600 "$ACC_DATA/accounts/work/.claude.json"
  assert_code 0
  assert_out_has "(unreadable)"
}

test_accounts_list_nonexistent_default_shows_error() {
  mkdir -p -- "$HOME/.config/claude-pm"
  printf '%s\n' '# c' 'default=ghost' >"$HOME/.config/claude-pm/config"
  cli add work
  cli list
  assert_code 0
  case $OUT in
    *"* "*"main"*) fail "a default marker is shown
$(_show)" ;;
  esac
  assert_out_has "! account 'ghost' from config $HOME/.config/claude-pm/config line 2 does not exist"
  case $OUT in
    *"! account 'ghost'"*"! account 'ghost'"*) fail "the error is printed twice
$(_show)" ;;
  esac
  [ "${OUT##*$'\n'}" = "! account 'ghost' from config $HOME/.config/claude-pm/config line 2 does not exist" ] || fail "footer differs
$(_show)"
}

test_accounts_adopt_refuses_home_and_its_parents() {
  cli adopt h "$HOME"
  assert_code 1
  assert_err_has "home directory"
  cli adopt p "${HOME%/*}"
  assert_code 1
  assert_err_has "contains ~/.claude"
  [ ! -e "$ACC_DATA/accounts/h" ] || fail "an account was created"
}

test_accounts_list_warns_about_bad_config_line() {
  mkdir -p -- "$HOME/.config/claude-pm"
  printf '%s\n' 'junk' >"$HOME/.config/claude-pm/config"
  cli list
  assert_code 0
  assert_err_has "ignoring line without '='"
}

test_accounts_list_ignores_invalid_entries() {
  accounts_setup
  cli add work
  mkdir -p -- "$ACC_DATA/accounts/Bad" "$ACC_DATA/accounts/list" "$ACC_DATA/accounts/.hidden"
  : >"$ACC_DATA/accounts/plainfile"
  ln -s -- "$ACC_DATA/accounts/plainfile" "$ACC_DATA/accounts/linkfile"
  cli list
  assert_code 0
  assert_no_err
  case $OUT in
    *Bad* | *plainfile* | *linkfile* | *hidden* | *"list "*) fail "an ignored entry is shown
$(_show)" ;;
  esac
  assert_out_has "work"
}

test_accounts_list_extra_argument_exit_2() {
  cli list now
  assert_code 2
}

test_accounts_hidden_accounts_command() {
  accounts_setup
  cli __accounts
  assert_code 0
  assert_out_eq "main"
  cli add work
  cli add alpha
  mkdir -p -- "$HOME/dev/c" "$ACC_DATA/accounts/Bad"
  cli adopt client "$HOME/dev/c"
  cli __accounts
  assert_code 0
  assert_no_err
  assert_out_eq "main
alpha
client
work"
  assert_claude_not_called
}

test_accounts_special_characters_in_home() {
  local h
  # shellcheck disable=SC2089,SC2090
  printf -v h '%s' "$TEST_ROOT/h '\\x"
  mkdir -p -- "$h/dev/c"
  HOME=$h
  # shellcheck disable=SC2090
  export HOME
  cd "$HOME" || exit 1
  cli add work
  assert_code 0
  write_login "$h/.local/share/claude-pm/accounts/work/.claude.json" w@corp.com Corp
  cli adopt c "$h/dev/c"
  assert_code 0
  assert_out_has "Adopted ~/dev/c as account 'c'"
  cli list
  assert_code 0
  assert_out_has "w@corp.com (Corp)"
  # shellcheck disable=SC2088
  assert_out_has "~/.local/share/claude-pm/accounts/work"
  cli __accounts
  assert_out_eq "main
c
work"
}

test_accounts_read_login_strips_control_characters() {
  accounts_setup
  cli add work
  printf '%s' '{"oauthAccount": {"emailAddress": "a@b.c", "organizationName": "O' >"$ACC_DATA/accounts/work/.claude.json"
  printf '\033[31m' >>"$ACC_DATA/accounts/work/.claude.json"
  printf '%s\n' 'rg"}}' >>"$ACC_DATA/accounts/work/.claude.json"
  cli list
  assert_code 0
  case $OUT in
    *$'\033'*) fail "escape sequence leaked" ;;
  esac
  assert_out_has "a@b.c (O[31mrg)"
}

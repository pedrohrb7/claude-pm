# shellcheck shell=bash
# Area: config - paths, the config file, account names and `use` (rules 1, 8 to 16, 33).

CFG=
config_setup() {
  CFG=$HOME/.config/claude-pm/config
  mkdir -p -- "$HOME/.local/share/claude-pm/accounts/work"
}

# config_write <text>: writes the config file with printf '%b' escapes.
config_write() {
  mkdir -p -- "${CFG%/*}"
  printf '%b' "$1" >"$CFG"
}

test_config_use_creates_folder_and_file() {
  config_setup
  cli use work
  assert_code 0
  assert_no_err
  assert_out_eq "Default account: work (~/.config/claude-pm/config)"
  [ "$(<"$CFG")" = "default=work" ] || fail "unexpected content: $(<"$CFG")"
}

test_config_use_main() {
  config_setup
  cli use main
  assert_code 0
  [ "$(<"$CFG")" = "default=main" ] || fail "unexpected content"
}

test_config_use_replaces_first_and_drops_others() {
  config_setup
  mkdir -p -- "$HOME/.local/share/claude-pm/accounts/other"
  config_write '# top\ndefault=main\n\nfoo=bar\ndefault = work\n# end\n'
  cli use other
  assert_code 0
  [ "$(<"$CFG")" = "# top
default=other

foo=bar
# end" ] || fail "unexpected content: $(<"$CFG")"
}

test_config_use_appends_when_no_default() {
  config_setup
  config_write '# only a comment\nfoo=bar\n'
  cli use work
  assert_code 0
  [ "$(<"$CFG")" = "# only a comment
foo=bar
default=work" ] || fail "unexpected content: $(<"$CFG")"
}

test_config_use_file_without_final_newline() {
  config_setup
  config_write 'foo=bar'
  cli use work
  assert_code 0
  [ "$(<"$CFG")" = "foo=bar
default=work" ] || fail "unexpected content: $(<"$CFG")"
  config_write 'default=main'
  cli use work
  [ "$(<"$CFG")" = "default=work" ] || fail "unexpected content: $(<"$CFG")"
}

test_config_use_relative_symlink_edits_target() {
  config_setup
  mkdir -p -- "$HOME/dotfiles" "${CFG%/*}"
  printf '%s\n' "default=main" >"$HOME/dotfiles/pm-config"
  ln -s -- ../../dotfiles/pm-config "$CFG"
  cli use work
  assert_code 0
  assert_link_to "$CFG" ../../dotfiles/pm-config
  [ "$(<"$HOME/dotfiles/pm-config")" = "default=work" ] || fail "target not edited"
}

test_config_use_absolute_symlink_edits_target() {
  config_setup
  mkdir -p -- "$HOME/dotfiles" "${CFG%/*}"
  printf '%s\n' "foo=1" >"$HOME/dotfiles/pm-config"
  ln -s -- "$HOME/dotfiles/pm-config" "$CFG"
  cli use work
  assert_code 0
  assert_link_to "$CFG" "$HOME/dotfiles/pm-config"
  [ "$(<"$HOME/dotfiles/pm-config")" = "foo=1
default=work" ] || fail "target not edited"
}

test_config_use_chained_and_dangling_symlink() {
  config_setup
  mkdir -p -- "$HOME/dotfiles" "${CFG%/*}"
  ln -s -- "$HOME/dotfiles/hop" "$CFG"
  ln -s -- missing "$HOME/dotfiles/hop"
  cli use work
  assert_code 0
  assert_link_to "$CFG" "$HOME/dotfiles/hop"
  [ "$(<"$HOME/dotfiles/missing")" = "default=work" ] || fail "dangling target not created"
}

test_config_use_symlink_loop_fails() {
  config_setup
  mkdir -p -- "${CFG%/*}"
  ln -s -- loop "$CFG"
  ln -s -- config "${CFG%/*}/loop"
  cli use work
  assert_code 1
  assert_err_has "symbolic links"
}

test_config_use_unknown_account_is_1() {
  config_setup
  cli use nope
  assert_code 1
  assert_err_eq "claude-pm: error: account 'nope' does not exist (see: claude-pm list)"
  [ ! -e "$CFG" ] || fail "config should not be created"
}

test_config_use_invalid_name_is_2() {
  config_setup
  cli use Work
  assert_code 2
  cli use -x
  assert_code 2
  cli use 'a/b'
  assert_code 2
  [ ! -e "$CFG" ] || fail "config should not be created"
}

test_config_use_without_name_is_2() {
  config_setup
  cli use
  assert_code 2
  assert_err_has "usage: claude-pm use <name>"
  cli use work extra
  assert_code 2
}

test_config_use_regular_file_is_not_an_account() {
  config_setup
  : >"$HOME/.local/share/claude-pm/accounts/file"
  cli use file
  assert_code 1
}

test_config_use_adopted_and_broken() {
  config_setup
  local acc=$HOME/.local/share/claude-pm/accounts
  mkdir -p -- "$HOME/real"
  ln -s -- "$HOME/real" "$acc/adopted"
  cli use adopted
  assert_code 0
}

test_config_use_unwritable_is_1_with_path() {
  need_non_root
  config_setup
  mkdir -p -- "${CFG%/*}"
  chmod 500 "${CFG%/*}"
  cli use work
  chmod 700 "${CFG%/*}"
  assert_code 1
  assert_err_has "$CFG"
  # no leftover temporary files
  set -- "${CFG%/*}"/.config.*
  [ ! -e "$1" ] || fail "temporary file left behind: $1"
}

test_config_use_keeps_file_mode_per_umask() {
  config_setup
  umask 027
  cli use work
  assert_code 0
  set -- "$("$T_LS" -l -- "$CFG")"
  case $1 in
    -rw-r-----*) ;;
    *) fail "unexpected mode: $1" ;;
  esac
}

test_config_writes_only_default_key() {
  config_setup
  config_write '# c\nkeep = me\n'
  cli use work
  cli use main
  [ "$(<"$CFG")" = "# c
keep = me
default=main" ] || fail "unexpected content: $(<"$CFG")"
}

test_config_xdg_config_home_empty_or_relative() {
  config_setup
  XDG_CONFIG_HOME="" cli use work
  assert_code 0
  assert_out_eq "Default account: work (~/.config/claude-pm/config)"
  XDG_CONFIG_HOME=rel/dir cli use work
  assert_code 0
  assert_out_eq "Default account: work (~/.config/claude-pm/config)"
  [ ! -e rel ] || fail "relative XDG dir used"
}

test_config_xdg_config_home_absolute() {
  config_setup
  XDG_CONFIG_HOME=$HOME/xdg cli use work
  assert_code 0
  [ "$(<"$HOME/xdg/claude-pm/config")" = "default=work" ] || fail "config not under XDG_CONFIG_HOME"
}

test_config_xdg_data_home_relative_is_ignored() {
  mkdir -p -- "$HOME/.local/share/claude-pm/accounts/work"
  XDG_DATA_HOME=rel cli use work
  assert_code 0
  XDG_DATA_HOME=$HOME/data cli use work
  assert_code 1
}

test_config_xdg_data_home_symlink_is_canonical() {
  mkdir -p -- "$HOME/real-data/claude-pm/accounts/work"
  ln -s -- "$HOME/real-data" "$HOME/link-data"
  XDG_DATA_HOME=$HOME/link-data cli use work
  assert_code 0
}

test_config_parsing_warnings() {
  config_setup
  config_write '# comment\n\n  default = main \r\nnoequals\nfoo=bar\r\n   # indented comment\n'
  cli use work
  assert_code 0
  assert_err_has "$CFG:4: ignoring line without '='"
  assert_err_has "$CFG:5: unknown key 'foo'"
  case $ERR in
    *:3:* | *:1:* | *:2:* | *:6:*) fail "unexpected warning
$(_show)" ;;
  esac
}

test_config_invalid_default_warns() {
  config_setup
  config_write 'default=Bad Name\ndefault=main\n'
  cli use work
  assert_code 0
  assert_err_has "$CFG:1: invalid account name 'Bad Name', ignoring"
  case $ERR in
    *:2:*) fail "valid line warned" ;;
  esac
}

test_config_last_default_wins_and_no_warning() {
  config_setup
  config_write 'default=main\ndefault=work\n'
  cli use work
  assert_code 0
  assert_no_err
}

test_config_unreadable_warns() {
  need_non_root
  config_setup
  config_write 'default=main\n'
  chmod 000 "$CFG"
  cli use main
  chmod 600 "$CFG" 2>/dev/null || true
  assert_err_has "cannot read $CFG"
}

# config_repeat <char> <n>
config_repeat() {
  local out='' i=0
  while [ "$i" -lt "$2" ]; do
    out=$out$1
    i=$((i + 1))
  done
  printf '%s' "$out"
}

# Direct unit checks of the functions, by sourcing a copy without the final
# `main "$@"` call.
config_unit() {
  local lib=$TEST_ROOT/unit\ $TEST_N.sh
  sed '$d' "$REPO/bin/claude-pm" >"$lib"
  # shellcheck disable=SC1090
  . "$lib"
}

test_config_unit_canon_path_nonexistent() {
  config_unit
  mkdir -p -- "$HOME/real"
  ln -s -- "$HOME/real" "$HOME/link"
  local want=$HOME/real/a/b
  [ "$(canon_path "$HOME/link/a/b")" = "$want" ] || fail "got $(canon_path "$HOME/link/a/b")"
  [ "$(canon_path "$HOME/real")" = "$HOME/real" ] || fail "existing dir changed"
  [ "$(canon_path /)" = / ] || fail "root changed: $(canon_path /)"
  [ "$(canon_path /nonexistent-top/x)" = /nonexistent-top/x ] || fail "top-level missing"
}

test_config_unit_account_kind() {
  config_unit
  ACCOUNTS_DIR=$HOME/acc
  mkdir -p -- "$ACCOUNTS_DIR/d" "$HOME/target"
  : >"$ACCOUNTS_DIR/f"
  ln -s -- "$HOME/target" "$ACCOUNTS_DIR/ad"
  ln -s -- "$HOME/gone" "$ACCOUNTS_DIR/br"
  [ "$(account_kind d)" = dir ] || fail "dir"
  [ "$(account_kind ad)" = adopted ] || fail "adopted"
  [ "$(account_kind br)" = broken ] || fail "broken"
  [ "$(account_kind f)" = other ] || fail "other"
  [ "$(account_kind zz)" = none ] || fail "none"
}

test_config_unit_names() {
  config_unit
  local n
  for n in a work w-1 w_1 0a "$(config_repeat a 40)"; do
    is_valid_name "$n" || fail "should be valid: $n"
  done
  for n in '' Work -x _x 'a/b' 'a b' "$(config_repeat a 41)" 'é' $'a\nb'; do
    ! is_valid_name "$n" || fail "should be invalid: [$n]"
  done
  for n in main run add adopt login logout status list ls use pin unpin which current env exec \
    share remove rm doctor init update uninstall help __accounts; do
    is_reserved "$n" || fail "should be reserved: $n"
  done
  ! is_reserved work || fail "work is not reserved"
}

test_config_unit_tilde() {
  config_unit
  # shellcheck disable=SC2034
  HOME_CANON=$HOME
  # shellcheck disable=SC2088
  [ "$(tilde "$HOME/x/y")" = "~/x/y" ] || fail "tilde under HOME"
  [ "$(tilde /etc/x)" = /etc/x ] || fail "tilde outside HOME"
}

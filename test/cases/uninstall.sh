# shellcheck shell=bash
# Area: uninstall - `uninstall` (rules 61 to 63), always on the copy from cli_copy.

UN_CFG=
UN_DATA=
un_setup() {
  UN_CFG=$HOME/.config/claude-pm
  UN_DATA=$HOME/.local/share/claude-pm
  cli add work
  cli add other
  cli use work
  mkdir -p -- "$HOME/ext" "$HOME/.claude"
  printf 'keep\n' >"$HOME/ext/file"
  printf 'x\n' >"$HOME/.claude/settings.json"
  printf '{}\n' >"$HOME/.claude.json"
  cli adopt ext "$HOME/ext"
  printf '{}\n' >"$UN_DATA/accounts/work/.credentials.json"
  copy_cli
  : >"$MOCK_LOG"
}

un_gone() {
  [ ! -e "$1" ] && [ ! -L "$1" ] || fail "$1 still exists"
}

un_snapshot_keep() {
  snapshot_tree "$HOME/.claude"
  snapshot_tree "$HOME/ext"
  "$T_SHA256SUM" "$HOME/.claude.json" >"$TEST_ROOT/claude.json.sum $TEST_N"
}

un_assert_keep() {
  assert_tree_unchanged "$HOME/.claude"
  assert_tree_unchanged "$HOME/ext"
  local now
  now=$("$T_SHA256SUM" "$HOME/.claude.json")
  [ "$now" = "$(<"$TEST_ROOT/claude.json.sum $TEST_N")" ] || fail "the .claude.json file changed"
}

test_uninstall_keeps_config_and_data() {
  un_setup
  un_snapshot_keep
  snapshot_tree "$UN_CFG"
  snapshot_tree "$UN_DATA"
  cli_copy uninstall
  assert_code 0
  assert_no_err
  assert_out_has "Removed $COPY_BIN"
  assert_out_has "Kept ~/.config/claude-pm"
  assert_out_has "Kept ~/.local/share/claude-pm"
  assert_out_has "Remove the 'claude-pm init' line and the PATH line from your shell startup file."
  un_gone "$COPY_BIN"
  assert_tree_unchanged "$UN_CFG"
  assert_tree_unchanged "$UN_DATA"
  un_assert_keep
  assert_claude_not_called
  assert_no_net
}

test_uninstall_without_config_or_data_lists_nothing_kept() {
  copy_cli
  cli_copy uninstall
  assert_code 0
  un_gone "$COPY_BIN"
  case $OUT in
    *Kept*) fail "nothing should be kept: $OUT" ;;
  esac
}

test_uninstall_symlink_removes_only_the_link() {
  local real=$HOME/real/claude-pm link=$HOME/linkbin/claude-pm
  mkdir -p -- "$HOME/real" "$HOME/linkbin"
  cat <"$REPO/bin/claude-pm" >"$real"
  chmod 755 "$real"
  ln -s -- "$real" "$link"
  _run /dev/null "$link" uninstall
  assert_code 0
  assert_out_has "Removed symlink $link; kept its target $real"
  un_gone "$link"
  [ -f "$real" ] || fail "the target was removed"
}

test_uninstall_yes_without_purge_is_2() {
  un_setup
  snapshot_tree "$HOME/.local"
  cli_copy uninstall -y
  assert_code 2
  assert_err_has "usage: claude-pm uninstall"
  cli_copy uninstall --yes
  assert_code 2
  cli_copy uninstall --bogus
  assert_code 2
  cli_copy uninstall extra
  assert_code 2
  [ -x "$COPY_BIN" ] || fail "executable was removed"
}

test_uninstall_not_writable_is_1() {
  need_non_root
  un_setup
  chmod 555 "${COPY_BIN%/*}"
  # shellcheck disable=SC2064
  trap "chmod 755 '${COPY_BIN%/*}'" EXIT
  snapshot_tree "$UN_DATA"
  cli_copy uninstall --purge -y
  assert_code 1
  assert_err_eq "claude-pm: error: cannot write to ${COPY_BIN%/*}"
  [ -x "$COPY_BIN" ] || fail "executable was removed"
  [ -d "$UN_CFG" ] || fail "config was removed"
  assert_tree_unchanged "$UN_DATA"
  assert_claude_not_called
}

test_uninstall_purge_n_cancels() {
  un_setup
  snapshot_tree "$UN_CFG"
  snapshot_tree "$UN_DATA"
  copy_cli
  cli_copy_in $'n\n' uninstall --purge
  assert_code 0
  assert_out_eq "Cancelled"
  assert_err_eq "Log out of 2 accounts and delete ~/.config/claude-pm and ~/.local/share/claude-pm? [y/N] "
  [ -x "$COPY_BIN" ] || fail "executable was removed"
  assert_tree_unchanged "$UN_CFG"
  assert_tree_unchanged "$UN_DATA"
  assert_claude_not_called
}

test_uninstall_purge_eof_cancels() {
  un_setup
  cli_copy uninstall --purge
  assert_code 0
  assert_out_eq "Cancelled"
  [ -x "$COPY_BIN" ] || fail "executable was removed"
  [ -d "$UN_CFG" ] || fail "config was removed"
  assert_claude_not_called
}

test_uninstall_purge_y_confirms() {
  un_setup
  cli_copy_in $'y\n' uninstall --purge
  assert_code 0
  un_gone "$UN_DATA"
  un_gone "$UN_CFG"
  un_gone "$COPY_BIN"
}

test_uninstall_purge_yes_logs_out_and_deletes() {
  un_setup
  un_snapshot_keep
  cli_copy uninstall --purge -y
  assert_code 0
  assert_no_err
  un_gone "$UN_DATA"
  un_gone "$UN_CFG"
  un_gone "$COPY_BIN"
  assert_out_has "Removed ~/.local/share/claude-pm"
  assert_out_has "Removed ~/.config/claude-pm"
  assert_out_has "Removed $COPY_BIN"
  assert_out_has "Remove the 'claude-pm init' line"
  case $(<"$MOCK_LOG") in
    *"CONFIG=$UN_DATA/accounts/work ACCOUNT=work ARGS=[auth][logout]"*) ;;
    *) fail "work was not logged out: $(<"$MOCK_LOG")" ;;
  esac
  case $(<"$MOCK_LOG") in
    *"ACCOUNT=other ARGS=[auth][logout]"*) ;;
    *) fail "other was not logged out: $(<"$MOCK_LOG")" ;;
  esac
  case $(<"$MOCK_LOG") in
    *"ACCOUNT=ext"*) fail "the adopted account was logged out" ;;
  esac
  un_assert_keep
  assert_no_net
}

test_uninstall_purge_keeps_symlinked_config_target() {
  un_setup
  mkdir -p -- "$HOME/dotfiles"
  printf 'default=work\n' >"$HOME/dotfiles/config"
  rm -rf -- "$UN_CFG"
  ln -s -- "$HOME/dotfiles" "$UN_CFG"
  cli_copy uninstall --purge -y
  assert_code 0
  un_gone "$UN_CFG"
  [ -f "$HOME/dotfiles/config" ] || fail "symlink target was removed"
  assert_out_has "Removed symlink ~/.config/claude-pm; kept its target $HOME/dotfiles"
}

test_uninstall_purge_keeps_config_file_symlink_target() {
  un_setup
  mkdir -p -- "$HOME/dotfiles"
  printf 'default=work\n' >"$HOME/dotfiles/config"
  rm -f -- "$UN_CFG/config"
  ln -s -- "$HOME/dotfiles/config" "$UN_CFG/config"
  cli_copy uninstall --purge -y
  assert_code 0
  un_gone "$UN_CFG"
  [ -f "$HOME/dotfiles/config" ] || fail "config target was removed"
}

test_uninstall_purge_keeps_symlinked_data_target() {
  un_setup
  mv -- "$UN_DATA" "$HOME/elsewhere"
  ln -s -- "$HOME/elsewhere" "$UN_DATA"
  cli_copy uninstall --purge -y
  assert_code 0
  un_gone "$UN_DATA"
  [ -d "$HOME/elsewhere/accounts/work" ] || fail "data target was removed"
}

test_uninstall_purge_uses_the_logical_xdg_paths() {
  un_setup
  mkdir -p -- "$HOME/xdg-data" "$HOME/xdg-config"
  mv -- "$UN_DATA" "$HOME/xdg-data/claude-pm"
  mv -- "$UN_CFG" "$HOME/xdg-config/claude-pm"
  export XDG_DATA_HOME=$HOME/xdg-data XDG_CONFIG_HOME=$HOME/xdg-config
  cli_copy uninstall --purge -y
  assert_code 0
  un_gone "$HOME/xdg-data/claude-pm"
  un_gone "$HOME/xdg-config/claude-pm"
  [ -d "$HOME/xdg-data" ] || fail "the XDG base was removed"
  [ -d "$HOME/ext" ] || fail "adopted directory was removed"
}

test_uninstall_purge_without_data_works() {
  copy_cli
  cli_copy uninstall --purge -y
  assert_code 0
  un_gone "$COPY_BIN"
  assert_err_eq ""
}

test_uninstall_purge_without_claude_warns_and_goes_on() {
  un_setup
  PATH=$SANDBOX_BIN
  cli_copy uninstall --purge -y
  assert_code 0
  assert_err_has "claude not found; skipped logout for 'work'"
  un_gone "$UN_DATA"
  un_gone "$COPY_BIN"
}

test_uninstall_logout_failure_warns_and_goes_on() {
  un_setup
  export FAKE_CLAUDE_EXIT=1
  cli_copy uninstall --purge -y
  assert_code 0
  assert_err_has "logout failed for 'work'"
  un_gone "$UN_DATA"
  un_gone "$COPY_BIN"
}

# shellcheck shell=bash
# Area: install - install.sh (rules 53 to 56, 64, 68).

INST_DIR=
inst_setup() {
  INST_DIR=$HOME/.local/bin
}

# inst_leftovers: fails when a temporary file of the installer is left behind.
inst_leftovers() {
  local f
  for f in "${1:-$INST_DIR}"/.claude-pm.install.*; do
    [ ! -e "$f" ] || fail "temporary file left behind: $f"
  done
}

inst_version_of() {
  sed -n 's/^readonly VERSION="\([0-9][0-9.]*\)"$/\1/p' "$1"
}

inst_mode() {
  "$T_LS" -l "$1" | { read -r m _; printf '%s' "$m"; }
}

inst_nothing_installed() {
  [ ! -e "$INST_DIR/claude-pm" ] || fail "claude-pm was installed"
  inst_leftovers
}

# --- clean install ---

test_install_clean() {
  inst_setup
  make_latest 1.1.0
  installer
  assert_code 0
  assert_no_err
  case $OUT in
    "Installed claude-pm 1.1.0 to $INST_DIR/claude-pm"*) ;;
    *) fail "unexpected stdout
$(_show)" ;;
  esac
  [ "$(inst_mode "$INST_DIR/claude-pm")" = "-rwxr-xr-x" ] || fail "mode is not 755"
  [ "$(inst_version_of "$INST_DIR/claude-pm")" = 1.1.0 ] || fail "wrong version installed"
  inst_leftovers
  case $(<"$NET_LOG") in
    *"/releases/latest/download/claude-pm.sha256"*"/releases/latest/download/claude-pm"*) ;;
    *) fail "unexpected URLs: $(<"$NET_LOG")" ;;
  esac
  _run /dev/null "$INST_DIR/claude-pm" --version
  assert_code 0
  assert_out_eq "claude-pm 1.1.0"
}

test_install_does_not_touch_config_or_data() {
  inst_setup
  make_latest 1.1.0
  installer
  assert_code 0
  [ ! -e "$HOME/.config" ] || fail "config dir was created"
  [ ! -e "$HOME/.local/share" ] || fail "data dir was created"
  [ ! -e "$HOME/.bashrc" ] && [ ! -e "$HOME/.zshrc" ] || fail "a shell file was created"
  assert_claude_not_called
}

test_install_with_wget_only() {
  inst_setup
  make_latest 1.1.0
  local d=$TEST_ROOT/wgetonly\ $TEST_N
  mkdir -p -- "$d"
  ln -s -- "$MOCK_BIN/wget" "$d/wget"
  PATH="$d:$SANDBOX_BIN"
  export PATH
  installer
  assert_code 0
  [ "$(inst_version_of "$INST_DIR/claude-pm")" = 1.1.0 ] || fail "wrong version installed"
}

# --- CLAUDE_PM_BIN_DIR ---

test_install_custom_bin_dir() {
  make_latest 1.1.0
  local d=$HOME/custom\ bin/sub
  CLAUDE_PM_BIN_DIR=$d installer
  assert_code 0
  case $OUT in
    "Installed claude-pm 1.1.0 to $d/claude-pm"*) ;;
    *) fail "unexpected stdout
$(_show)" ;;
  esac
  [ -x "$d/claude-pm" ] || fail "not installed in the custom dir"
  [ ! -e "$HOME/.local" ] || fail "default dir was created"
  inst_leftovers "$d"
}

test_install_custom_bin_dir_works_without_home() {
  make_latest 1.1.0
  local d=$HOME/nohome\ bin
  unset HOME
  CLAUDE_PM_BIN_DIR=$d installer
  assert_code 0
  case $ERR in *"unbound variable"*) fail "unbound variable
$(_show)" ;; esac
  [ -x "$d/claude-pm" ] || fail "not installed in the custom dir"
}

test_install_relative_bin_dir_is_2() {
  make_latest 1.1.0
  snapshot_tree "$HOME"
  CLAUDE_PM_BIN_DIR=bin installer
  assert_code 2
  assert_err_has "CLAUDE_PM_BIN_DIR must be an absolute path"
  assert_out_empty
  assert_tree_unchanged "$HOME"
  assert_no_net
}

# --- CLAUDE_PM_VERSION ---

test_install_version_with_and_without_v() {
  inst_setup
  make_release 0.9.0
  CLAUDE_PM_VERSION=0.9.0 installer
  assert_code 0
  assert_out_has "Installed claude-pm 0.9.0 to"
  case $(<"$NET_LOG") in
    *"/releases/download/v0.9.0/claude-pm.sha256"*"/releases/download/v0.9.0/claude-pm"*) ;;
    *) fail "unexpected URLs: $(<"$NET_LOG")" ;;
  esac
  rm -rf -- "$HOME/.local"
  CLAUDE_PM_VERSION=v0.9.0 installer
  assert_code 0
  [ "$(inst_version_of "$INST_DIR/claude-pm")" = 0.9.0 ] || fail "wrong version installed"
}

test_install_invalid_version_is_2() {
  local v
  for v in 1.0 abc v1.2.3.4 '1.0.0; rm'; do
    snapshot_tree "$HOME"
    CLAUDE_PM_VERSION=$v installer
    assert_code 2
    assert_err_has "invalid version"
    assert_tree_unchanged "$HOME"
    assert_no_net
  done
}

test_install_missing_version_is_1() {
  inst_setup
  make_latest 1.1.0
  CLAUDE_PM_VERSION=7.7.7 installer
  assert_code 1
  assert_err_eq "claude-pm: error: version v7.7.7 not found"
  assert_out_empty
  inst_nothing_installed
}

# --- failures leave nothing ---

test_install_checksum_mismatch() {
  inst_setup
  make_latest 1.1.0
  printf '%s  claude-pm\n' "0000000000000000000000000000000000000000000000000000000000000000" >"$FIXTURES/releases/latest/download/claude-pm.sha256"
  installer
  assert_code 1
  assert_err_eq "claude-pm: error: checksum mismatch; nothing was installed"
  assert_out_empty
  inst_nothing_installed
}

test_install_invalid_checksum_file() {
  inst_setup
  make_latest 1.1.0
  printf 'garbage\n' >"$FIXTURES/releases/latest/download/claude-pm.sha256"
  installer
  assert_code 1
  assert_err_has "invalid checksum file"
  inst_nothing_installed
}

test_install_not_a_release() {
  inst_setup
  make_latest 1.1.0
  local d=$FIXTURES/releases/latest/download
  printf '#!/bin/sh\necho hi\n' >"$d/claude-pm"
  (cd -- "$d" && "$T_SHA256SUM" claude-pm >claude-pm.sha256)
  installer
  assert_code 1
  assert_err_eq "claude-pm: error: downloaded file is not a claude-pm release"
  inst_nothing_installed
}

test_install_network_failure() {
  inst_setup
  make_latest 1.1.0
  FAKE_NET=fail installer
  assert_code 1
  assert_err_has "could not download"
  assert_out_empty
  inst_nothing_installed
}

test_install_partial_download() {
  inst_setup
  make_latest 1.1.0
  FAKE_NET=partial installer
  assert_code 1
  assert_err_has "could not download"
  inst_nothing_installed
}

test_install_without_sha256sum_does_nothing() {
  sandbox_without sha256sum
  make_latest 1.1.0
  snapshot_tree "$HOME"
  installer
  assert_code 1
  assert_err_eq "claude-pm: error: install needs sha256sum"
  assert_out_empty
  assert_tree_unchanged "$HOME"
  assert_no_net
  [ ! -e "$HOME/.local" ] || fail "the destination dir was created"
}

test_install_without_curl_and_wget() {
  make_latest 1.1.0
  PATH=$SANDBOX_BIN
  export PATH
  snapshot_tree "$HOME"
  installer
  assert_code 1
  assert_err_eq "claude-pm: error: install needs curl or wget"
  assert_tree_unchanged "$HOME"
  assert_no_net
}

# --- existing installs ---

test_install_over_older_version() {
  inst_setup
  make_latest 1.1.0
  mkdir -p -- "$INST_DIR"
  sed 's/^readonly VERSION="[0-9.]*"$/readonly VERSION="0.5.0"/' "$REPO/bin/claude-pm" >"$INST_DIR/claude-pm"
  chmod 755 "$INST_DIR/claude-pm"
  installer
  assert_code 0
  case $OUT in
    "Updated claude-pm 0.5.0 -> 1.1.0 ($INST_DIR/claude-pm)"*) ;;
    *) fail "unexpected stdout
$(_show)" ;;
  esac
  [ "$(inst_version_of "$INST_DIR/claude-pm")" = 1.1.0 ] || fail "not replaced"
  inst_leftovers
}

test_install_same_version_is_not_replaced() {
  inst_setup
  make_latest 1.1.0
  installer
  assert_code 0
  snapshot_tree "$INST_DIR"
  installer
  assert_code 0
  case $OUT in
    "claude-pm 1.1.0 is already installed at $INST_DIR/claude-pm"*) ;;
    *) fail "unexpected stdout
$(_show)" ;;
  esac
  assert_tree_unchanged "$INST_DIR"
}

test_install_replaces_a_symlink_and_keeps_target() {
  inst_setup
  make_latest 1.1.0
  mkdir -p -- "$INST_DIR" "$HOME/src"
  printf 'original\n' >"$HOME/src/claude-pm"
  ln -s -- "$HOME/src/claude-pm" "$INST_DIR/claude-pm"
  snapshot_tree "$HOME/src"
  installer
  assert_code 0
  assert_out_has "replaced the symlink to $HOME/src/claude-pm; the target was not changed"
  [ ! -L "$INST_DIR/claude-pm" ] || fail "still a symlink"
  [ "$(inst_version_of "$INST_DIR/claude-pm")" = 1.1.0 ] || fail "not replaced"
  assert_tree_unchanged "$HOME/src"
}

# --- PATH and init hints ---

test_install_path_hint_bash() {
  inst_setup
  make_latest 1.1.0
  SHELL=/bin/bash installer
  assert_code 0
  assert_out_has '$HOME/.local/bin is not in your PATH.'
  assert_out_has 'Add this line to ~/.bashrc:'
  assert_out_has '  export PATH="$HOME/.local/bin:$PATH"'
  assert_out_has 'eval "$(claude-pm init bash)"'
  assert_out_has '--wrapper'
}

test_install_path_hint_zsh() {
  inst_setup
  make_latest 1.1.0
  SHELL=/usr/bin/zsh installer
  assert_code 0
  assert_out_has 'Add this line to ~/.zshrc:'
  assert_out_has '  export PATH="$HOME/.local/bin:$PATH"'
  assert_out_has 'eval "$(claude-pm init zsh)"'
}

test_install_path_hint_fish() {
  inst_setup
  make_latest 1.1.0
  SHELL=/usr/bin/fish installer
  assert_code 0
  assert_out_has '  fish_add_path $HOME/.local/bin'
  assert_out_has 'claude-pm init fish | source'
  case $OUT in *'export PATH'*) fail "fish must not get an export line" ;; esac
}

test_install_path_hint_other_shell() {
  inst_setup
  make_latest 1.1.0
  SHELL=/bin/sh installer
  assert_code 0
  assert_out_has "your shell's startup file"
  assert_out_has '  export PATH="$HOME/.local/bin:$PATH"'
}

test_install_path_hint_outside_home_is_literal() {
  make_latest 1.1.0
  local d=$TEST_ROOT/elsewhere\ $TEST_N
  SHELL=/bin/bash CLAUDE_PM_BIN_DIR=$d installer
  assert_code 0
  assert_out_has "export PATH=\"$d:\$PATH\""
}

test_install_no_path_hint_when_dir_in_path() {
  inst_setup
  make_latest 1.1.0
  PATH="$INST_DIR:$PATH"
  export PATH
  SHELL=/bin/bash installer
  assert_code 0
  case $OUT in *'is not in your PATH'*) fail "unexpected PATH hint" ;; esac
  assert_out_has 'eval "$(claude-pm init bash)"'
}

# --- truncated script (curl | bash) ---

test_install_truncated_script_runs_nothing() {
  local size last cut n
  make_latest 1.1.0
  size=$("$T_FIND" "$REPO/install.sh" -printf '%s')
  last=10 # length of the last line, main "$@" and its newline
  snapshot_tree "$HOME"
  for cut in $((size / 10)) $((size / 4)) $((size / 2)) $((size * 3 / 4)) $((size - last - 1)) $((size - last)); do
    n=$cut
    _run /dev/null bash -c "$("$T_HEAD" -c "$n" "$REPO/install.sh")"
    [ -z "$OUT" ] || fail "cut at $n printed on stdout
$(_show)"
    assert_tree_unchanged "$HOME"
    assert_no_net
  done
}

# --- rule 68 ---

# inst_refuses <expected stderr>: the file and `bash -c "$(cat file)"` both refuse.
inst_refuses() {
  local want=$1 how d=$TEST_ROOT/dest\ $TEST_N
  make_latest 1.1.0
  snapshot_tree "$HOME"
  for how in file text; do
    : >"$UNAME_LOG"
    if [ "$how" = file ]; then
      CLAUDE_PM_BIN_DIR=$d CLAUDE_PM_VERSION=1.1.0 installer
    else
      CLAUDE_PM_BIN_DIR=$d CLAUDE_PM_VERSION=1.1.0 _run /dev/null bash -c "$(cat "$REPO/install.sh")"
    fi
    [ "$CODE" = 1 ] || fail "[$how] expected exit 1, got $CODE
$(_show)"
    [ "$ERR" = "$want" ] || fail "[$how] stderr differs
expected: [$want]
$(_show)"
    assert_out_empty
    [ ! -e "$d" ] || fail "[$how] the destination dir was created"
    assert_tree_unchanged "$HOME"
    assert_no_net
    assert_uname_called
  done
}

test_install_platform_darwin() {
  fake_uname Darwin
  inst_refuses "claude-pm: error: macOS not supported yet; claude-pm runs on Linux and WSL only"
}

test_install_platform_freebsd() {
  fake_uname FreeBSD
  inst_refuses "claude-pm: error: unsupported operating system 'FreeBSD'; claude-pm runs on Linux and WSL only"
}

test_install_platform_mingw() {
  fake_uname MINGW64_NT-10.0
  inst_refuses "claude-pm: error: unsupported operating system 'MINGW64_NT-10.0'; claude-pm runs on Linux and WSL only"
}

test_install_platform_cygwin() {
  fake_uname CYGWIN_NT-10.0
  inst_refuses "claude-pm: error: unsupported operating system 'CYGWIN_NT-10.0'; claude-pm runs on Linux and WSL only"
}

test_install_platform_refuses_before_reading_variables() {
  fake_uname Darwin
  CLAUDE_PM_BIN_DIR=relative CLAUDE_PM_VERSION=bogus installer
  assert_code 1
  assert_err_has "macOS not supported yet"
}

test_install_platform_failing_uname_is_unknown() {
  fake_uname --fail
  inst_refuses "claude-pm: error: unsupported operating system 'unknown'; claude-pm runs on Linux and WSL only"
}

test_install_platform_linux_continues() {
  inst_setup
  make_latest 1.1.0
  fake_uname Linux
  installer
  assert_code 0
  assert_uname_called
}

# --- VS Code steps (rules 23 to 25) ---

# inst_fake_old <version>: a fake release without `init vscode` (exits 2).
inst_fake_old() {
  local dir=$FIXTURES/releases/latest/download
  mkdir -p -- "$dir"
  printf '#!/bin/sh\nreadonly VERSION="%s"\nprintf "usage: nope\\n" >&2\nexit 2\n' "$1" >"$dir/claude-pm"
  chmod 755 "$dir/claude-pm"
  (cd -- "$dir" && "$T_SHA256SUM" claude-pm >claude-pm.sha256)
}

test_install_vscode_steps_after_init_hint() {
  inst_setup
  make_latest 1.1.0
  installer
  assert_code 0
  assert_no_err
  assert_out_has "\"claudeCode.claudeProcessWrapper\": \"$INST_DIR/claude-pm\""
  assert_out_has "Developer: Reload Window"
  case $OUT in
    *"Add --wrapper to also define"*"claudeCode.claudeProcessWrapper"*) ;;
    *) fail "VS Code lines not after the init hint
$(_show)" ;;
  esac
}

test_install_vscode_steps_on_update() {
  inst_setup
  make_latest 1.1.0
  mkdir -p -- "$INST_DIR"
  sed 's/^readonly VERSION="[0-9.]*"$/readonly VERSION="0.5.0"/' "$REPO/bin/claude-pm" >"$INST_DIR/claude-pm"
  chmod 755 "$INST_DIR/claude-pm"
  installer
  assert_code 0
  assert_out_has "Updated claude-pm 0.5.0 -> 1.1.0"
  assert_out_has "\"claudeCode.claudeProcessWrapper\": \"$INST_DIR/claude-pm\""
}

test_install_vscode_path_is_clean_with_dotdot() {
  make_latest 1.1.0
  mkdir -p -- "$HOME/a/b"
  CLAUDE_PM_BIN_DIR=$HOME/a/b/../b/bin installer
  assert_code 0
  assert_out_has "\"claudeCode.claudeProcessWrapper\": \"$HOME/a/b/bin/claude-pm\""
  local l
  while IFS= read -r l; do
    case $l in
      '"claudeCode.'*) case $l in *'/../'*) fail "unclean path in the VS Code line: $l" ;; esac ;;
    esac
  done <<<"$OUT"
}

test_install_vscode_wsl_step() {
  inst_setup
  make_latest 1.1.0
  WSL_DISTRO_NAME=Ubuntu installer
  assert_code 0
  assert_out_has "Remote Settings"
}

test_install_same_version_has_no_vscode_steps() {
  inst_setup
  make_latest 1.1.0
  installer
  assert_code 0
  installer
  assert_code 0
  assert_out_has "is already installed at"
  case $OUT in
    *claudeProcessWrapper*) fail "VS Code steps shown on same version" ;;
    *"claude-pm init"*) fail "init hint shown on same version" ;;
  esac
}

test_install_old_release_without_init_vscode() {
  inst_setup
  inst_fake_old 1.0.0
  installer
  assert_code 0
  assert_out_has "Installed claude-pm 1.0.0 to"
  assert_no_err
  case $OUT in
    *claudeProcessWrapper*|*usage*) fail "VS Code text shown for an old release
$(_show)" ;;
  esac
}

test_install_empty_home_has_no_vscode_steps() {
  make_latest 1.1.0
  local d=$TEST_ROOT/emptyhome\ bin
  HOME='' CLAUDE_PM_BIN_DIR=$d installer
  assert_code 0
  assert_out_has "Installed claude-pm 1.1.0 to $d/claude-pm"
  assert_no_err
  case $OUT in *claudeProcessWrapper*) fail "VS Code steps shown with empty HOME" ;; esac
}

test_install_leaves_vscode_files_alone() {
  inst_setup
  make_latest 1.1.0
  mkdir -p -- "$HOME/.config/Code/User" "$HOME/.vscode-server/data/Machine"
  printf '{ "a": 1 }\n' >"$HOME/.config/Code/User/settings.json"
  printf '{ "b": 2 }\n' >"$HOME/.vscode-server/data/Machine/settings.json"
  snapshot_tree "$HOME/.config/Code"
  snapshot_tree "$HOME/.vscode-server"
  installer
  assert_code 0
  assert_tree_unchanged "$HOME/.config/Code"
  assert_tree_unchanged "$HOME/.vscode-server"
}

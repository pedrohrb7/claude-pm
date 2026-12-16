# shellcheck shell=bash
# Area: update - `update` (rules 53 to 60), always on the copy from cli_copy.

# upd_leftovers: fails when a temporary file of update is left next to the binary.
upd_leftovers() {
  local f
  for f in "${COPY_BIN%/*}"/.claude-pm.update.*; do
    [ ! -e "$f" ] || fail "temporary file left behind: $f"
  done
}

# upd_intact: the copy was not changed (still the repo version).
upd_intact() {
  [ "$(release_version_of "$COPY_BIN")" = "$(repo_version)" ] || fail "the executable was changed"
  upd_leftovers
}

release_version_of() {
  sed -n 's/^readonly VERSION="\([0-9][0-9.]*\)"$/\1/p' "$1"
}

test_update_to_latest() {
  copy_cli
  make_latest 9.1.0
  cli_copy update
  assert_code 0
  assert_out_eq "claude-pm updated: $(repo_version) -> 9.1.0"
  assert_no_err
  [ "$(release_version_of "$COPY_BIN")" = 9.1.0 ] || fail "executable was not replaced"
  [ -x "$COPY_BIN" ] || fail "executable lost its mode"
  upd_leftovers
  case $(<"$NET_LOG") in
    *"/releases/latest/download/claude-pm.sha256"*"/releases/latest/download/claude-pm"*) ;;
    *) fail "unexpected URLs: $(<"$NET_LOG")" ;;
  esac
  cli_copy --version
  assert_out_eq "claude-pm 9.1.0"
}

test_update_mode_is_755() {
  copy_cli
  chmod 700 "$COPY_BIN"
  make_latest 9.1.0
  cli_copy update
  assert_code 0
  [ "$("$T_LS" -l "$COPY_BIN" | { read -r m _; printf '%s' "$m"; })" = "-rwxr-xr-x" ] || fail "mode is not 755"
}

test_update_already_up_to_date() {
  copy_cli
  make_latest "$(repo_version)"
  snapshot_tree "${COPY_BIN%/*}"
  cli_copy update
  assert_code 0
  assert_out_eq "claude-pm is already up to date ($(repo_version))"
  assert_tree_unchanged "${COPY_BIN%/*}"
}

test_update_specific_version_with_and_without_v() {
  copy_cli
  make_release 0.9.0
  cli_copy update --version 0.9.0
  assert_code 0
  assert_out_eq "claude-pm updated: $(repo_version) -> 0.9.0"
  case $(<"$NET_LOG") in
    *"/releases/download/v0.9.0/claude-pm.sha256"*"/releases/download/v0.9.0/claude-pm"*) ;;
    *) fail "unexpected URLs: $(<"$NET_LOG")" ;;
  esac
  rm -rf -- "$HOME/.local"
  copy_cli
  cli_copy update --version v0.9.0
  assert_code 0
  assert_out_eq "claude-pm updated: $(repo_version) -> 0.9.0"
  rm -rf -- "$HOME/.local"
  copy_cli
  cli_copy update --version=v0.9.0
  assert_code 0
  assert_out_eq "claude-pm updated: $(repo_version) -> 0.9.0"
}

test_update_missing_version_is_1() {
  copy_cli
  snapshot_tree "${COPY_BIN%/*}"
  cli_copy update --version 9.9.9
  assert_code 1
  assert_err_eq "claude-pm: error: version v9.9.9 not found"
  assert_out_empty
  assert_tree_unchanged "${COPY_BIN%/*}"
}

test_update_malformed_version_is_2() {
  local v
  copy_cli
  snapshot_tree "${COPY_BIN%/*}"
  for v in abc 1.0 1.0.0.0 v 1.0.x ''; do
    cli_copy update --version "$v"
    assert_code 2
    assert_out_empty
  done
  cli_copy update --version
  assert_code 2
  cli_copy update extra
  assert_code 2
  assert_no_net
  assert_tree_unchanged "${COPY_BIN%/*}"
}

test_update_checksum_mismatch_is_1() {
  copy_cli
  make_latest 9.1.0
  printf '%s  claude-pm\n' "$(printf '%064d' 0)" >"$FIXTURES/releases/latest/download/claude-pm.sha256"
  snapshot_tree "${COPY_BIN%/*}"
  cli_copy update
  assert_code 1
  assert_err_eq "claude-pm: error: checksum mismatch; nothing was changed"
  assert_tree_unchanged "${COPY_BIN%/*}"
}

test_update_malformed_checksum_file_is_1() {
  copy_cli
  make_latest 9.1.0
  printf 'not a checksum\n' >"$FIXTURES/releases/latest/download/claude-pm.sha256"
  snapshot_tree "${COPY_BIN%/*}"
  cli_copy update
  assert_code 1
  assert_err_has "invalid checksum file"
  assert_tree_unchanged "${COPY_BIN%/*}"
}

test_update_not_a_release_is_1() {
  copy_cli
  make_latest 9.1.0
  printf '#!/bin/sh\necho hi\n' >"$FIXTURES/releases/latest/download/claude-pm"
  (cd "$FIXTURES/releases/latest/download" && "$T_SHA256SUM" claude-pm >claude-pm.sha256)
  snapshot_tree "${COPY_BIN%/*}"
  cli_copy update
  assert_code 1
  assert_err_eq "claude-pm: error: downloaded file is not a claude-pm release"
  assert_tree_unchanged "${COPY_BIN%/*}"
}

test_update_network_down_is_1() {
  copy_cli
  make_latest 9.1.0
  export FAKE_NET=fail
  cli_copy update
  assert_code 1
  assert_err_has "could not download https://github.com/pedrohrb7/claude-pm/releases/latest/download/claude-pm.sha256"
  upd_intact
}

test_update_partial_download_is_1() {
  copy_cli
  make_latest 9.1.0
  export FAKE_NET=partial
  cli_copy update
  assert_code 1
  assert_err_has "could not download"
  upd_intact
}

test_update_only_wget() {
  local d
  copy_cli
  make_latest 9.1.0
  d=$TEST_ROOT/wgetonly\ $TEST_N
  mkdir -p -- "$d"
  ln -s -- "$MOCK_BIN/wget" "$d/wget"
  PATH="$d:$SANDBOX_BIN"
  cli_copy update
  assert_code 0
  assert_out_eq "claude-pm updated: $(repo_version) -> 9.1.0"
  [ -s "$NET_LOG" ] || fail "wget was not used"
}

test_update_wget_not_found_with_version() {
  local d
  copy_cli
  d=$TEST_ROOT/wgetonly\ $TEST_N
  mkdir -p -- "$d"
  ln -s -- "$MOCK_BIN/wget" "$d/wget"
  PATH="$d:$SANDBOX_BIN"
  cli_copy update --version 9.9.9
  assert_code 1
  assert_err_eq "claude-pm: error: version v9.9.9 not found"
}

test_update_without_curl_and_wget_is_1() {
  copy_cli
  make_latest 9.1.0
  PATH=$SANDBOX_BIN
  snapshot_tree "${COPY_BIN%/*}"
  cli_copy update
  assert_code 1
  assert_err_eq "claude-pm: error: update needs curl or wget"
  assert_no_net
  assert_tree_unchanged "${COPY_BIN%/*}"
}

test_update_without_sha256sum_is_1() {
  copy_cli
  make_latest 9.1.0
  sandbox_without sha256sum
  snapshot_tree "${COPY_BIN%/*}"
  cli_copy update
  assert_code 1
  assert_err_eq "claude-pm: error: update needs sha256sum"
  assert_no_net
  assert_tree_unchanged "${COPY_BIN%/*}"
}

test_update_dir_not_writable_is_1() {
  need_non_root
  copy_cli
  make_latest 9.1.0
  chmod 555 "${COPY_BIN%/*}"
  # shellcheck disable=SC2064
  trap "chmod 755 '${COPY_BIN%/*}'" EXIT
  cli_copy update
  assert_code 1
  assert_err_eq "claude-pm: error: cannot write to ${COPY_BIN%/*}"
  assert_no_net
}

test_update_symlink_is_1_without_network() {
  local real=$HOME/real/claude-pm link=$HOME/linkbin/claude-pm
  mkdir -p -- "$HOME/real" "$HOME/linkbin"
  cat <"$REPO/bin/claude-pm" >"$real"
  chmod 755 "$real"
  ln -s -- "$real" "$link"
  make_latest 9.1.0
  _run /dev/null "$link" update
  assert_code 1
  assert_err_eq "claude-pm: error: this claude-pm is a symlink to $real; it was not installed by install.sh. Update it from its source."
  assert_no_net
  assert_link_to "$link" "$real"
  [ "$(release_version_of "$real")" = "$(repo_version)" ] || fail "target changed"
}

test_update_no_other_command_uses_the_network() {
  cli add work
  cli list
  cli which
  cli doctor
  cli env work
  cli use work
  cli pin work
  cli unpin
  cli init bash
  cli help
  cli --version
  assert_no_net
}

test_update_is_in_help() {
  cli help
  assert_out_has "update [--version X]"
}

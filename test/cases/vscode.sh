# shellcheck shell=bash
# Area: vscode - 'init vscode' (rules 18 to 22 and 37).

VSC_KEY='"claudeCode.claudeProcessWrapper": '

# vsc_decode <json string literal>: the text of a JSON string made of \\ and \" escapes.
vsc_decode() {
  local s=$1 out='' c
  s=${s#\"}
  s=${s%\"}
  while [ -n "$s" ]; do
    c=${s:0:1}
    s=${s:1}
    if [ "$c" = '\' ]; then
      c=${s:0:1}
      s=${s:1}
    fi
    out=$out$c
  done
  printf '%s' "$out"
}

# vsc_check_line <expected path>: stdout is one line, the key and a JSON string that decodes to the path.
vsc_check_line() {
  local want=$1 val
  case $OUT in
    *$'\n'*) fail "stdout is more than one line
$(_show)" ;;
  esac
  case $OUT in
    "$VSC_KEY"\"*\") ;;
    *) fail "stdout is not the settings line
$(_show)" ;;
  esac
  val=${OUT#"$VSC_KEY"}
  [ "$(vsc_decode "$val")" = "$want" ] || fail "decoded path differs: [$(vsc_decode "$val")] vs [$want]
$(_show)"
  if [ -n "$T_PYTHON3" ]; then
    printf '{%s}' "$OUT" | "$T_PYTHON3" -c '
import json, sys
d = json.load(sys.stdin)
sys.exit(0 if d["claudeCode.claudeProcessWrapper"] == sys.argv[1] else 1)
' "$want" || fail "json.loads rejected or changed the line
$(_show)"
  fi
}

# vsc_copy <dir>: a copy of bin/claude-pm as <dir>/claude-pm.
vsc_copy() {
  mkdir -p -- "$1"
  cat <"$REPO/bin/claude-pm" >"$1/claude-pm"
  chmod 755 "$1/claude-pm"
}

vsc_phys() { (cd -P -- "$1" && pwd -P); }

VSC_STEPS_TAIL='  2. Paste the "claudeCode.claudeProcessWrapper" line above inside the top-level { } of that file; add a comma after it if another entry follows.
  3. Run "Developer: Reload Window".
  4. In the workspace folder, run '"'claude-pm which'"' to see the account the panel uses.
  Known limitation: with the wrapper on, the extension turns off its access to your terminals and tabs, and a conversation may start in another permission mode.
  See: https://code.claude.com/docs/en/vs-code-settings#run-your-own-claude-code-binary'

test_vscode_init_prints_line_and_linux_steps() {
  if grep -q icrosoft /proc/version 2>/dev/null; then
    skip "running inside WSL"
  fi
  cli init vscode
  assert_code 0
  assert_out_eq "$VSC_KEY\"$REPO/bin/claude-pm\""
  assert_err_eq 'To use claude-pm in the Claude Code panel of VS Code:
  1. Run "Preferences: Open User Settings (JSON)" from the Command Palette (Ctrl+Shift+P).
'"$VSC_STEPS_TAIL"
  assert_claude_not_called
}

test_vscode_init_wsl_step_one() {
  WSL_DISTRO_NAME=Ubuntu
  export WSL_DISTRO_NAME
  cli init vscode
  assert_code 0
  assert_out_eq "$VSC_KEY\"$REPO/bin/claude-pm\""
  assert_err_eq 'To use claude-pm in the Claude Code panel of VS Code:
  1. In a VS Code window connected to WSL, run "Preferences: Open Remote Settings (JSON)" from the Command Palette (Ctrl+Shift+P).
'"$VSC_STEPS_TAIL"
}

test_vscode_init_does_not_touch_vscode_files() {
  mkdir -p -- "$HOME/.config/Code/User" "$HOME/.vscode-server/data/Machine"
  printf '%s\n' '{"a": 1}' >"$HOME/.config/Code/User/settings.json"
  printf '%s\n' '{"b": 2}' >"$HOME/.vscode-server/data/Machine/settings.json"
  snapshot_tree "$HOME"
  cli init vscode
  assert_code 0
  assert_tree_unchanged "$HOME"
}

test_vscode_init_json_for_space_quote_and_backslash() {
  local dir name
  for name in 'with space' 'with"quote' 'with\back' 'a"b\c d'; do
    dir=$TEST_ROOT/$TEST_N/$name
    vsc_copy "$dir"
    _run /dev/null "$dir/claude-pm" init vscode
    assert_code 0
    vsc_check_line "$dir/claude-pm"
  done
}

test_vscode_init_relative_dot_slash() {
  local dir=$TEST_ROOT/rel\ $TEST_N
  vsc_copy "$dir"
  cd "$dir" || fail "cd"
  _run /dev/null ./claude-pm init vscode
  assert_code 0
  vsc_check_line "$(vsc_phys "$dir")/claude-pm"
}

test_vscode_init_dotdot_segments() {
  local dir=$TEST_ROOT/dd\ $TEST_N
  vsc_copy "$dir/sub"
  mkdir -p -- "$dir/other"
  _run /dev/null "$dir/other/../sub/claude-pm" init vscode
  assert_code 0
  vsc_check_line "$(vsc_phys "$dir")/sub/claude-pm"
}

test_vscode_init_dotdot_after_symlinked_dir_follows_the_kernel() {
  local dir=$TEST_ROOT/dl\ $TEST_N
  mkdir -p -- "$dir/real/deep" "$dir/up"
  vsc_copy "$dir/real"
  ln -s -- "$dir/real/deep" "$dir/up/link"
  # up/link/.. is real/, not up/
  _run /dev/null "$dir/up/link/../claude-pm" init vscode
  assert_code 0
  vsc_check_line "$(vsc_phys "$dir")/real/claude-pm"
}

test_vscode_init_double_slash() {
  local dir=$TEST_ROOT/ds\ $TEST_N
  vsc_copy "$dir"
  _run /dev/null "$dir//claude-pm" init vscode
  assert_code 0
  vsc_check_line "$(vsc_phys "$dir")/claude-pm"
}

test_vscode_init_symlink_keeps_the_link_path() {
  local dir=$TEST_ROOT/sl\ $TEST_N
  vsc_copy "$dir/real"
  mkdir -p -- "$dir/bin"
  ln -s -- "$dir/real/claude-pm" "$dir/bin/claude-pm"
  _run /dev/null "$dir/bin/claude-pm" init vscode
  assert_code 0
  vsc_check_line "$dir/bin/claude-pm"
}

test_vscode_init_symlink_with_dotdot_keeps_the_link_name() {
  local dir=$TEST_ROOT/sd\ $TEST_N
  vsc_copy "$dir/real"
  mkdir -p -- "$dir/bin" "$dir/x"
  ln -s -- "$dir/real/claude-pm" "$dir/bin/claude-pm"
  _run /dev/null "$dir/x/../bin/claude-pm" init vscode
  assert_code 0
  vsc_check_line "$(vsc_phys "$dir")/bin/claude-pm"
}

test_vscode_init_control_character_in_path_is_1() {
  local dir=$TEST_ROOT/cc\ $TEST_N/$'a\tb'
  vsc_copy "$dir"
  _run /dev/null "$dir/claude-pm" init vscode
  assert_code 1
  assert_out_empty
  assert_err_has "the path of claude-pm has control characters; VS Code needs a plain absolute path: "
  case $ERR in
    *$'\t'*) fail "stderr still has the control character" ;;
  esac
}

test_vscode_init_syntax_errors_are_2() {
  local a
  for a in "vscode --wrapper" "vscode bash" "bash vscode" "vscode x" "vscode vscode" "--wrapper vscode"; do
    # shellcheck disable=SC2086
    cli init $a
    assert_code 2
    assert_out_empty
    assert_err_eq "claude-pm: error: usage: claude-pm init <bash|zsh|fish> [--wrapper] | init vscode"
  done
}

test_vscode_is_not_a_reserved_account_name() {
  cli add vscode
  assert_code 0
  [ -d "$HOME/.local/share/claude-pm/accounts/vscode" ] || fail "account vscode was not created"
}

# --- doctor and uninstall (rules 26 to 34) ---

VSC_TILDE='~'
VSC_USER_REL=.config/Code/User/settings.json
VSC_MACHINE_REL=.vscode-server/data/Machine/settings.json

# vsc_settings <rel path under HOME> <content>: writes a settings file.
vsc_settings() {
  mkdir -p -- "${HOME}/${1%/*}"
  printf '%s\n' "$2" >"$HOME/$1"
}

# vsc_wrapper_json <value>: a settings.json body with the key set to <value> (already JSON-escaped).
vsc_wrapper_json() {
  printf '{\n  "editor.fontSize": 14,\n  "claudeCode.claudeProcessWrapper": "%s",\n  "x": 1\n}' "$1"
}

vsc_doctor_line() {
  case $OUT in
    *"$1"*) ;;
    *) fail "doctor line missing: [$1]
$(_show)" ;;
  esac
}

vsc_doctor_count() {
  local n
  n=$(printf '%s\n' "$OUT" | grep -c 'vscode: ' || true)
  [ "$n" = "$1" ] || fail "expected $1 vscode lines, got $n
$(_show)"
}

test_vscode_doctor_no_file_no_line() {
  cli doctor
  assert_code 0
  vsc_doctor_count 0
}

test_vscode_doctor_key_absent_empty_and_null_are_off() {
  local body
  for body in '{ "editor.fontSize": 14 }' "$(vsc_wrapper_json '')" '{ "claudeCode.claudeProcessWrapper": null }'; do
    vsc_settings "$VSC_USER_REL" "$body"
    cli doctor
    assert_code 0
    vsc_doctor_line "[ok]    vscode: wrapper off (~/$VSC_USER_REL); to turn it on: claude-pm init vscode"
  done
}

test_vscode_doctor_here_by_same_path() {
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json "$REPO/bin/claude-pm")"
  cli doctor
  assert_code 0
  vsc_doctor_line "[ok]    vscode: wrapper on (~/$VSC_USER_REL)"
}

test_vscode_doctor_here_by_symlink() {
  ln -s -- "$REPO/bin/claude-pm" "$HOME/cpm-link"
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json "$HOME/cpm-link")"
  cli doctor
  assert_code 0
  vsc_doctor_line "[ok]    vscode: wrapper on (~/$VSC_USER_REL)"
}

test_vscode_doctor_escaped_path_is_decoded() {
  local dir=$TEST_ROOT/es\ $TEST_N/a\"b\\c\ esc
  vsc_copy "$dir"
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json "$(json_escape_for_test "$dir/claude-pm")")"
  _run /dev/null "$dir/claude-pm" doctor
  assert_code 0
  vsc_doctor_line "[ok]    vscode: wrapper on (~/$VSC_USER_REL)"
}

json_escape_for_test() {
  local s=${1//\\/\\\\}
  printf '%s' "${s//\"/\\\"}"
}

test_vscode_doctor_other_existing_and_missing() {
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json /bin/sh)"
  cli doctor
  assert_code 0
  vsc_doctor_line "[warn]  vscode: wrapper in ~/$VSC_USER_REL points to /bin/sh, not to this claude-pm ($REPO/bin/claude-pm)"
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json /opt/old/claude-pm)"
  cli doctor
  assert_code 0
  vsc_doctor_line "[warn]  vscode: wrapper in ~/$VSC_USER_REL points to /opt/old/claude-pm (not found), not to this claude-pm ($REPO/bin/claude-pm)"
}

test_vscode_doctor_tilde_and_relative() {
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json "${VSC_TILDE}/.local/bin/claude-pm")"
  cli doctor
  assert_code 0
  vsc_doctor_line "[warn]  vscode: wrapper '~/.local/bin/claude-pm' in ~/$VSC_USER_REL starts with '~', which VS Code does not expand; use the absolute path from: claude-pm init vscode"
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json 'bin/claude-pm')"
  cli doctor
  assert_code 0
  vsc_doctor_line "[warn]  vscode: wrapper 'bin/claude-pm' in ~/$VSC_USER_REL is not an absolute path; use the absolute path from: claude-pm init vscode"
}

test_vscode_doctor_commented_line_is_ignored_and_last_key_wins() {
  vsc_settings "$VSC_USER_REL" '{
  // "claudeCode.claudeProcessWrapper": "/opt/old/claude-pm",
  "x": 1
}'
  cli doctor
  vsc_doctor_line "[ok]    vscode: wrapper off (~/$VSC_USER_REL)"
  vsc_settings "$VSC_USER_REL" "{
  \"claudeCode.claudeProcessWrapper\": \"/opt/old/claude-pm\",
  \"claudeCode.claudeProcessWrapper\": \"$REPO/bin/claude-pm\"
}"
  cli doctor
  vsc_doctor_line "[ok]    vscode: wrapper on (~/$VSC_USER_REL)"
  vsc_settings "$VSC_USER_REL" "{
  \"claudeCode.claudeProcessWrapper\": \"$REPO/bin/claude-pm\",
  \"claudeCode.claudeProcessWrapper\": \"/opt/old/claude-pm\"
}"
  cli doctor
  vsc_doctor_line "points to /opt/old/claude-pm (not found)"
}

test_vscode_doctor_unreadable_file() {
  need_non_root
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json "$REPO/bin/claude-pm")"
  chmod 000 "$HOME/$VSC_USER_REL"
  cli doctor
  chmod 644 "$HOME/$VSC_USER_REL"
  assert_code 0
  vsc_doctor_line "[warn]  vscode: cannot read ~/$VSC_USER_REL"
}

test_vscode_doctor_two_files_two_lines_after_account_line() {
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json "$REPO/bin/claude-pm")"
  vsc_settings "$VSC_MACHINE_REL" '{}'
  cli doctor
  assert_code 0
  vsc_doctor_count 2
  vsc_doctor_line "[ok]    vscode: wrapper on (~/$VSC_USER_REL)"
  vsc_doctor_line "[ok]    vscode: wrapper off (~/$VSC_MACHINE_REL)"
}

test_vscode_doctor_xdg_config_home_empty_or_relative_falls_back() {
  local x
  vsc_settings "$VSC_USER_REL" '{}'
  for x in '' rel/dir; do
    XDG_CONFIG_HOME=$x cli doctor
    vsc_doctor_line "vscode: wrapper off (~/$VSC_USER_REL)"
  done
  mkdir -p -- "$TEST_ROOT/xdg $TEST_N/Code/User"
  printf '{}\n' >"$TEST_ROOT/xdg $TEST_N/Code/User/settings.json"
  XDG_CONFIG_HOME="$TEST_ROOT/xdg $TEST_N" cli doctor
  vsc_doctor_line "vscode: wrapper off ($TEST_ROOT/xdg $TEST_N/Code/User/settings.json)"
  vsc_doctor_count 1
}

test_vscode_doctor_never_fails() {
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json "${VSC_TILDE}/x")"
  vsc_settings "$VSC_MACHINE_REL" "$(vsc_wrapper_json 'rel')"
  cli doctor
  assert_code 0
  case $OUT in
    *"[FAIL]"*) fail "a vscode line must never be FAIL
$(_show)" ;;
  esac
}

vsc_uninstall_warning() {
  printf '%s' "claude-pm: warning: the Claude Code panel in VS Code will not open until you remove \"claudeCode.claudeProcessWrapper\" from ~/$1"
}

test_vscode_uninstall_warns_per_file_after_removal() {
  copy_cli
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json "$COPY_BIN")"
  vsc_settings "$VSC_MACHINE_REL" "$(vsc_wrapper_json "$COPY_BIN")"
  cli_copy uninstall
  assert_code 0
  [ ! -e "$COPY_BIN" ] || fail "the copy was not removed"
  assert_err_has "$(vsc_uninstall_warning "$VSC_USER_REL")"
  assert_err_has "$(vsc_uninstall_warning "$VSC_MACHINE_REL")"
}

test_vscode_uninstall_ignores_inherited_vsc_here() {
  copy_cli
  VSC_HERE=/etc/passwd cli_copy uninstall
  assert_code 0
  case $ERR in *"VS Code"* | *passwd*) fail "inherited VSC_HERE leaked
$(_show)" ;; esac
}

test_vscode_uninstall_symlink_warns_only_for_the_link_path() {
  local link=$HOME/linkbin/claude-pm
  copy_cli
  mkdir -p -- "${link%/*}"
  ln -s -- "$COPY_BIN" "$link"
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json "$COPY_BIN")"
  _run /dev/null "$link" uninstall
  assert_code 0
  [ -e "$COPY_BIN" ] || fail "the target was removed"
  case $ERR in *"VS Code"*) fail "warned for the target of a symlink
$(_show)" ;; esac
  ln -s -- "$COPY_BIN" "$link"
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json "$link")"
  _run /dev/null "$link" uninstall
  assert_code 0
  assert_err_has "$(vsc_uninstall_warning "$VSC_USER_REL")"
}

test_vscode_uninstall_no_warning_for_other_states() {
  local body
  for body in '{}' "$(vsc_wrapper_json '')" "$(vsc_wrapper_json /opt/old/claude-pm)" "$(vsc_wrapper_json "${VSC_TILDE}/.local/bin/claude-pm")" \
    "$(vsc_wrapper_json 'bin/claude-pm')" '{
  // "claudeCode.claudeProcessWrapper": "'"$COPY_BIN"'",
}'; do
    vsc_settings "$VSC_USER_REL" "$body"
    rm -f -- "$COPY_BIN"
    cli_copy uninstall
    assert_code 0
    case $ERR in
      *"VS Code"*) fail "unexpected warning for: $body
$(_show)" ;;
    esac
  done
}

test_vscode_uninstall_unreadable_and_no_file_no_warning() {
  need_non_root
  copy_cli
  cli_copy uninstall
  assert_code 0
  case $ERR in *"VS Code"*) fail "warned without a file
$(_show)" ;; esac
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json "$COPY_BIN")"
  chmod 000 "$HOME/$VSC_USER_REL"
  cli_copy uninstall
  chmod 644 "$HOME/$VSC_USER_REL"
  assert_code 0
  case $ERR in *"VS Code"*) fail "warned for an unreadable file
$(_show)" ;; esac
}

test_vscode_uninstall_purge_yes_warns() {
  copy_cli
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json "$COPY_BIN")"
  cli_copy uninstall --purge -y
  assert_code 0
  assert_err_has "$(vsc_uninstall_warning "$VSC_USER_REL")"
}

test_vscode_uninstall_purge_cancelled_does_not_warn() {
  copy_cli
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json "$COPY_BIN")"
  _run /dev/null "$COPY_BIN" uninstall --purge
  assert_code 0
  assert_out_has "Cancelled"
  [ -x "$COPY_BIN" ] || fail "the copy must stay"
  case $ERR in
    *"will not open"*) fail "warned on a cancelled purge
$(_show)" ;;
  esac
}

test_vscode_settings_files_are_never_touched() {
  copy_cli
  vsc_settings "$VSC_USER_REL" "$(vsc_wrapper_json "$COPY_BIN")"
  mkdir -p -- "$HOME/real"
  vsc_settings "real/m.json" "$(vsc_wrapper_json "$COPY_BIN")"
  mkdir -p -- "$HOME/.vscode-server/data/Machine"
  ln -s -- "$HOME/real/m.json" "$HOME/$VSC_MACHINE_REL"
  snapshot_tree "$HOME/.config/Code"
  snapshot_tree "$HOME/.vscode-server"
  cli_copy init vscode
  cli_copy doctor
  cli_copy uninstall
  copy_cli
  cli_copy uninstall --purge -y
  assert_tree_unchanged "$HOME/.config/Code"
  assert_tree_unchanged "$HOME/.vscode-server"
  [ -L "$HOME/$VSC_MACHINE_REL" ] || fail "symlink replaced"
}

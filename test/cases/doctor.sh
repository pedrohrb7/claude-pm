# shellcheck shell=bash
# Area: doctor (rules 50 to 52).

DATA_REL=.local/share/claude-pm

test_doctor_all_ok_is_0() {
  cli add work
  cli doctor
  assert_code 0
  assert_no_err
  case $OUT in
    *"[warn]"* | *"[FAIL]"*) fail "unexpected warn or FAIL
$(_show)" ;;
  esac
  assert_out_has "[ok]"
  assert_out_has "account main: ~/.claude"
  assert_out_has "account work: ~/$DATA_REL/accounts/work"
  assert_out_has "account used here: main (source: fallback)"
}

test_doctor_shows_version_and_path() {
  cli doctor
  assert_code 0
  assert_out_has "claude-pm $(repo_version) ($REPO/bin/claude-pm)"
  assert_out_has "claude: $MOCK_BIN/claude (9.9.9 (Claude Code))"
}

test_doctor_line_order() {
  cli add work
  mkdir -p -- "$HOME/.config/Code/User"
  printf '{}\n' >"$HOME/.config/Code/User/settings.json"
  cli doctor
  local want pos last=-1 rest
  for want in "claude-pm $(repo_version)" "claude: " "config: " "default account: " "data: " \
    "environment: " "account main" "account work" "account used here" "vscode: "; do
    rest=${OUT%%"$want"*}
    [ "$rest" != "$OUT" ] || fail "missing [$want]
$(_show)"
    pos=${#rest}
    [ "$pos" -gt "$last" ] || fail "[$want] out of order
$(_show)"
    last=$pos
  done
}

test_doctor_first_line_uses_the_clean_path() {
  local dir=$TEST_ROOT/dr\ $TEST_N phys
  mkdir -p -- "$dir/sub" "$dir/other"
  cat <"$REPO/bin/claude-pm" >"$dir/sub/claude-pm"
  chmod 755 "$dir/sub/claude-pm"
  phys=$(cd -P -- "$dir" && pwd -P)
  _run /dev/null "$dir/other/../sub/claude-pm" doctor
  assert_out_has "claude-pm $(repo_version) ($phys/sub/claude-pm)"
}

test_doctor_claude_missing_is_fail_and_1() {
  PATH=$SANDBOX_BIN
  cli doctor
  assert_code 1
  assert_out_has "[FAIL]"
  assert_out_has "claude: not found in PATH"
  assert_claude_not_called
}

test_doctor_broken_adopted_is_fail_and_1() {
  mkdir -p -- "$HOME/d"
  cli add work
  cli adopt ext "$HOME/d"
  rm -rf -- "$HOME/d"
  cli doctor
  assert_code 1
  assert_out_has "[FAIL]"
  assert_out_has "account ext: adopted directory is missing: $HOME/d"
  assert_out_has "account work: "
}

test_doctor_adopted_ok() {
  mkdir -p -- "$HOME/d"
  cli adopt ext "$HOME/d"
  cli doctor
  assert_code 0
  assert_out_has "[ok]    account ext: adopted, $HOME/d"
}

test_doctor_unreadable_data_is_fail() {
  need_non_root
  cli add work
  chmod 000 "$HOME/$DATA_REL"
  cli doctor
  chmod 755 "$HOME/$DATA_REL"
  assert_code 1
  assert_out_has "[FAIL]"
  assert_out_has "data: ~/$DATA_REL is not readable"
}

test_doctor_unwritable_data_is_fail() {
  need_non_root
  cli add work
  chmod 555 "$HOME/$DATA_REL"
  cli doctor
  chmod 755 "$HOME/$DATA_REL"
  assert_code 1
  assert_out_has "data: ~/$DATA_REL is not writable"
}

test_doctor_data_not_created_yet() {
  cli doctor
  assert_code 0
  assert_out_has "data: ~/$DATA_REL (not created yet)"
}

test_doctor_creates_nothing() {
  mkdir -p -- "$HOME/.claude-pm/accounts/old"
  snapshot_tree "$HOME"
  cli doctor
  assert_tree_unchanged "$HOME"
}

test_doctor_credential_variables_warn_without_value() {
  ANTHROPIC_API_KEY=sk-secret-value CLAUDE_CODE_USE_BEDROCK=1 cli doctor
  assert_code 0
  assert_out_has "[warn]"
  assert_out_has "ANTHROPIC_API_KEY is set and takes precedence over the login of account 'main'"
  assert_out_has "CLAUDE_CODE_USE_BEDROCK is set"
  case $OUT$ERR in
    *sk-secret-value*) fail "the value of the variable was shown" ;;
  esac
  assert_no_err
}

test_doctor_warning_names_the_resolved_account() {
  cli add work
  CLAUDE_PM_ACCOUNT=work ANTHROPIC_PROFILE=p cli doctor
  assert_out_has "ANTHROPIC_PROFILE is set and takes precedence over the login of account 'work'"
  assert_out_has "account used here: work (source: CLAUDE_PM_ACCOUNT)"
}

test_doctor_config_dir_outside_claude_pm_warns() {
  CLAUDE_CONFIG_DIR=$HOME/other cli doctor
  assert_code 0
  assert_out_has "[warn]"
  assert_out_has "ignoring CLAUDE_CONFIG_DIR=$HOME/other set outside claude-pm; using account 'main'"
}

test_doctor_config_dir_with_account_variable_does_not_warn() {
  CLAUDE_CONFIG_DIR=$HOME/other CLAUDE_PM_ACCOUNT=main cli doctor
  assert_code 0
  case $OUT in *"[warn]"*) fail "unexpected warn
$(_show)" ;; esac
}

test_doctor_config_unknown_key_warns() {
  mkdir -p -- "$HOME/.config/claude-pm"
  printf '%s\n' 'colour=red' >"$HOME/.config/claude-pm/config"
  cli doctor
  assert_code 0
  assert_no_err
  assert_out_has "config: ~/.config/claude-pm/config"
  assert_out_has "[warn]"
  assert_out_has "unknown key 'colour'"
}

test_doctor_config_default_that_does_not_exist_warns() {
  mkdir -p -- "$HOME/.config/claude-pm"
  printf '%s\n' 'default=ghost' >"$HOME/.config/claude-pm/config"
  cli doctor
  assert_code 0
  assert_out_has "[warn]  default account 'ghost' does not exist"
  assert_out_has "[warn]  account 'ghost' from config"
  assert_out_has "does not exist"
}

test_doctor_config_default_invalid_warns() {
  mkdir -p -- "$HOME/.config/claude-pm"
  printf '%s\n' 'default=Bad Name' >"$HOME/.config/claude-pm/config"
  cli doctor
  assert_code 0
  assert_out_has "[warn]"
  assert_out_has "invalid account name 'Bad Name'"
}

test_doctor_config_default_ok() {
  cli add work
  cli use work
  cli doctor
  assert_code 0
  assert_out_has "default account: work"
  assert_out_has "account used here: work (source: config ~/.config/claude-pm/config line 1)"
}

test_doctor_invalid_entries_in_accounts_warn() {
  cli add work
  mkdir -p -- "$HOME/$DATA_REL/accounts/Bad Dir" "$HOME/$DATA_REL/accounts/list"
  : >"$HOME/$DATA_REL/accounts/afile"
  : >"$HOME/$DATA_REL/accounts/.hidden"
  cli doctor
  assert_code 0
  assert_out_has "[warn]  ignored entry in accounts/: Bad Dir"
  assert_out_has "ignored entry in accounts/: list"
  assert_out_has "ignored entry in accounts/: afile"
  assert_out_has "ignored entry in accounts/: .hidden"
  assert_out_has "account work: "
}

test_doctor_old_data_warns_with_adopt_lines() {
  mkdir -p -- "$HOME/.claude-pm/accounts/work" "$HOME/.claude-pm/accounts/list" \
    "$HOME/.claude-pm/accounts/Bad"
  : >"$HOME/.claude-pm/accounts/file"
  cli doctor
  assert_code 0
  assert_out_has "[warn]  found data of an older version in ~/.claude-pm/accounts"
  assert_out_has "claude-pm adopt work ~/.claude-pm/accounts/work"
  assert_out_has "claude-pm adopt <name> ~/.claude-pm/accounts/list"
  assert_out_has "claude-pm adopt <name> ~/.claude-pm/accounts/Bad"
  case $OUT in *"accounts/file"*) fail "a plain file is not an account
$(_show)" ;; esac
}

test_doctor_no_old_data_no_warning() {
  cli doctor
  case $OUT in *"older version"*) fail "unexpected old data warning" ;; esac
}

test_doctor_wsl_windows_claude_warns() {
  [ -d /mnt ] || skip "no /mnt directory"
  PATH=/mnt/..$MOCK_BIN:$SANDBOX_BIN
  WSL_DISTRO_NAME=Ubuntu
  export PATH WSL_DISTRO_NAME
  cli doctor
  assert_code 0
  assert_out_has "claude: /mnt/..$MOCK_BIN/claude"
  assert_out_has "[warn]  this is the Windows claude; install Claude Code inside WSL"
}

test_doctor_wsl_claude_in_linux_path_does_not_warn() {
  WSL_DISTRO_NAME=Ubuntu
  export WSL_DISTRO_NAME
  cli doctor
  assert_code 0
  case $OUT in *"Windows claude"*) fail "unexpected WSL warning" ;; esac
}

test_doctor_mnt_claude_outside_wsl_does_not_warn() {
  [ -d /mnt ] || skip "no /mnt directory"
  if grep -q icrosoft /proc/version 2>/dev/null; then
    skip "running inside WSL"
  fi
  PATH=/mnt/..$MOCK_BIN:$SANDBOX_BIN
  export PATH
  cli doctor
  assert_code 0
  case $OUT in *"Windows claude"*) fail "unexpected WSL warning" ;; esac
}

test_doctor_pin_source() {
  cli add work
  cli pin work
  cli doctor
  assert_code 0
  assert_out_has "account used here: work (source: pin ~/.claude-account)"
}

test_doctor_invalid_pin_warns_and_falls_back() {
  printf '%s\n' 'Bad Name' >"$HOME/.claude-account"
  cli doctor
  assert_code 0
  assert_no_err
  assert_out_has "[warn]  invalid account name in $HOME/.claude-account"
  case $OUT$ERR in *"Bad Name"*) fail "the pin content was printed
$(_show)" ;; esac
  assert_out_has "account used here: main (source: fallback)"
}

test_doctor_resolved_account_missing_is_warn_not_fail() {
  CLAUDE_PM_ACCOUNT=ghost cli doctor
  assert_code 0
  assert_out_has "[warn]  account 'ghost' from CLAUDE_PM_ACCOUNT does not exist"
}

test_doctor_warnings_go_to_stdout_only() {
  ANTHROPIC_API_KEY=x CLAUDE_CONFIG_DIR=$HOME/o cli doctor
  assert_no_err
}

test_doctor_extra_argument_is_usage_error() {
  cli doctor now
  assert_code 2
  assert_err_has "usage: claude-pm doctor"
}

test_doctor_does_not_use_claude_beyond_version() {
  cli doctor
  case $(<"$MOCK_LOG") in
    "CONFIG=<unset> ACCOUNT= ARGS=[--version]") ;;
    *) fail "claude called with something else than --version: $(<"$MOCK_LOG")" ;;
  esac
}

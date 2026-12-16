# shellcheck shell=bash
# Area: env - `env <name>` and `env --reset` (rules 43 and 44).

ENV_ACC=
env_setup() {
  ENV_ACC=$HOME/.local/share/claude-pm/accounts
}

# env_fake_ps <output> | --fail: a ps in front of the sandbox PATH.
env_fake_ps() {
  local dir
  SUB_N=$((${SUB_N:-0} + 1))
  dir=$TEST_ROOT/ps\ $TEST_N.$SUB_N
  mkdir -p -- "$dir"
  cat >"$dir/ps" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >>"$PS_LOG"
if [ "${FAKE_PS_FAIL:-}" = 1 ]; then
  exit 1
fi
printf '%s\n' "${FAKE_PS_OUT:-}"
EOF
  chmod 755 "$dir/ps"
  PS_LOG=$TEST_ROOT/ps\ $TEST_N.log
  : >"$PS_LOG"
  if [ "${1:-}" = "--fail" ]; then
    FAKE_PS_FAIL=1
    FAKE_PS_OUT=
  else
    FAKE_PS_FAIL=
    FAKE_PS_OUT=$1
  fi
  PATH="$dir:$PATH"
  export PS_LOG FAKE_PS_FAIL FAKE_PS_OUT PATH
}

# env_awkward_dir: adopts a directory whose path has every awkward character.
ENV_AWKWARD=
env_awkward_dir() {
  ENV_AWKWARD="$HOME/sp ace'q\\b\$(x);y"
  mkdir -p -- "$ENV_AWKWARD"
  cli adopt odd "$ENV_AWKWARD"
  assert_code 0
  ENV_AWKWARD=$(cd -P -- "$ENV_AWKWARD" && pwd -P)
}

# env_probe_sh <shell path> <name-or---reset>: evals the CLI output in that
# shell and prints "<CLAUDE_CONFIG_DIR>|<CLAUDE_PM_ACCOUNT>" (or <unset>).
env_probe_sh() {
  local sh=$1 flag=-c
  shift
  case ${sh##*/} in zsh) flag=-fc ;; esac
  PROBE_CLI=$REPO/bin/claude-pm PROBE_ARGS=$* "$sh" "$flag" '
    CLAUDE_CONFIG_DIR=/before CLAUDE_PM_ACCOUNT=before
    export CLAUDE_CONFIG_DIR CLAUDE_PM_ACCOUNT
    eval "$("$PROBE_CLI" env $PROBE_ARGS)"
    printf "%s|%s" "${CLAUDE_CONFIG_DIR-<unset>}" "${CLAUDE_PM_ACCOUNT-<unset>}"
  '
}

env_probe_fish() {
  local sh=$1 flag=-c
  shift
  case ${sh##*/} in zsh) flag=-fc ;; esac
  PROBE_CLI=$REPO/bin/claude-pm PROBE_ARGS=$* "$sh" "$flag" '
    set -gx CLAUDE_CONFIG_DIR /before
    set -gx CLAUDE_PM_ACCOUNT before
    eval $PROBE_CLI env $PROBE_ARGS | source
    if set -q CLAUDE_CONFIG_DIR
      printf "%s" "$CLAUDE_CONFIG_DIR"
    else
      printf "<unset>"
    end
    printf "|"
    if set -q CLAUDE_PM_ACCOUNT
      printf "%s" "$CLAUDE_PM_ACCOUNT"
    else
      printf "<unset>"
    end
  '
}

# --- exact output ---

test_env_sh_output() {
  env_setup
  cli add work
  cli env work --shell sh
  assert_code 0
  assert_no_err
  assert_out_eq "export CLAUDE_CONFIG_DIR='$ENV_ACC/work'
export CLAUDE_PM_ACCOUNT='work'
unset CLAUDE_PM_CHOSEN"
}

test_env_fish_output() {
  env_setup
  cli add work
  cli env work --shell fish
  assert_code 0
  assert_no_err
  assert_out_eq "set -gx CLAUDE_CONFIG_DIR '$ENV_ACC/work'
set -gx CLAUDE_PM_ACCOUNT 'work'
set -e CLAUDE_PM_CHOSEN 2>/dev/null; or true"
}

test_env_main_sh() {
  cli env main --shell sh
  assert_code 0
  assert_out_eq "unset CLAUDE_CONFIG_DIR
export CLAUDE_PM_ACCOUNT='main'
unset CLAUDE_PM_CHOSEN"
}

test_env_main_fish() {
  cli env --shell fish main
  assert_code 0
  assert_out_eq "set -e CLAUDE_CONFIG_DIR 2>/dev/null; or true
set -gx CLAUDE_PM_ACCOUNT 'main'
set -e CLAUDE_PM_CHOSEN 2>/dev/null; or true"
}

test_env_reset_sh() {
  cli env --reset --shell sh
  assert_code 0
  assert_no_err
  assert_out_eq "unset CLAUDE_CONFIG_DIR CLAUDE_PM_ACCOUNT CLAUDE_PM_CHOSEN"
}

test_env_reset_fish() {
  cli env --reset --shell fish
  assert_code 0
  assert_out_eq "set -e CLAUDE_CONFIG_DIR 2>/dev/null; or true
set -e CLAUDE_PM_ACCOUNT 2>/dev/null; or true
set -e CLAUDE_PM_CHOSEN 2>/dev/null; or true"
}

test_env_option_order() {
  cli add work
  cli env --shell sh work
  assert_code 0
  assert_out_has "export CLAUDE_PM_ACCOUNT='work'"
  cli env --shell fish --reset
  assert_code 0
  assert_out_has "set -e CLAUDE_PM_ACCOUNT"
}

test_env_adopted_uses_canonical_dir() {
  mkdir -p -- "$HOME/real dir"
  ln -s -- "$HOME/real dir" "$HOME/link dir"
  cli adopt ext "$HOME/link dir"
  assert_code 0
  cli env ext --shell sh
  assert_code 0
  assert_out_has "export CLAUDE_CONFIG_DIR='$HOME/real dir'"
}

test_env_does_not_touch_disk_or_claude() {
  env_setup
  cli add work
  snapshot_tree "$HOME"
  cli env work --shell sh
  cli env --reset
  assert_tree_unchanged "$HOME"
  assert_claude_not_called
}

# --- usage and errors ---

test_env_no_args_is_usage() {
  cli env
  assert_code 2
  assert_err_has "usage: claude-pm env"
  assert_out_empty
}

test_env_bad_shell_is_usage() {
  cli add work
  cli env work --shell zsh
  assert_code 2
  assert_err_has "usage: claude-pm env"
  assert_out_empty
}

test_env_shell_without_value_is_usage() {
  cli env work --shell
  assert_code 2
  assert_out_empty
}

test_env_name_and_reset_is_usage() {
  cli add work
  cli env work --reset
  assert_code 2
  assert_out_empty
  cli env --reset work
  assert_code 2
}

test_env_unknown_option_is_usage() {
  cli env --bogus
  assert_code 2
  assert_out_empty
}

test_env_two_names_is_usage() {
  cli add work
  cli add other
  cli env work other
  assert_code 2
}

test_env_invalid_name_is_2() {
  cli env 'bad name!' --shell sh
  assert_code 2
  assert_out_empty
}

test_env_missing_account_is_1() {
  cli env ghost --shell sh
  assert_code 1
  assert_err_has "account 'ghost' does not exist"
  assert_out_empty
}

test_env_broken_adopted_is_1() {
  mkdir -p -- "$HOME/gone"
  cli adopt ext "$HOME/gone"
  rm -rf -- "$HOME/gone"
  cli env ext --shell sh
  assert_code 1
  assert_err_has "adopted directory for 'ext' is missing"
  assert_out_empty
}

# --- detection through ps ---

test_env_detects_fish_by_name() {
  cli add work
  env_fake_ps fish
  cli env work
  assert_code 0
  assert_out_has "set -gx CLAUDE_PM_ACCOUNT 'work'"
  case $(<"$PS_LOG") in "-o comm= -p "*) ;; *) fail "ps was not called as expected: $(<"$PS_LOG")" ;; esac
}

test_env_detects_fish_login_dash_and_path() {
  cli add work
  env_fake_ps -fish
  cli env work
  assert_out_has "set -gx CLAUDE_PM_ACCOUNT 'work'"
  env_fake_ps /usr/local/bin/fish
  cli env work
  assert_out_has "set -gx CLAUDE_PM_ACCOUNT 'work'"
}

test_env_other_shell_is_sh() {
  cli add work
  env_fake_ps zsh
  cli env work
  assert_out_has "export CLAUDE_PM_ACCOUNT='work'"
  env_fake_ps -bash
  cli env --reset
  assert_out_eq "unset CLAUDE_CONFIG_DIR CLAUDE_PM_ACCOUNT CLAUDE_PM_CHOSEN"
}

test_env_ps_failure_falls_back_to_sh() {
  cli add work
  env_fake_ps --fail
  cli env work
  assert_code 0
  assert_out_has "export CLAUDE_PM_ACCOUNT='work'"
}

test_env_without_ps_falls_back_to_sh() {
  cli add work
  sandbox_without ps
  cli env work
  assert_code 0
  assert_out_has "export CLAUDE_PM_ACCOUNT='work'"
  assert_no_err
}

test_env_shell_option_skips_ps() {
  cli add work
  env_fake_ps fish
  cli env work --shell sh
  assert_out_has "export CLAUDE_PM_ACCOUNT='work'"
  [ ! -s "$PS_LOG" ] || fail "ps should not run with --shell"
}

test_env_real_parent_detection_bash() {
  cli add work
  local got
  got=$(PROBE_CLI=$REPO/bin/claude-pm "$BASH_UNDER_TEST" -c 'eval "$("$PROBE_CLI" env work)"; printf "%s" "$CLAUDE_PM_ACCOUNT"')
  [ "$got" = work ] || fail "bash eval gave [$got]"
}

test_env_real_parent_detection_zsh() {
  need_shell zsh
  cli add work
  local got
  got=$(env_probe_sh "$NEED_SHELL_PATH" work)
  [ "$got" = "$HOME/.local/share/claude-pm/accounts/work|work" ] || fail "zsh eval gave [$got]"
}

test_env_real_parent_detection_fish() {
  need_shell fish
  cli add work
  local got
  got=$(env_probe_fish "$NEED_SHELL_PATH" work)
  [ "$got" = "$HOME/.local/share/claude-pm/accounts/work|work" ] || fail "fish source gave [$got]"
}

# --- eval in real shells, awkward data ---

test_env_eval_awkward_sh() {
  cli add work
  env_awkward_dir
  local got
  got=$(env_probe_sh "$SANDBOX_BIN/sh" odd)
  [ "$got" = "$ENV_AWKWARD|odd" ] || fail "sh gave [$got], expected [$ENV_AWKWARD|odd]"
}

test_env_eval_awkward_bash() {
  env_awkward_dir
  local got
  got=$(env_probe_sh "$BASH_UNDER_TEST" odd)
  [ "$got" = "$ENV_AWKWARD|odd" ] || fail "bash gave [$got], expected [$ENV_AWKWARD|odd]"
}

test_env_eval_awkward_zsh() {
  need_shell zsh
  env_awkward_dir
  local got
  got=$(env_probe_sh "$NEED_SHELL_PATH" odd)
  [ "$got" = "$ENV_AWKWARD|odd" ] || fail "zsh gave [$got], expected [$ENV_AWKWARD|odd]"
}

test_env_eval_awkward_fish() {
  need_shell fish
  env_awkward_dir
  local got
  got=$(env_probe_fish "$NEED_SHELL_PATH" odd)
  [ "$got" = "$ENV_AWKWARD|odd" ] || fail "fish gave [$got], expected [$ENV_AWKWARD|odd]"
}

test_env_eval_main_and_reset_sh() {
  local got
  got=$(env_probe_sh "$SANDBOX_BIN/sh" main)
  [ "$got" = "<unset>|main" ] || fail "main gave [$got]"
  got=$(env_probe_sh "$SANDBOX_BIN/sh" --reset)
  [ "$got" = "<unset>|<unset>" ] || fail "reset gave [$got]"
}

test_env_eval_main_and_reset_zsh() {
  need_shell zsh
  local got
  got=$(env_probe_sh "$NEED_SHELL_PATH" main)
  [ "$got" = "<unset>|main" ] || fail "zsh main gave [$got]"
  got=$(env_probe_sh "$NEED_SHELL_PATH" --reset)
  [ "$got" = "<unset>|<unset>" ] || fail "zsh reset gave [$got]"
}

test_env_eval_main_and_reset_fish() {
  need_shell fish
  local got
  got=$(env_probe_fish "$NEED_SHELL_PATH" main)
  [ "$got" = "<unset>|main" ] || fail "fish main gave [$got]"
  got=$(env_probe_fish "$NEED_SHELL_PATH" --reset)
  [ "$got" = "<unset>|<unset>" ] || fail "fish reset gave [$got]"
}

# --- hint on a TTY ---

test_env_hint_only_on_tty() {
  cli add work
  cli env work --shell sh
  assert_no_err
  run_tty "$REPO/bin/claude-pm" env work --shell sh
  assert_code 0
  assert_out_has 'Use: eval "$(claude-pm env work)"'
}

test_env_hint_fish_on_tty() {
  cli add work
  run_tty "$REPO/bin/claude-pm" env work --shell fish
  assert_code 0
  assert_out_has "Use: claude-pm env work | source"
}

# --- the inherited-choice marker (rule 44) ---

# env_chosen_sh <shell path> <name-or---reset>: CLAUDE_PM_CHOSEN after the eval.
env_chosen_sh() {
  local sh=$1 flag=-c
  shift
  case ${sh##*/} in zsh) flag=-fc ;; esac
  PROBE_CLI=$REPO/bin/claude-pm PROBE_ARGS=$* "$sh" "$flag" '
    CLAUDE_PM_CHOSEN=before CLAUDE_PM_ACCOUNT=before
    export CLAUDE_PM_CHOSEN CLAUDE_PM_ACCOUNT
    eval "$("$PROBE_CLI" env $PROBE_ARGS)"
    printf "%s" "${CLAUDE_PM_CHOSEN-<unset>}"
  '
}

# env_chosen_fish <fish path> <name-or---reset>: CLAUDE_PM_CHOSEN after the eval; fails the test on any stderr.
env_chosen_fish() {
  local sh=$1 errf
  shift
  errf=$TEST_ROOT/fisherr\ $TEST_N
  PROBE_CLI=$REPO/bin/claude-pm PROBE_ARGS=$* "$sh" -c '
    set -gx CLAUDE_PM_CHOSEN before
    set -gx CLAUDE_PM_ACCOUNT before
    eval $PROBE_CLI env $PROBE_ARGS | source
    if set -q CLAUDE_PM_CHOSEN
      printf "%s" "$CLAUDE_PM_CHOSEN"
    else
      printf "<unset>"
    end
  ' 2>"$errf"
  [ ! -s "$errf" ] || fail "fish printed to stderr: $(<"$errf")"
}

test_env_clears_chosen_in_sh_and_bash() {
  local sh a got
  cli add work
  for sh in "$SANDBOX_BIN/sh" "$BASH_UNDER_TEST"; do
    for a in work main --reset; do
      got=$(env_chosen_sh "$sh" "$a")
      [ "$got" = "<unset>" ] || fail "${sh##*/} env $a left CLAUDE_PM_CHOSEN=[$got]"
    done
  done
}

test_env_clears_chosen_in_zsh() {
  need_shell zsh
  local a got
  cli add work
  for a in work main --reset; do
    got=$(env_chosen_sh "$NEED_SHELL_PATH" "$a")
    [ "$got" = "<unset>" ] || fail "zsh env $a left CLAUDE_PM_CHOSEN=[$got]"
  done
}

test_env_clears_chosen_in_fish_without_noise() {
  need_shell fish
  local a got
  cli add work
  for a in work main --reset; do
    got=$(env_chosen_fish "$NEED_SHELL_PATH" "$a")
    [ "$got" = "<unset>" ] || fail "fish env $a left CLAUDE_PM_CHOSEN=[$got]"
  done
  # the variable absent: set -e must stay silent
  PROBE_CLI=$REPO/bin/claude-pm "$NEED_SHELL_PATH" -c 'eval $PROBE_CLI env work | source' 2>"$TEST_ROOT/fisherr2" || true
  [ ! -s "$TEST_ROOT/fisherr2" ] || fail "fish printed to stderr: $(<"$TEST_ROOT/fisherr2")"
}

# shellcheck shell=bash
# Area: init - completion and the claude function (rules 45 to 47).

# init_pmbin: puts claude-pm on PATH (for the code under test: `command claude-pm`).
init_pmbin() {
  local dir=$TEST_ROOT/pmbin\ $TEST_N
  mkdir -p -- "$dir"
  ln -s -- "$REPO/bin/claude-pm" "$dir/claude-pm"
  PATH="$dir:$PATH"
  export PATH
}

# init_complete_bash <word...>: runs _claude_pm with those words (last one is the
# word being completed) and prints the candidates, one per line.
init_complete_bash() {
  local out
  out=$(
    "$BASH_UNDER_TEST" -c '
      eval "$(claude-pm init bash)" || exit 9
      COMP_WORDS=("$@")
      COMP_CWORD=$(($# - 1))
      _claude_pm
      printf "%s\n" ${COMPREPLY[@]+"${COMPREPLY[@]}"}
    ' bash "$@"
  ) || fail "completion script failed"
  printf '%s' "$out"
}

assert_has_line() {
  local text=$1 want=$2 l
  while IFS= read -r l; do
    [ "$l" = "$want" ] && return 0
  done <<<"$text"
  fail "expected candidate [$want] in: $text"
}

assert_lacks_line() {
  local text=$1 bad=$2 l
  while IFS= read -r l; do
    [ "$l" = "$bad" ] && fail "unexpected candidate [$bad] in: $text"
  done <<<"$text"
  return 0
}

# --- usage and syntax ---

test_init_invalid_shell_is_2() {
  local a
  for a in "" "tcsh" "bash zsh" "--wrapper" "bash --nope" "completion"; do
    # shellcheck disable=SC2086
    cli init $a
    assert_code 2
    assert_out_empty
    assert_err_has "usage: claude-pm init"
  done
  assert_claude_not_called
}

test_init_syntax_bash() {
  local f=$TEST_ROOT/init\ $TEST_N.bash w
  for w in "" "--wrapper"; do
    # shellcheck disable=SC2086
    cli init bash $w
    assert_code 0
    assert_no_err
    printf '%s\n' "$OUT" >"$f"
    "$BASH_UNDER_TEST" -n "$f" || fail "bash -n failed ($w)"
  done
}

test_init_syntax_zsh() {
  need_shell zsh
  local f=$TEST_ROOT/init\ $TEST_N.zsh w
  for w in "" "--wrapper"; do
    # shellcheck disable=SC2086
    cli init zsh $w
    assert_code 0
    assert_no_err
    printf '%s\n' "$OUT" >"$f"
    "$NEED_SHELL_PATH" -n "$f" || fail "zsh -n failed ($w)"
  done
}

test_init_syntax_fish() {
  need_shell fish
  local f=$TEST_ROOT/init\ $TEST_N.fish w
  for w in "" "--wrapper"; do
    # shellcheck disable=SC2086
    cli init fish $w
    assert_code 0
    assert_no_err
    printf '%s\n' "$OUT" >"$f"
    "$NEED_SHELL_PATH" --no-execute "$f" || fail "fish --no-execute failed ($w)"
  done
}

test_init_works_without_claude_and_does_not_call_it() {
  PATH=$SANDBOX_BIN
  export PATH
  local s
  for s in bash zsh fish; do
    cli init "$s" --wrapper
    assert_code 0
  done
  assert_claude_not_called
  assert_no_net
}

test_init_option_order_is_free() {
  cli init --wrapper bash
  assert_code 0
  assert_out_has "function claude"
}

# --- the claude function ---

test_init_without_wrapper_defines_no_function() {
  local s
  for s in bash zsh fish; do
    cli init "$s"
    assert_code 0
    case $OUT in
      *"function claude"*) fail "$s defines claude without --wrapper" ;;
    esac
  done
  init_pmbin
  local got
  got=$("$BASH_UNDER_TEST" -c 'eval "$(claude-pm init bash)"; declare -F claude || printf none')
  [ "$got" = none ] || fail "bash defined claude: $got"
}

test_init_wrapper_text() {
  cli init bash --wrapper
  assert_out_has 'function claude { command claude-pm run -- "$@"; }'
  cli init zsh --wrapper
  assert_out_has 'function claude { command claude-pm run -- "$@"; }'
  cli init fish --wrapper
  assert_out_has 'function claude; command claude-pm run -- $argv; end'
}

# init_wrapper_checks: the log of a shell that ran
#   claude --version / claude auth status / command claude direct
init_wrapper_checks() {
  local l n=0 lines=()
  while IFS= read -r l; do
    lines+=("$l")
    n=$((n + 1))
  done <"$MOCK_LOG"
  [ "$n" = 3 ] || fail "expected 3 claude calls, got $n: ${lines[*]}"
  case ${lines[0]} in
    *"ACCOUNT=main ARGS=[--version]") ;;
    *) fail "claude --version did not go through run: ${lines[0]}" ;;
  esac
  case ${lines[1]} in
    *"ACCOUNT=main ARGS=[auth][status]") ;;
    *) fail "claude auth status did not go through run: ${lines[1]}" ;;
  esac
  case ${lines[2]} in
    *"ACCOUNT= ARGS=[direct]") ;;
    *) fail "command claude did not go straight to the binary: ${lines[2]}" ;;
  esac
}

test_init_wrapper_bash() {
  init_pmbin
  _run /dev/null "$BASH_UNDER_TEST" -c 'eval "$(claude-pm init bash --wrapper)"
claude --version
claude auth status
command claude direct'
  assert_code 0
  init_wrapper_checks
}

test_init_wrapper_zsh() {
  need_shell zsh
  init_pmbin
  _run /dev/null "$NEED_SHELL_PATH" -f -c 'eval "$(claude-pm init zsh --wrapper)"
claude --version
claude auth status
command claude direct'
  assert_code 0
  init_wrapper_checks
}

test_init_wrapper_fish() {
  need_shell fish
  init_pmbin
  _run /dev/null "$NEED_SHELL_PATH" --no-config -c 'claude-pm init fish --wrapper | source
claude --version
claude auth status
command claude direct'
  assert_code 0
  init_wrapper_checks
}

test_init_wrapper_passes_args_with_spaces() {
  init_pmbin
  _run /dev/null "$BASH_UNDER_TEST" -c 'eval "$(claude-pm init bash --wrapper)"
claude -p "a b" "c  d"'
  assert_code 0
  assert_claude_args "-p" "a b" "c  d"
}

test_init_wrapper_follows_pin() {
  init_pmbin
  cli add work
  printf 'work\n' >"$HOME/.claude-account"
  _run /dev/null "$BASH_UNDER_TEST" -c 'eval "$(claude-pm init bash --wrapper)"
claude hi'
  assert_code 0
  assert_out_has "ACCOUNT=work ARGS=[hi]"
}

test_init_alias_defined_before_does_not_break_bash() {
  init_pmbin
  _run /dev/null "$BASH_UNDER_TEST" -c 'shopt -s expand_aliases
alias claude="printf aliased"
eval "$(claude-pm init bash --wrapper)"
declare -F claude'
  assert_code 0
  assert_no_err
  assert_out_eq "claude"
}

test_init_alias_defined_before_does_not_break_zsh() {
  need_shell zsh
  init_pmbin
  _run /dev/null "$NEED_SHELL_PATH" -f -c 'alias claude="printf aliased"
eval "$(claude-pm init zsh --wrapper)"
(( $+functions[claude] )) && print defined'
  assert_code 0
  assert_no_err
  assert_out_eq "defined"
}

# --- completion: bash ---

test_init_bash_first_position() {
  init_pmbin
  cli add work
  local got
  got=$(init_complete_bash claude-pm "")
  local w
  for w in run add adopt login logout status list ls use pin unpin which current env exec share remove rm doctor init update uninstall help main work; do
    assert_has_line "$got" "$w"
  done
  assert_lacks_line "$got" "__accounts"
  got=$(init_complete_bash claude-pm "u")
  assert_has_line "$got" use
  assert_has_line "$got" unpin
  assert_lacks_line "$got" run
  got=$(init_complete_bash claude-pm "wo")
  assert_has_line "$got" work
  assert_lacks_line "$got" main
}

test_init_bash_accounts_after_subcommands() {
  init_pmbin
  cli add work
  local got c
  for c in run login logout status use pin which current env exec share remove rm; do
    got=$(init_complete_bash claude-pm "$c" "")
    assert_has_line "$got" main
    assert_has_line "$got" work
    assert_lacks_line "$got" run
  done
  got=$(init_complete_bash claude-pm use "w")
  assert_has_line "$got" work
  assert_lacks_line "$got" main
  got=$(init_complete_bash claude-pm list "")
  [ -z "$got" ] || fail "list should complete nothing: $got"
}

test_init_bash_adopt_directories() {
  init_pmbin
  mkdir -p -- "$HOME/dd one" "$HOME/dd-two"
  : >"$HOME/dfile"
  local got
  got=$(init_complete_bash claude-pm adopt x "d")
  assert_has_line "$got" "dd one"
  assert_has_line "$got" "dd-two"
  assert_lacks_line "$got" dfile
  got=$(init_complete_bash claude-pm adopt "")
  [ -z "$got" ] || fail "adopt name should complete nothing: $got"
}

test_init_bash_init_and_env_shell() {
  init_pmbin
  cli add work
  local got
  got=$(init_complete_bash claude-pm init "")
  assert_has_line "$got" bash
  assert_has_line "$got" zsh
  assert_has_line "$got" fish
  got=$(init_complete_bash claude-pm env work --shell "")
  assert_has_line "$got" sh
  assert_has_line "$got" fish
  assert_lacks_line "$got" work
  got=$(init_complete_bash claude-pm env --shell "f")
  assert_has_line "$got" fish
  assert_lacks_line "$got" sh
}

test_init_bash_registers_with_filenames_option() {
  init_pmbin
  local got
  got=$("$BASH_UNDER_TEST" -c 'eval "$(claude-pm init bash)"; complete -p claude-pm')
  [ "$got" = "complete -o filenames -F _claude_pm claude-pm" ] || fail "got [$got]"
}

test_init_bash_runs_under_set_u() {
  init_pmbin
  _run /dev/null "$BASH_UNDER_TEST" -uc 'eval "$(claude-pm init bash --wrapper)"
COMP_WORDS=(claude-pm ""); COMP_CWORD=1; _claude_pm; echo ${#COMPREPLY[@]}'
  assert_code 0
  assert_no_err
}

# --- completion: zsh ---

test_init_zsh_without_compinit_registers_nothing() {
  need_shell zsh
  init_pmbin
  _run /dev/null "$NEED_SHELL_PATH" -f -c 'eval "$(claude-pm init zsh --wrapper)"
print -r -- "comps=${+_comps[claude-pm]}"'
  assert_code 0
  assert_no_err
  assert_out_eq "comps=0"
}

test_init_zsh_with_compinit_registers() {
  need_shell zsh
  init_pmbin
  _run /dev/null "$NEED_SHELL_PATH" -f -c 'autoload -Uz compinit
compinit -u -d "$HOME/zcompdump"
eval "$(claude-pm init zsh)"
print -r -- "comp=$_comps[claude-pm]"'
  assert_code 0
  assert_out_eq "comp=_claude-pm"
}

test_init_zsh_function_completes_subcommands_and_accounts() {
  need_shell zsh
  init_pmbin
  cli add work
  # Stub _describe to print what it receives; no real completion widget needed.
  _run /dev/null "$NEED_SHELL_PATH" -f -c '
_describe() { shift 3; print -r -- "${(P)1}"; }
_files() { print -r -- "files $*"; }
eval "$(claude-pm init zsh)"
words=(claude-pm ""); CURRENT=2; _claude-pm
print -- ---
words=(claude-pm use ""); CURRENT=3; _claude-pm
print -- ---
words=(claude-pm adopt x ""); CURRENT=4; _claude-pm
print -- ---
words=(claude-pm init ""); CURRENT=3; _claude-pm
print -- ---
words=(claude-pm env work --shell ""); CURRENT=5; _claude-pm
'
  assert_code 0
  assert_out_has "run:run claude as an account"
  assert_out_has "main work"
  assert_out_has "files -/"
  assert_out_has "bash zsh fish vscode"
  assert_out_has "sh fish"
}

test_init_bash_and_fish_complete_vscode() {
  cli init bash
  assert_out_has 'compgen -W "bash zsh fish vscode"'
  cli init fish
  assert_out_has "-a 'bash zsh fish vscode'"
}

# --- completion: fish ---

test_init_fish_completes() {
  need_shell fish
  init_pmbin
  cli add work
  _run /dev/null "$NEED_SHELL_PATH" --no-config -c 'claude-pm init fish | source
printf "[first]\n"; complete -C "claude-pm "
printf "[use]\n"; complete -C "claude-pm use "
printf "[init]\n"; complete -C "claude-pm init "
printf "[shell]\n"; complete -C "claude-pm env work --shell "'
  assert_code 0
  assert_out_has "run"
  assert_out_has "work"
  assert_out_has "[use]"
  assert_out_has "main"
  assert_out_has "bash"
}

# --- hint ---

test_init_hint_only_on_tty() {
  cli init bash
  assert_no_err
  run_tty "$REPO/bin/claude-pm" init bash
  assert_code 0
  assert_out_has 'eval "$(claude-pm init bash)"'
  assert_out_has '/.bashrc'
}

test_init_hint_per_shell_and_wrapper() {
  run_tty "$REPO/bin/claude-pm" init zsh --wrapper
  assert_out_has 'eval "$(claude-pm init zsh --wrapper)"'
  assert_out_has '/.zshrc'
  run_tty "$REPO/bin/claude-pm" init fish
  assert_out_has "claude-pm init fish | source"
  assert_out_has "config.fish"
}

test_init_vscode_usage_line_lists_both_forms() {
  cli init
  assert_code 2
  assert_err_eq "claude-pm: error: usage: claude-pm init <bash|zsh|fish> [--wrapper] | init vscode"
  cli init bash vscode
  assert_code 2
  cli init vscode --wrapper
  assert_code 2
  assert_out_empty
}

# shellcheck shell=bash
# Area: portability - static rules of the spec (section 2), rule 64 and rule 68.

# scripts_present: the shipped scripts (both must exist).
scripts_present() {
  local f
  for f in bin/claude-pm install.sh; do
    printf '%s\n' "$f"
  done
}

# strip_heredocs <file>: the file with here-document bodies (and their
# terminator line) blanked. The line holding the operator is kept, and line
# numbers are preserved. Handles <<WORD, <<'WORD', <<"WORD" and <<-WORD (tabs
# before the terminator); here-strings (<<<) are not here-documents.
strip_heredocs() {
  # Pure bash: the test sandbox has a closed tool list (no awk).
  local line term='' dash=0 rest m re pre
  re="<<(-?)[[:space:]]*[\"']?([A-Za-z_][A-Za-z_0-9]*)[\"']?"
  while IFS= read -r line || [ -n "$line" ]; do
    if [ -n "$term" ]; then
      rest=$line
      [ "$dash" = 1 ] && while [ "${rest#	}" != "$rest" ]; do rest=${rest#	}; done
      [ "$rest" = "$term" ] && term=''
      printf '\n'
      continue
    fi
    printf '%s\n' "$line"
    rest=$line
    while [[ $rest =~ $re ]]; do
      m=${BASH_REMATCH[0]}
      pre=${rest%%"$m"*}
      rest=${rest#*"$m"}
      case $pre in *'<') continue ;; esac # here-string (<<<)
      dash=0
      [ -n "${BASH_REMATCH[1]}" ] && dash=1
      term=${BASH_REMATCH[2]}
      break
    done
  done <"$1"
}

# code_lines <file>: the file without comment-only lines and heredoc bodies
# (shell code that the CLI prints for the user is not code the CLI runs).
code_lines() {
  strip_heredocs "$1" | sed '/^[[:space:]]*#/d'
}

# no_match <label> <file> <grep -E pattern>: fails when a code line matches.
no_match() {
  local hits
  hits=$(code_lines "$2" | grep -En -- "$3" || true)
  [ -z "$hits" ] || fail "$2: forbidden construct ($1):
$hits"
}

# no_match_word: like no_match, for a whole word.
no_match_word() {
  local hits
  hits=$(code_lines "$2" | grep -Enw -- "$3" || true)
  [ -z "$hits" ] || fail "$2: forbidden construct ($1):
$hits"
}

check_bash4_constructs() {
  local f=$1
  no_match "declare -A" "$f" 'declare[[:space:]]+-[a-zA-Z]*A'
  no_match "declare -n / local -n" "$f" '(declare|local|typeset)[[:space:]]+-[a-zA-Z]*n'
  no_match "mapfile/readarray" "$f" '(^|[^A-Za-z_])(mapfile|readarray)([^A-Za-z_]|$)'
  no_match 'case conversion / ${v@Q}' "$f" '\$\{[A-Za-z_0-9]+(,,|\^\^|@[QEPAa])'
  no_match "[[ -v ]]" "$f" '\[\[[[:space:]]+-v[[:space:]]'
  no_match 'negative index ${a[-1]}' "$f" '\[-[0-9]+\]'
  no_match ";& or ;;&" "$f" ';;?&'
  no_match "|&" "$f" '\|&'
  no_match "&>>" "$f" '&>>'
  no_match "coproc" "$f" '(^|[^A-Za-z_])coproc([^A-Za-z_]|$)'
  no_match "globstar/lastpipe/compopt" "$f" '(globstar|lastpipe|compopt)'
  no_match "wait -n" "$f" 'wait[[:space:]]+-n'
}

check_gnu_constructs() {
  local f=$1
  no_match_word "realpath" "$f" realpath
  no_match "readlink -f/-e/-m" "$f" 'readlink[[:space:]]+-[a-zA-Z]*[fem]'
  no_match "sed -i" "$f" 'sed[[:space:]]+(-[a-zA-Z]+[[:space:]]+)*-[a-zA-Z]*i'
  no_match_word "stat" "$f" stat
  no_match "grep -P" "$f" 'grep[[:space:]]+(-[a-zA-Z]+[[:space:]]+)*-[a-zA-Z]*P'
  no_match "date +%N" "$f" 'date[[:space:]].*%N'
  no_match "xargs -r" "$f" 'xargs[[:space:]]+-[a-zA-Z]*r'
  no_match "find -printf" "$f" 'find[[:space:]].*-printf'
  no_match "sort -V" "$f" 'sort[[:space:]]+(-[a-zA-Z]+[[:space:]]+)*-[a-zA-Z]*V'
  # mktemp must always get a template.
  local hits
  hits=$(code_lines "$f" | grep -n 'mktemp' | grep -v 'XXXXXX' || true)
  [ -z "$hits" ] || fail "$f: mktemp without a template:
$hits"
}

# Self-test of the heredoc skipping: bodies are ignored, real code is not.
test_portability_heredoc_helper_skips_bodies_only() {
  local tmp out
  tmp=$(mktemp "${TMPDIR:-/tmp}/portability.XXXXXX") || fail "mktemp failed"
  printf '%s\n' \
    'cat <<'"'"'EOF'"'"'' \
    'echo "${a[-1]}"' \
    'complete -F x y' \
    'EOF' \
    'echo "${b[-2]}"' \
    'cat <<-"END"' \
    '	declare -A inner' \
    '	END' \
    'grep x <<<word' \
    'declare -A real' >"$tmp"
  out=$(code_lines "$tmp")
  rm -f "$tmp"
  case $out in *'${a[-1]}'* | *'complete -F'* | *'inner'*) fail "heredoc body not skipped: $out" ;; esac
  case $out in *'${b[-2]}'*) ;; *) fail "code right after the terminator was skipped: $out" ;; esac
  case $out in *'declare -A real'*) ;; *) fail "code after a here-string was skipped: $out" ;; esac
}

test_portability_no_bash4_constructs_anywhere() {
  local f
  for f in $(scripts_present); do
    check_bash4_constructs "$REPO/$f"
  done
  check_bash4_constructs "$REPO/test/run.sh"
  check_bash4_constructs "$REPO/test/lib.sh"
  for f in "$REPO"/test/cases/*.sh; do
    case ${f##*/} in
      portability.sh) continue ;; # holds the patterns themselves
    esac
    check_bash4_constructs "$f"
  done
}

test_portability_no_gnu_extensions_in_shipped_scripts() {
  local f
  for f in $(scripts_present); do
    check_gnu_constructs "$REPO/$f"
  done
}

test_portability_version_line_format() {
  local f n v
  for f in $(scripts_present); do
    [ "$f" = bin/claude-pm ] || continue
    n=$(grep -c '^readonly VERSION="[0-9][0-9.]*"$' "$REPO/$f" || true)
    [ "$n" = 1 ] || fail "$f: expected exactly one 'readonly VERSION=\"X.Y.Z\"' line, found $n"
    v=$(sed -n 's/^readonly VERSION="\([0-9][0-9.]*\)"$/\1/p' "$REPO/$f")
    case $v in
      [0-9]*.[0-9]*.[0-9]*) ;;
      *) fail "$f: VERSION is not X.Y.Z: $v" ;;
    esac
  done
}

test_portability_main_is_last_line() {
  local f last
  for f in $(scripts_present); do
    while IFS= read -r line || [ -n "$line" ]; do
      [ -n "$line" ] && last=$line
    done <"$REPO/$f"
    [ "$last" = 'main "$@"' ] || fail "$f: last line is [$last], expected main \"\$@\""
  done
}

# first_in_main <file>: the first instruction (not blank, not comment) of main.
first_in_main() {
  local in_main=0 line
  while IFS= read -r line; do
    if [ "$in_main" = 0 ]; then
      [ "$line" = 'main() {' ] && in_main=1
      continue
    fi
    case $line in
      '' | [[:space:]]*'#'*) continue ;;
    esac
    printf '%s' "$line"
    return 0
  done <"$1"
  return 1
}

test_portability_check_platform_first_in_main() {
  local f first
  for f in $(scripts_present); do
    first=$(first_in_main "$REPO/$f") || fail "$f: main() not found"
    [ "$first" = '  check_platform' ] || fail "$f: first instruction of main is [$first]"
  done
}

# function_body <file> <name>: lines of the function, up to the closing brace.
function_body() {
  local on=0 line
  while IFS= read -r line; do
    if [ "$on" = 0 ]; then
      if [ "$line" = "$2() {" ]; then
        on=1
        printf '%s\n' "$line"
      fi
      continue
    fi
    printf '%s\n' "$line"
    [ "$line" = '}' ] && return 0
  done <"$1"
  return 1
}

test_portability_check_platform_body_is_identical() {
  local a b
  a=$(function_body "$REPO/bin/claude-pm" check_platform) || fail "check_platform missing in bin/claude-pm"
  [ -n "$a" ] || fail "empty check_platform"
  [ -f "$REPO/install.sh" ] || fail "install.sh is missing"
  b=$(function_body "$REPO/install.sh" check_platform) || fail "check_platform missing in install.sh"
  [ "$a" = "$b" ] || fail "check_platform differs between bin/claude-pm and install.sh"
}

# Nothing outside functions except set -euo pipefail and readonly constants.
test_portability_nothing_outside_functions() {
  local f line in_fn=0 n stripped
  for f in $(scripts_present); do
    n=0
    in_fn=0
    stripped=$(strip_heredocs "$REPO/$f")
    while IFS= read -r line || [ -n "$line" ]; do
      n=$((n + 1))
      if [ "$in_fn" = 1 ]; then
        [ "$line" = '}' ] && in_fn=0
        continue
      fi
      case $line in
        '' | '#'*) ;;
        'set -euo pipefail' | 'set -eu') ;;
        'main "$@"') ;;
        readonly\ *)
          case $line in
            *'$('* | *'`'*) fail "$f:$n: command substitution in a readonly: $line" ;;
          esac
          ;;
        [a-z_]*'() {') in_fn=1 ;;
        [a-z_]*'() {'*'}') ;;
        *) fail "$f:$n: code outside functions: $line" ;;
      esac
    done <<EOF
$stripped
EOF
  done
}

test_portability_no_credentials_access() {
  local f
  for f in $(scripts_present); do
    no_match "credentials file" "$REPO/$f" '\.credentials\.json'
    no_match_word "security (Keychain)" "$REPO/$f" security
  done
}

test_portability_bash_under_test_is_reported() {
  [ -n "$BASH_UNDER_TEST_VERSION" ] || fail "bash version not detected"
  case $BASH_UNDER_TEST in /*) ;; *) fail "bash under test is not absolute: $BASH_UNDER_TEST" ;; esac
  if [ -n "${CLAUDE_PM_TEST_REQUIRE_BASH:-}" ]; then
    [ "${BASH_UNDER_TEST_VERSION%%.*}" = "$CLAUDE_PM_TEST_REQUIRE_BASH" ] ||
      fail "bash $BASH_UNDER_TEST_VERSION, required major $CLAUDE_PM_TEST_REQUIRE_BASH"
  fi
}

test_portability_cli_runs_in_minimal_sandbox() {
  local t
  # Only the closed tool list is reachable: run the CLI with that PATH alone.
  PATH=$SANDBOX_BIN
  export PATH
  cli --version
  assert_code 0
  assert_out_eq "claude-pm $(repo_version)"
  for t in curl wget claude; do
    [ ! -e "$SANDBOX_BIN/$t" ] || fail "sandbox must not contain $t"
  done
}

test_portability_sandbox_has_no_busybox_links() {
  local p name
  for p in "$SANDBOX_BIN"/*; do
    name=${p##*/}
    [ "$name" = sh ] && continue
    if is_busybox "$p"; then
      fail "sandbox tool $name is BusyBox"
    fi
  done
}

# The runner aborts with 1 before running anything on a bad bash selection.
test_portability_abort_on_wrong_required_bash() {
  local wrong=$((${BASH_UNDER_TEST_VERSION%%.*} + 1))
  CLAUDE_PM_TEST_REQUIRE_BASH=$wrong PATH=$ORIG_PATH "$BASH_UNDER_TEST" "$REPO/test/run.sh" cli >/dev/null 2>&1
  [ $? -eq 1 ] || fail "REQUIRE_BASH=$wrong should abort with 1"
}

test_portability_abort_on_relative_bash() {
  local rc=0
  CLAUDE_PM_TEST_BASH=bash PATH=$ORIG_PATH "$BASH_UNDER_TEST" "$REPO/test/run.sh" cli >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || fail "relative CLAUDE_PM_TEST_BASH should abort with 1, got $rc"
}

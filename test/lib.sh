# shellcheck shell=bash
# Test harness for claude-pm: sandboxed PATH, fake tools, asserts and helpers.
# Sourced by test/run.sh (which sets REPO). Must run on bash 3.2 or newer.

ORIG_PATH=$PATH

lib_abort() {
  printf '%s\n' "test: $*" >&2
  exit 1
}

# --- bash under test --------------------------------------------------------

BASH_UNDER_TEST=${CLAUDE_PM_TEST_BASH:-$BASH}
case $BASH_UNDER_TEST in
  /*) ;;
  *) lib_abort "CLAUDE_PM_TEST_BASH must be an absolute path: '$BASH_UNDER_TEST'" ;;
esac
[ -f "$BASH_UNDER_TEST" ] && [ -x "$BASH_UNDER_TEST" ] ||
  lib_abort "CLAUDE_PM_TEST_BASH is not an executable file: '$BASH_UNDER_TEST'"
# shellcheck disable=SC2016 # single quotes intentional: the inner bash must expand BASH_VERSION
BASH_UNDER_TEST_VERSION=$("$BASH_UNDER_TEST" -c 'printf %s "$BASH_VERSION"') ||
  lib_abort "cannot run '$BASH_UNDER_TEST'"
if [ -n "${CLAUDE_PM_TEST_REQUIRE_BASH:-}" ] &&
  [ "${BASH_UNDER_TEST_VERSION%%.*}" != "$CLAUDE_PM_TEST_REQUIRE_BASH" ]; then
  lib_abort "bash major version $CLAUDE_PM_TEST_REQUIRE_BASH required, got $BASH_UNDER_TEST_VERSION ($BASH_UNDER_TEST)"
fi
printf '%s\n' "bash under test: $BASH_UNDER_TEST $BASH_UNDER_TEST_VERSION"

# --- temporary root ---------------------------------------------------------

TEST_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/claude pm test.XXXXXX") || lib_abort "mktemp failed"
trap 'rm -rf -- "${TEST_ROOT:?}"' EXIT
TEST_N=0

# --- tools ------------------------------------------------------------------

# is_busybox <path>: true when the path is, or is a symlink chain to, busybox.
is_busybox() {
  local p=$1 t i=0 rl=
  for t in /usr/bin/readlink /bin/readlink; do
    if [ -x "$t" ]; then
      rl=$t
      break
    fi
  done
  while [ "$i" -lt 20 ]; do
    i=$((i + 1))
    [ "${p##*/}" = busybox ] && return 0
    [ -L "$p" ] || return 1
    [ -n "$rl" ] || return 1
    t=$("$rl" "$p") || return 1
    case $t in
      /*) p=$t ;;
      *) p="${p%/*}/$t" ;;
    esac
  done
  return 1
}

# find_tool <name>: first GNU candidate in /usr/bin or /bin; empty when absent.
# Aborts when only a BusyBox applet exists.
find_tool() {
  local name=$1 dir cand busy=
  for dir in /usr/bin /bin; do
    cand=$dir/$name
    [ -x "$cand" ] || continue
    if is_busybox "$cand"; then
      busy=$cand
      continue
    fi
    FOUND_TOOL=$cand
    return 0
  done
  if [ -n "$busy" ]; then
    lib_abort "only BusyBox $name found; install the GNU tools (rule 64)"
  fi
  FOUND_TOOL=
  return 0
}

# Tools the CLI may use (spec section 2). Linked into SANDBOX_BIN.
SANDBOX_TOOLS="cat chmod grep ln mkdir mktemp mv ps readlink rm sed sha256sum tr uname"

# Tools of the harness itself, called by absolute path, never in the sandbox PATH.
for _t in find head ls id sha256sum sort script python3; do
  find_tool "$_t"
  case $_t in
    find) T_FIND=$FOUND_TOOL ;;
    head) T_HEAD=$FOUND_TOOL ;;
    ls) T_LS=$FOUND_TOOL ;;
    id) T_ID=$FOUND_TOOL ;;
    sha256sum) T_SHA256SUM=$FOUND_TOOL ;;
    sort) T_SORT=$FOUND_TOOL ;;
    script) T_SCRIPT=$FOUND_TOOL ;; # optional: empty when absent
    python3) T_PYTHON3=$FOUND_TOOL ;; # optional: empty when absent
  esac
  if [ "$_t" != script ] && [ "$_t" != python3 ] && [ -z "$FOUND_TOOL" ]; then
    lib_abort "required tool not found: $_t"
  fi
done
# shellcheck disable=SC2034 # T_PYTHON3 is used by test/cases/vscode.sh
: "${T_PYTHON3-}"
unset _t

# build_sandbox <dir> [tool...]: links the allowed tools, minus the listed ones.
build_sandbox() {
  local dir=$1 skip=" ${*:2} " t sh_path
  mkdir -p -- "$dir"
  for t in $SANDBOX_TOOLS; do
    case $skip in *" $t "*) continue ;; esac
    find_tool "$t"
    [ -n "$FOUND_TOOL" ] || lib_abort "required tool not found: $t"
    ln -s -- "$FOUND_TOOL" "$dir/$t"
  done
  ln -s -- "$BASH_UNDER_TEST" "$dir/bash"
  for sh_path in /bin/sh /usr/bin/sh; do
    if [ -x "$sh_path" ]; then
      ln -s -- "$sh_path" "$dir/sh"
      break
    fi
  done
  [ -e "$dir/sh" ] || lib_abort "no sh found"
}

SANDBOX_BIN=$TEST_ROOT/sandbox
build_sandbox "$SANDBOX_BIN"

# --- mocks ------------------------------------------------------------------

MOCK_BIN=$TEST_ROOT/mocks
mkdir -p -- "$MOCK_BIN"
cat >"$MOCK_BIN/claude" <<'EOF'
#!/bin/sh
args=
for a in "$@"; do
  args="$args[$a]"
done
printf '%s\n' "CONFIG=${CLAUDE_CONFIG_DIR-<unset>} ACCOUNT=${CLAUDE_PM_ACCOUNT-} ARGS=$args" >>"${MOCK_LOG:-/dev/null}"
printf '%s\n' "CHOSEN=${CLAUDE_PM_CHOSEN-<unset>}" >>"${MOCK_CHOSEN_LOG:-/dev/null}"
if [ "${1:-}" = "--version" ]; then
  printf '%s\n' "9.9.9 (Claude Code)"
else
  printf '%s\n' "CONFIG=${CLAUDE_CONFIG_DIR-<unset>} ACCOUNT=${CLAUDE_PM_ACCOUNT-} ARGS=$args"
fi
exit "${FAKE_CLAUDE_EXIT:-0}"
EOF
chmod 755 "$MOCK_BIN/claude"

# curl and wget mocks (one script, told apart by $0): serve
# $FIXTURES/releases/... (and $FIXTURES/raw/... for raw.githubusercontent.com)
# from the URL and log every URL to NET_LOG. "Not found" is 22 for curl and 8
# for wget; FAKE_NET=fail gives 7 / 4; FAKE_NET=partial writes half the file and
# gives 18 / 4. The harness tools are passed by absolute path.
export T_FIND T_HEAD
cat >"$MOCK_BIN/curl" <<'EOF'
#!/bin/sh
case ${0##*/} in
  curl) flag=-o notfound=22 netfail=7 partial=18 ;;
  *) flag=-O notfound=8 netfail=4 partial=4 ;;
esac
out=
url=
prev=
for a in "$@"; do
  if [ "$prev" = "$flag" ]; then out=$a; fi
  prev=$a
  url=$a
done
printf '%s\n' "$url" >>"${NET_LOG:-/dev/null}"
[ -n "$out" ] || exit 2
if [ "${FAKE_NET:-}" = fail ]; then
  exit "$netfail"
fi
case $url in
  https://github.com/pedrohrb7/claude-pm/releases/*) src=$FIXTURES/releases/${url#https://github.com/pedrohrb7/claude-pm/releases/} ;;
  https://raw.githubusercontent.com/*) src=$FIXTURES/raw/${url#https://raw.githubusercontent.com/} ;;
  *) exit "$notfound" ;;
esac
[ -f "$src" ] || exit "$notfound"
if [ "${FAKE_NET:-}" = partial ]; then
  size=$("$T_FIND" "$src" -printf '%s')
  "$T_HEAD" -c $((size / 2)) "$src" >"$out"
  exit "$partial"
fi
cat "$src" >"$out"
EOF
chmod 755 "$MOCK_BIN/curl"
cp -- "$MOCK_BIN/curl" "$MOCK_BIN/wget"

REAL_UNAME=
for _d in /usr/bin /bin; do
  if [ -x "$_d/uname" ]; then
    REAL_UNAME=$_d/uname
    break
  fi
done
unset _d

# make_ext_bin: a fake editor-extension binary at an absolute path with a space.
# Sets EXT_BIN and EXT_LOG. Each call logs CWD, CONFIG, ACCOUNT, CHOSEN and the
# args, prints EXT-OUT and the args, copies stdin with FAKE_EXT_STDIN=1 and
# exits with FAKE_EXT_EXIT.
make_ext_bin() {
  local dir=$TEST_ROOT/ext\ $TEST_N/resources/native-binary
  mkdir -p -- "$dir"
  EXT_BIN=$dir/claude
  EXT_LOG=$TEST_ROOT/ext\ $TEST_N.log
  : >"$EXT_LOG"
  cat >"$EXT_BIN" <<'EOF2'
#!/bin/sh
args=
for a in "$@"; do
  args="$args[$a]"
done
printf '%s\n' "CWD=$(pwd) CONFIG=${CLAUDE_CONFIG_DIR-<unset>} ACCOUNT=${CLAUDE_PM_ACCOUNT-<unset>} CHOSEN=${CLAUDE_PM_CHOSEN-<unset>} ARGS=$args" >>"${EXT_LOG:-/dev/null}"
printf '%s\n' "EXT-OUT ARGS=$args"
if [ "${FAKE_EXT_STDIN:-}" = 1 ]; then
  cat
fi
exit "${FAKE_EXT_EXIT:-0}"
EOF2
  chmod 755 "$EXT_BIN"
  export EXT_BIN EXT_LOG
}

_ext_last() {
  local l last=
  [ -s "$EXT_LOG" ] || fail "the extension binary was not called"
  while IFS= read -r l; do last=$l; done <"$EXT_LOG"
  EXT_LAST=$last
}

# assert_ext_called_with a1 a2...: the last call had exactly these args.
assert_ext_called_with() {
  local want='' a
  for a in "$@"; do
    want="${want}[$a]"
  done
  _ext_last
  case $EXT_LAST in
    *" ARGS=$want") ;;
    *) fail "extension binary args differ: expected ARGS=$want, got: $EXT_LAST" ;;
  esac
}

assert_ext_not_called() {
  [ ! -s "$EXT_LOG" ] || fail "the extension binary should not have been called: $(<"$EXT_LOG")"
}

# assert_ext_field <CWD|CONFIG|ACCOUNT|CHOSEN> <value>: field of the last call.
assert_ext_field() {
  local f=$1 v=$2 rest
  _ext_last
  case $f in
    CWD) rest=${EXT_LAST#CWD=}; rest=${rest%% CONFIG=*} ;;
    CONFIG) rest=${EXT_LAST#* CONFIG=}; rest=${rest%% ACCOUNT=*} ;;
    ACCOUNT) rest=${EXT_LAST#* ACCOUNT=}; rest=${rest%% CHOSEN=*} ;;
    CHOSEN) rest=${EXT_LAST#* CHOSEN=}; rest=${rest%% ARGS=*} ;;
    *) fail "unknown field $f" ;;
  esac
  [ "$rest" = "$v" ] || fail "extension $f is [$rest], expected [$v]: $EXT_LAST"
}


# --- per-test state ---------------------------------------------------------

# reset_env: fresh HOME and a clean environment. Call in the test subshell.
reset_env() {
  local v
  HOME=$TEST_ROOT/home\ $TEST_N
  mkdir -p -- "$HOME"
  cd "$HOME" || exit 1
  for v in $(compgen -v); do
    case $v in
      CLAUDE_PM_TEST_*) ;;
      BASH_ENV | ENV | CDPATH | ZDOTDIR | CLAUDE_CONFIG_DIR | CLAUDE_PM_* | FAKE_* | XDG_CONFIG_HOME | XDG_DATA_HOME | WSL_DISTRO_NAME | \
        CLAUDE_CODE_OAUTH_TOKEN | ANTHROPIC_AUTH_TOKEN | ANTHROPIC_API_KEY | ANTHROPIC_PROFILE | \
        CLAUDE_CODE_USE_BEDROCK | CLAUDE_CODE_USE_VERTEX | CLAUDE_CODE_USE_FOUNDRY)
        unset "$v"
        ;;
    esac
  done
  SANDBOX_BIN=$TEST_ROOT/sandbox
  NO_COLOR=1
  TERM=xterm
  PATH="$MOCK_BIN:$SANDBOX_BIN"
  SHELL=/bin/sh
  MOCK_LOG=$TEST_ROOT/mock\ $TEST_N.log
  MOCK_CHOSEN_LOG=$TEST_ROOT/mock-chosen\ $TEST_N.log
  NET_LOG=$TEST_ROOT/net\ $TEST_N.log
  UNAME_LOG=$TEST_ROOT/uname\ $TEST_N.log
  FIXTURES=$TEST_ROOT/fixtures\ $TEST_N
  : >"$MOCK_LOG"
  : >"$MOCK_CHOSEN_LOG"
  : >"$NET_LOG"
  : >"$UNAME_LOG"
  COPY_BIN=$HOME/.local/bin/claude-pm
  SUB_N=0
  export HOME NO_COLOR TERM PATH SHELL MOCK_LOG MOCK_CHOSEN_LOG NET_LOG UNAME_LOG FIXTURES
}

# fail <message>: marks the current test as failed.
fail() {
  printf '%s\n' "$*" >"$TEST_ROOT/result.msg"
  exit 1
}

# skip <reason>: skips the current test (a failure under CLAUDE_PM_TEST_STRICT=1).
skip() {
  if [ "${CLAUDE_PM_TEST_STRICT:-}" = 1 ]; then
    fail "would skip (strict mode): $*"
  fi
  printf '%s\n' "$*" >"$TEST_ROOT/result.msg"
  exit 3
}

need_non_root() {
  if [ "$("$T_ID" -u)" = 0 ]; then
    skip "running as root: permissions are ignored"
  fi
}

# need_shell zsh|fish
need_shell() {
  local p
  p=$(PATH=$ORIG_PATH type -P "$1" 2>/dev/null) || p=
  [ -n "$p" ] || skip "$1 not installed"
  # shellcheck disable=SC2034
  NEED_SHELL_PATH=$p
}

# --- running the CLI --------------------------------------------------------

# _run <stdin-file> <program> args...: sets OUT, ERR, CODE, OUT_FILE, ERR_FILE.
_run() {
  local in=$1 prog=$2
  shift 2
  SUB_N=$((${SUB_N:-0} + 1))
  OUT_FILE=$TEST_ROOT/out\ $TEST_N.$SUB_N
  ERR_FILE=$TEST_ROOT/err\ $TEST_N.$SUB_N
  CODE=0
  "$prog" "$@" <"$in" >"$OUT_FILE" 2>"$ERR_FILE" || CODE=$?
  OUT=$(<"$OUT_FILE")
  ERR=$(<"$ERR_FILE")
}

cli() { _run /dev/null "$REPO/bin/claude-pm" "$@"; }

# cli_in <stdin-text> args...
cli_in() {
  local text=$1
  shift
  local in=$TEST_ROOT/in\ $TEST_N
  printf '%s' "$text" >"$in"
  _run "$in" "$REPO/bin/claude-pm" "$@"
}

installer() { _run /dev/null "$REPO/install.sh" "$@"; }

# copy_cli: puts a copy of bin/claude-pm in $COPY_BIN (once per test).
copy_cli() {
  if [ ! -x "$COPY_BIN" ]; then
    mkdir -p -- "${COPY_BIN%/*}"
    cat <"$REPO/bin/claude-pm" >"$COPY_BIN"
    chmod 755 "$COPY_BIN"
  fi
}

# cli_copy args...: runs the copy, so update/uninstall never touch the repo.
cli_copy() {
  copy_cli
  _run /dev/null "$COPY_BIN" "$@"
}

# run_tty <cmd> args...: runs under a pty (util-linux script); output in OUT.
run_tty() {
  local cmd='' a
  [ -n "$T_SCRIPT" ] || skip "script not installed"
  "$T_SCRIPT" --version 2>/dev/null | grep -q util-linux || skip "script is not the util-linux one"
  for a in "$@"; do
    cmd="$cmd $(printf '%q' "$a")"
  done
  SUB_N=$((${SUB_N:-0} + 1))
  OUT_FILE=$TEST_ROOT/out\ $TEST_N.$SUB_N
  CODE=0
  "$T_SCRIPT" -qec "$cmd" /dev/null </dev/null >"$OUT_FILE" 2>&1 || CODE=$?
  OUT=$(<"$OUT_FILE")
  OUT=${OUT//$'\r'/}
  ERR=$OUT
}

# --- fakes ------------------------------------------------------------------

# fake_uname <value> | --fail
fake_uname() {
  local dir
  SUB_N=$((${SUB_N:-0} + 1))
  dir=$TEST_ROOT/uname\ $TEST_N.$SUB_N
  mkdir -p -- "$dir"
  cat >"$dir/uname" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >>"\$UNAME_LOG"
if [ "\${FAKE_UNAME_FAIL:-}" = 1 ]; then
  exit 1
fi
if [ "\$*" = "-s" ]; then
  printf '%s\n' "\$FAKE_UNAME_S"
  exit 0
fi
exec "$REAL_UNAME" "\$@"
EOF
  chmod 755 "$dir/uname"
  if [ "${1:-}" = "--fail" ]; then
    FAKE_UNAME_FAIL=1
    FAKE_UNAME_S=
  else
    FAKE_UNAME_FAIL=
    FAKE_UNAME_S=${1-}
  fi
  export FAKE_UNAME_S FAKE_UNAME_FAIL
  PATH="$dir:$PATH"
  export PATH
}

# sandbox_without <tool...>: replaces the sandbox by one without those tools.
sandbox_without() {
  local dir old=$SANDBOX_BIN
  SUB_N=$((${SUB_N:-0} + 1))
  dir=$TEST_ROOT/sandbox\ $TEST_N.$SUB_N
  build_sandbox "$dir" "$@"
  SANDBOX_BIN=$dir
  PATH=${PATH/"$old"/"$dir"}
  export PATH
}

# --- asserts ----------------------------------------------------------------

_show() { printf 'exit=%s\n--- stdout ---\n%s\n--- stderr ---\n%s' "$CODE" "$OUT" "$ERR"; }

assert_code() {
  [ "$CODE" = "$1" ] || fail "expected exit $1, got $CODE
$(_show)"
}

assert_out_has() {
  case $OUT in
    *"$1"*) ;;
    *) fail "stdout does not contain [$1]
$(_show)" ;;
  esac
}

assert_err_has() {
  case $ERR in
    *"$1"*) ;;
    *) fail "stderr does not contain [$1]
$(_show)" ;;
  esac
}

assert_out_eq() {
  [ "$OUT" = "$1" ] || fail "stdout differs
expected: [$1]
$(_show)"
}

assert_err_eq() {
  [ "$ERR" = "$1" ] || fail "stderr differs
expected: [$1]
$(_show)"
}

assert_no_err() {
  [ ! -s "$ERR_FILE" ] || fail "stderr should be empty
$(_show)"
}

assert_out_empty() {
  [ ! -s "$OUT_FILE" ] || fail "stdout should be empty
$(_show)"
}

assert_mode_700() {
  local m
  # shellcheck disable=SC2046
  set -- "$1" $("$T_LS" -ld -- "$1")
  m=$2
  [ "${m#?}" = "rwx------" ] || fail "$1 should have mode 700, got $m"
}

assert_link_to() {
  [ -L "$1" ] || fail "$1 is not a symlink"
  [ "$(readlink "$1")" = "$2" ] || fail "$1 points to $(readlink "$1"), expected $2"
}

assert_claude_not_called() {
  [ ! -s "$MOCK_LOG" ] || fail "claude should not have been called: $(<"$MOCK_LOG")"
}

# assert_claude_args a1 a2...: the last claude call had exactly these args.
assert_claude_args() {
  local want='' a last=
  for a in "$@"; do
    want="${want}[$a]"
  done
  [ -s "$MOCK_LOG" ] || fail "claude was not called"
  local l
  while IFS= read -r l; do last=$l; done <"$MOCK_LOG"
  case $last in
    *" ARGS=$want") ;;
    *) fail "claude args differ: expected ARGS=$want, got: $last" ;;
  esac
}

# assert_claude_chosen <value|<unset>>: CLAUDE_PM_CHOSEN seen by the last claude call.
assert_claude_chosen() {
  local l last=
  [ -s "$MOCK_CHOSEN_LOG" ] || fail "claude was not called"
  while IFS= read -r l; do last=$l; done <"$MOCK_CHOSEN_LOG"
  [ "$last" = "CHOSEN=$1" ] || fail "claude saw $last, expected CHOSEN=$1"
}

assert_no_net() {
  [ ! -s "$NET_LOG" ] || fail "network was used: $(<"$NET_LOG")"
}

assert_uname_called() {
  [ -s "$UNAME_LOG" ] || fail "uname was not called"
}

# tree_list <dir>: recursive listing with types, modes, sizes, link targets and
# sha256 of file contents.
tree_list() {
  "$T_FIND" "$1" -printf '%P\t%y\t%m\t%s\t%l\n' | "$T_SORT"
  "$T_FIND" "$1" -type f -exec "$T_SHA256SUM" {} + | "$T_SORT"
}

# snapshot_tree <dir> then assert_tree_unchanged <dir>.
snapshot_tree() {
  local key=${1//\//_}
  tree_list "$1" >"$TEST_ROOT/snap $TEST_N $key"
}

assert_tree_unchanged() {
  local key=${1//\//_} before after
  before=$(<"$TEST_ROOT/snap $TEST_N $key")
  after=$(tree_list "$1")
  [ "$before" = "$after" ] || fail "tree $1 changed
--- before ---
$before
--- after ---
$after"
}

# --- misc helpers -----------------------------------------------------------

# repo_version: the VERSION of bin/claude-pm, read without running it.
repo_version() {
  sed -n 's/^readonly VERSION="\([0-9][0-9.]*\)"$/\1/p' "$REPO/bin/claude-pm"
}

# write_login <file> [email] [org]: a minimal .claude.json with an oauthAccount.
write_login() {
  local f=$1 email=${2:-} org=${3:-}
  mkdir -p -- "${f%/*}"
  {
    printf '%s' '{"numStartups": 3, "oauthAccount": {'
    [ -z "$email" ] || printf '"emailAddress": "%s", ' "$email"
    [ -z "$org" ] || printf '"organizationName": "%s", ' "$org"
    printf '%s\n' '"accountUuid": "x"}}'
  } >"$f"
}

# _release_into <dir> <version>: a fake release (executable plus .sha256) whose
# VERSION line is replaced.
_release_into() {
  local dir=$1 ver=$2
  mkdir -p -- "$dir"
  sed "s/^readonly VERSION=\"[0-9][0-9.]*\"\$/readonly VERSION=\"$ver\"/" "$REPO/bin/claude-pm" >"$dir/claude-pm"
  chmod 755 "$dir/claude-pm"
  (cd -- "$dir" && "$T_SHA256SUM" claude-pm >claude-pm.sha256)
}

# make_release <version>: fake release v<version> in $FIXTURES.
make_release() { _release_into "$FIXTURES/releases/download/v$1" "$1"; }

# make_latest <version>: fake "latest" release in $FIXTURES.
make_latest() { _release_into "$FIXTURES/releases/latest/download" "$1"; }

# cli_copy_in <stdin-text> args...: like cli_copy, with text on stdin.
cli_copy_in() {
  local text=$1 in=$TEST_ROOT/in\ $TEST_N
  shift
  copy_cli
  printf '%s' "$text" >"$in"
  _run "$in" "$COPY_BIN" "$@"
}

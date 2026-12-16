#!/usr/bin/env bash
# claude-pm installer. Run it with:  curl -fsSL <raw url of this file> | bash
# All code is in functions and the last line calls main, so a download cut in
# the middle runs nothing.
set -euo pipefail

readonly RELEASES_URL="https://github.com/pedrohrb7/claude-pm/releases"

# --- platform (rule 68); the body is the same as in bin/claude-pm -----------

check_platform() {
  local os
  os=$(uname -s 2>/dev/null) || os=
  os=${os//[[:cntrl:]]/}
  case $os in
    Linux) return 0 ;;
    Darwin) printf '%s\n' "claude-pm: error: macOS not supported yet; claude-pm runs on Linux and WSL only" >&2 ;;
    *) printf '%s\n' "claude-pm: error: unsupported operating system '${os:-unknown}'; claude-pm runs on Linux and WSL only" >&2 ;;
  esac
  exit 1
}

# --- output -----------------------------------------------------------------

setup_colors() {
  C_RED='' C_RESET=''
  if [ -z "${NO_COLOR:-}" ] && [ "${TERM:-}" != dumb ] && [ -t 2 ]; then
    C_RED=$(printf '\033[31m')
    C_RESET=$(printf '\033[0m')
  fi
  return 0
}

err() {
  printf '%s\n' "claude-pm: ${C_RED:-}error${C_RESET:-}: $*" >&2
}

info() {
  printf '%s\n' "$*"
}

# die <code> <msg>
die() {
  local code=$1
  shift
  err "$*"
  exit "$code"
}

# --- network ----------------------------------------------------------------

# download <url> <out>: uses DL_TOOL (curl or wget). Returns 0, 4 when the
# server says "not found" (curl 22, wget 8) or 1 for any other failure.
download() {
  local url=$1 out=$2 rc=0
  if [ "$DL_TOOL" = curl ]; then
    curl -fsSL --proto '=https' --tlsv1.2 -o "$out" "$url" 2>/dev/null || rc=$?
    [ "$rc" != 22 ] || return 4
  else
    wget -q -O "$out" "$url" 2>/dev/null || rc=$?
    [ "$rc" != 8 ] || return 4
  fi
  [ "$rc" = 0 ] || return 1
  return 0
}

# release_version <file>: the VERSION of a claude-pm executable; empty when none.
release_version() {
  local v
  v=$(sed -n 's/^readonly VERSION="\([0-9][0-9.]*\)"$/\1/p' "$1") || v=
  printf '%s' "${v%%$'\n'*}"
}

inst_cleanup() {
  [ -z "${INST_TMP:-}" ] || rm -f -- "$INST_TMP" "$INST_TMP.sha256"
  return 0
}

# --- messages after the install ---------------------------------------------

# show_path_hint <dir>: how to put <dir> in the PATH, for the user's shell.
show_path_hint() {
  local dir=$1 shown=$1 sh line rc
  sh=${SHELL:-}
  sh=${sh##*/}
  if [ -n "${HOME:-}" ]; then
    case $dir in
      "$HOME"/*) shown="\$HOME/${dir#"$HOME"/}" ;;
    esac
  fi
  case $sh in
    fish)
      line="fish_add_path $shown"
      rc=
      ;;
    zsh)
      line="export PATH=\"$shown:\$PATH\""
      rc=\~/.zshrc
      ;;
    bash)
      line="export PATH=\"$shown:\$PATH\""
      rc=\~/.bashrc
      ;;
    *)
      line="export PATH=\"$shown:\$PATH\""
      rc="your shell's startup file"
      ;;
  esac
  info ""
  info "$shown is not in your PATH."
  if [ -n "$rc" ]; then
    info "Add this line to $rc:"
  else
    info "Run this once:"
  fi
  info "  $line"
}

# show_init_hint: the init line for the user's shell.
show_init_hint() {
  local sh
  sh=${SHELL:-}
  sh=${sh##*/}
  info ""
  case $sh in
    fish) info 'Then enable completion with:  claude-pm init fish | source' ;;
    zsh) info 'Then enable completion with:  eval "$(claude-pm init zsh)"' ;;
    bash) info 'Then enable completion with:  eval "$(claude-pm init bash)"' ;;
    *) info 'Then enable completion with:  eval "$(claude-pm init bash)"  (or init zsh, init fish)' ;;
  esac
  info "Add --wrapper to also define a claude function that runs claude-pm."
}

# show_vscode_hint <claude-pm>: the VS Code setting and its steps, as printed by
# the installed executable itself. A release without `init vscode` (or any
# failure) shows nothing and does not change the exit code of the installer.
show_vscode_hint() {
  local out
  out=$("$1" init vscode </dev/null 2>&1) || return 0
  info ""
  info "$out"
}

# --- main -------------------------------------------------------------------

main() {
  check_platform
  setup_colors

  local dir want re base url rc=0 line sum have new old='' link='' dest tmp
  dir=${CLAUDE_PM_BIN_DIR:-}
  if [ -z "$dir" ]; then
    [ -n "${HOME:-}" ] || die 1 "HOME is not set"
    dir=$HOME/.local/bin
  fi
  case $dir in
    /*) ;;
    *) die 2 "CLAUDE_PM_BIN_DIR must be an absolute path: '${dir//[[:cntrl:]]/}'" ;;
  esac
  while [ "${#dir}" -gt 1 ] && [ "${dir%/}" != "$dir" ]; do
    dir=${dir%/}
  done

  want=${CLAUDE_PM_VERSION:-}
  re='^v?([0-9]+\.[0-9]+\.[0-9]+)$'
  if [ -n "$want" ]; then
    [[ $want =~ $re ]] || die 2 "invalid version '${want//[[:cntrl:]]/}'; expected X.Y.Z or vX.Y.Z"
    want=${BASH_REMATCH[1]}
    base="$RELEASES_URL/download/v$want"
  else
    base="$RELEASES_URL/latest/download"
  fi

  if [ -n "$(type -P curl 2>/dev/null)" ]; then
    DL_TOOL=curl
  elif [ -n "$(type -P wget 2>/dev/null)" ]; then
    DL_TOOL=wget
  else
    die 1 "install needs curl or wget"
  fi
  [ -n "$(type -P sha256sum 2>/dev/null)" ] || die 1 "install needs sha256sum"

  mkdir -p -- "$dir" || die 1 "cannot create $dir"
  INST_TMP=$(mktemp "$dir/.claude-pm.install.XXXXXX") || die 1 "cannot create a temporary file in $dir"
  trap inst_cleanup EXIT
  : >"$INST_TMP.sha256" || die 1 "cannot create a temporary file in $dir"
  tmp=$INST_TMP

  for url in "$base/claude-pm.sha256" "$base/claude-pm"; do
    rc=0
    if [ "$url" = "$base/claude-pm" ]; then
      download "$url" "$tmp" || rc=$?
    else
      download "$url" "$tmp.sha256" || rc=$?
    fi
    if [ "$rc" = 4 ] && [ -n "$want" ]; then
      die 1 "version v$want not found"
    elif [ "$rc" != 0 ]; then
      die 1 "could not download $url"
    fi
  done

  line=
  IFS= read -r line <"$tmp.sha256" || true
  sum=${line%%[[:space:]]*}
  sum=$(printf '%s' "$sum" | tr 'A-F' 'a-f')
  re='^[0-9a-f]{64}$'
  [[ $sum =~ $re ]] || die 1 "invalid checksum file from $base/claude-pm.sha256; nothing was installed"
  have=$(sha256sum -- "$tmp") || die 1 "sha256sum failed; nothing was installed"
  have=${have%%[[:space:]]*}
  [ "$have" = "$sum" ] || die 1 "checksum mismatch; nothing was installed"

  new=$(release_version "$tmp")
  [ -n "$new" ] || die 1 "downloaded file is not a claude-pm release"

  dest=$dir/claude-pm
  if [ -L "$dest" ]; then
    link=$(readlink "$dest" 2>/dev/null) || link=
  elif [ -f "$dest" ]; then
    old=$(release_version "$dest")
    if [ "$old" = "$new" ]; then
      info "claude-pm $new is already installed at $dest"
      return 0
    fi
  fi

  chmod 755 "$tmp" || die 1 "cannot make the executable runnable"
  mv -f -- "$tmp" "$dest" || die 1 "cannot install $dest"

  if [ -n "$link" ]; then
    info "Installed claude-pm $new to $dest (replaced the symlink to $link; the target was not changed)"
  elif [ -n "$old" ]; then
    info "Updated claude-pm $old -> $new ($dest)"
  else
    info "Installed claude-pm $new to $dest"
  fi

  case ":${PATH:-}:" in
    *":$dir:"*) ;;
    *) show_path_hint "$dir" ;;
  esac
  show_init_hint
  show_vscode_hint "$dest"
  return 0
}

main "$@"

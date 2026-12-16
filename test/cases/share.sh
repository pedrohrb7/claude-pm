# shellcheck shell=bash
# Area: share - `share <name>` and `add --share` (rule 38).

SHARE_ACC=
share_setup() {
  SHARE_ACC=$HOME/.local/share/claude-pm/accounts
  mkdir -p -- "$HOME/.claude"
}

share_make_all() {
  local i
  for i in CLAUDE.md settings.json keybindings.json; do
    printf '%s\n' "$i" >"$HOME/.claude/$i"
  done
  for i in agents commands skills output-styles hooks templates plugins; do
    mkdir -p -- "$HOME/.claude/$i"
  done
}

test_share_add_share_links_only_existing() {
  share_setup
  printf 'x\n' >"$HOME/.claude/CLAUDE.md"
  mkdir -p -- "$HOME/.claude/agents"
  cli add work --share
  assert_code 0
  assert_no_err
  assert_out_eq "Created account 'work' at ~/.local/share/claude-pm/accounts/work
Linked CLAUDE.md
Linked agents
Next: claude-pm login work"
  assert_link_to "$SHARE_ACC/work/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
  assert_link_to "$SHARE_ACC/work/agents" "$HOME/.claude/agents"
  [ ! -e "$SHARE_ACC/work/settings.json" ] && [ ! -L "$SHARE_ACC/work/settings.json" ] || fail "linked a missing item"
  assert_claude_not_called
}

test_share_add_share_flag_before_name() {
  share_setup
  share_make_all
  cli add --share work
  assert_code 0
  assert_link_to "$SHARE_ACC/work/settings.json" "$HOME/.claude/settings.json"
}

test_share_add_share_without_source() {
  cli add work --share
  assert_code 0
  assert_out_has "Nothing to share"
  assert_out_has "Next: claude-pm login work"
}

test_share_add_without_flag_links_nothing() {
  share_setup
  share_make_all
  cli add work
  assert_code 0
  [ -z "$(ls -A "$SHARE_ACC/work")" ] || fail "add without --share created entries"
}

test_share_links_all_items_and_never_plugins() {
  local i
  share_setup
  share_make_all
  cli add work
  cli share work
  assert_code 0
  assert_no_err
  for i in CLAUDE.md settings.json keybindings.json agents commands skills output-styles hooks templates; do
    assert_out_has "Linked $i"
    assert_link_to "$SHARE_ACC/work/$i" "$HOME/.claude/$i"
  done
  [ ! -e "$SHARE_ACC/work/plugins" ] && [ ! -L "$SHARE_ACC/work/plugins" ] || fail "plugins was linked"
  assert_out_eq "Linked CLAUDE.md
Linked settings.json
Linked keybindings.json
Linked agents
Linked commands
Linked skills
Linked output-styles
Linked hooks
Linked templates"
}

test_share_repeat_changes_nothing() {
  share_setup
  share_make_all
  cli add work --share
  snapshot_tree "$HOME"
  cli share work
  assert_code 0
  assert_out_eq "Nothing to share"
  assert_tree_unchanged "$HOME"
}

test_share_keeps_existing_file_and_broken_link() {
  share_setup
  share_make_all
  cli add work
  printf 'mine\n' >"$SHARE_ACC/work/CLAUDE.md"
  ln -s -- "$HOME/nowhere" "$SHARE_ACC/work/settings.json"
  cli share work
  assert_code 0
  [ ! -L "$SHARE_ACC/work/CLAUDE.md" ] && [ "$(<"$SHARE_ACC/work/CLAUDE.md")" = mine ] || fail "existing file replaced"
  assert_link_to "$SHARE_ACC/work/settings.json" "$HOME/nowhere"
  assert_link_to "$SHARE_ACC/work/agents" "$HOME/.claude/agents"
}

test_share_source_ignores_claude_config_dir() {
  share_setup
  mkdir -p -- "$HOME/other"
  printf 'x\n' >"$HOME/other/CLAUDE.md"
  printf 'y\n' >"$HOME/.claude/settings.json"
  cli add work
  CLAUDE_CONFIG_DIR=$HOME/other cli share work
  assert_code 0
  assert_link_to "$SHARE_ACC/work/settings.json" "$HOME/.claude/settings.json"
  [ ! -L "$SHARE_ACC/work/CLAUDE.md" ] || fail "used CLAUDE_CONFIG_DIR as source"
}

test_share_main_exit_2() {
  share_setup
  share_make_all
  cli share main
  assert_code 2
  assert_out_empty
  [ ! -e "$HOME/.local/share/claude-pm" ] || fail "data dir created"
}

test_share_invalid_name_exit_2() {
  local n
  for n in Work -x a/b ''; do
    cli share "$n"
    assert_code 2
    assert_out_empty
  done
}

test_share_usage_exit_2() {
  cli share
  assert_code 2
  assert_err_has "usage: claude-pm share <name>"
  cli share a b
  assert_code 2
}

test_share_unknown_account_exit_1() {
  cli share ghost
  assert_code 1
  assert_err_has "does not exist"
}

test_share_adopted_exit_1_no_links() {
  share_setup
  share_make_all
  mkdir -p -- "$HOME/dev/client"
  cli adopt client "$HOME/dev/client"
  cli share client
  assert_code 1
  assert_out_empty
  [ -z "$(ls -A "$HOME/dev/client")" ] || fail "links created in the adopted directory"
}

test_share_broken_adopted_exit_1() {
  share_setup
  share_make_all
  mkdir -p -- "$HOME/dev/gone"
  cli adopt gone "$HOME/dev/gone"
  rmdir "$HOME/dev/gone"
  cli share gone
  assert_code 1
  assert_out_empty
}

test_share_home_with_special_characters() {
  HOME=$HOME/it\'s\ a\\b
  mkdir -p -- "$HOME"
  export HOME
  share_setup
  printf 'x\n' >"$HOME/.claude/CLAUDE.md"
  cli add work --share
  assert_code 0
  assert_link_to "$HOME/.local/share/claude-pm/accounts/work/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
}

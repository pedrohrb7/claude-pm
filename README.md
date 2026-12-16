# claude-pm

Run several [Claude Code](https://code.claude.com) accounts side by side. Each account is a separate config directory selected through `CLAUDE_CONFIG_DIR`; `claude-pm` creates them, picks the right one for the current directory and runs `claude` with it. Your existing `~/.claude` stays untouched and is always available as the account `main`.

## Platforms

Linux and WSL only. macOS is planned for a future version. Native Windows and any other system are refused with an error by every command, including `help`. Requires bash 3.2 or newer and the GNU tools of those systems (BSD tools are not supported).

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/pedrohrb7/claude-pm/v1.1.0/install.sh | bash
```

To read the script before running it:

```bash
curl -fsSL -o install.sh https://raw.githubusercontent.com/pedrohrb7/claude-pm/v1.1.0/install.sh
less install.sh
bash install.sh
```

The installer needs `curl` or `wget`, and `sha256sum`. It downloads `claude-pm` and `claude-pm.sha256` from the GitHub release, installs nothing unless the SHA-256 matches, and puts `claude-pm` in `~/.local/bin`. An unknown `CLAUDE_PM_VERSION` fails with `version vX.Y.Z not found`.

| Variable | Effect |
|---|---|
| `CLAUDE_PM_BIN_DIR` | Install into this absolute directory instead of `~/.local/bin`. |
| `CLAUDE_PM_VERSION` | Install this version instead of the latest. |

If the install directory is not in your `PATH`, the installer prints the line to add to your shell's rc file (for example `export PATH="$HOME/.local/bin:$PATH"`). After the `init` hint it also prints the VS Code setting line and its steps (the output of `claude-pm init vscode`, see [Editors](#editors)); it prints nothing of this when the same version is already installed.

## Quick start

```bash
claude-pm add work --share   # create the account 'work' (--share links your ~/.claude settings)
claude-pm login work         # claude auth login, as 'work'
claude-pm list               # accounts and their logins
claude-pm work               # start claude as 'work'
```

## Commands

| Command | What it does |
|---|---|
| `claude-pm` | Run `claude` with the account resolved for this directory. |
| `claude-pm <account> [args...]` | Run `claude` with that account. Use `--` before arguments that look like options. |
| `add <name> [--share]` | Create an account. |
| `adopt <name> <dir>` | Use an existing config directory as an account (a link; the directory is not moved). |
| `list`, `ls` | List accounts and their login; `*` marks the default and `>` the one in use here. |
| `remove`, `rm <name> [-y]` | Remove an account (see [Removing accounts](#removing-accounts)). |
| `run [name] [--] [args...]` | Run `claude` as an account. |
| `login`, `logout`, `status` `[name]` | `claude auth login`, `logout` and `status --text`. |
| `exec [name] -- <cmd> [args...]` | Run any command with an account's environment. Without a name, the account is resolved for this directory and `--` is required. With a name, `--` is optional. |
| `claude-pm /abs/path/to/claude [args...]` | Wrapper mode, for the VS Code panel (see [Editors](#editors)). |
| `use <name>` | Set the default account. |
| `pin <name>` / `unpin` | Write or remove `.claude-account` in this directory. |
| `which`, `current [name]` | Show the account, its login and where the choice comes from. |
| `env <name>` / `env --reset` | Print shell code that selects or clears the account (also drops the [inherited choice](#inherited-choice)). |
| `share <name>` | Link settings from `~/.claude` into the account. |
| `init <bash\|zsh\|fish> [--wrapper]` | Print shell completion, and optionally a `claude` function. |
| `init vscode` | Print the VS Code setting line (stdout) and the steps to use it (stderr). Writes no file. |
| `doctor` | Check the installation. |
| `update [--version X]` | Update claude-pm. |
| `uninstall [--purge] [-y]` | Remove claude-pm. |

Exit codes: 0 ok, 1 runtime error, 2 usage error. `claude-pm help` prints the full text.

`list` marks logins it cannot read: `not logged in`, `unknown`, `unreadable` or `missing directory`.

## Which account is used

Without an explicit name, the first rule that matches wins:

1. an account chosen by name in a parent claude-pm (see [Inherited choice](#inherited-choice));
2. a `.claude-account` file in this directory or any parent (searched from the logical `PWD`);
3. the `CLAUDE_PM_ACCOUNT` environment variable;
4. the default set with `claude-pm use`;
5. `main`.

An account that does not exist is an error; it never falls through to the next rule. Errors for a missing account (in `run`, the shortcut, `login`, `logout`, `status`, `exec` and wrapper mode) end with a hint to fix it, such as `create it with 'claude-pm add <name>' or run 'claude-pm unpin' in <dir>`; the hint depends on where the name came from. An invalid pin file is reported with a warning and the next rule applies. `claude-pm which` shows the result and its source.

### Inherited choice

When you name an account (`claude-pm work`, `run work`, `exec work -- ...`), claude-pm marks the processes it starts with the internal variable `CLAUDE_PM_CHOSEN`. Inside them, a later `claude-pm` call without a name keeps using that account, even in a folder pinned to another one: an account you passed explicitly wins over a pin. `exec -- <cmd>` without a name does not create the mark.

- `CLAUDE_PM_CHOSEN` is internal. Never set it by hand. It only counts when it equals `CLAUDE_PM_ACCOUNT`; otherwise it is ignored silently.
- `which`, `list` and `doctor` show the source as `chosen by name in a parent claude-pm`.
- `claude-pm env <name>` and `claude-pm env --reset` remove the mark, so the terminal follows the pin again.
- `pin` and `unpin` warn when the shell still has an inherited choice, because the new pin does not apply there.
- Long-lived processes keep the mark: a `tmux` server started from `claude-pm work` hands `work` to every pane. Run `eval "$(claude-pm env --reset)"` in a pane to release it.

## Pin, env, exec

- **Pin:** `claude-pm pin work` writes `.claude-account` with the account name. Every directory below it uses that account.
- **env:** select an account for the current shell instead of a directory.

  ```bash
  eval "$(claude-pm env work)"        # bash, zsh
  claude-pm env work | source         # fish
  eval "$(claude-pm env --reset)"     # clear the selection
  ```

  `--shell sh|fish` overrides the shell, which is otherwise detected from the parent process (fallback `sh`). `env main` removes `CLAUDE_CONFIG_DIR` and exports `CLAUDE_PM_ACCOUNT=main`.
- **exec:** `claude-pm exec work -- some-command` runs any command with that account's environment. `claude-pm exec -- some-command` uses the account resolved for the current directory.

## Share and adopt

- **share:** `claude-pm share work` (or `add work --share`) links a fixed list of items from `~/.claude` into the account: `CLAUDE.md`, `settings.json`, `keybindings.json`, `agents`, `commands`, `skills`, `output-styles`, `hooks` and `templates`. `plugins` is never shared. Items that already exist in the account are kept. `main` cannot be shared (exit 2) and neither can an adopted account (exit 1).
- **adopt:** `claude-pm adopt old ~/some/config-dir` registers an existing config directory without moving it. It refuses a directory that does not exist, `$HOME`, any directory that contains `~/.claude`, `~/.claude` itself, anything inside claude-pm's data directory, and a directory that is already adopted.

## Shell integration

```bash
# bash: ~/.bashrc
eval "$(claude-pm init bash)"

# zsh: ~/.zshrc, after compinit
command -v claude-pm >/dev/null && eval "$(claude-pm init zsh)"

# fish: ~/.config/fish/config.fish
claude-pm init fish | source
```

This completes commands, account names and options. With `--wrapper` it also defines a `claude` function that always runs `claude-pm run -- args`; inside it, `command claude` bypasses the function, so there is no recursion. An exported `claude` function (`export -f`) is ignored by claude-pm, which finds the real binary with `type -P`.

## Editors

### Neovim

```bash
claude-pm exec -- nvim              # the account resolved for this folder
alias nv='claude-pm exec -- nvim'   # suggested alias
claude-pm exec work -- nvim         # force another account
```

Each Neovim instance has one account, fixed when it opens; plugins that run `claude` inside it use that account.

### VS Code

```bash
claude-pm init vscode
```

It prints one line for the settings (`"claudeCode.claudeProcessWrapper": "/abs/path/to/claude-pm"`) and the steps on stderr. It reads and writes no VS Code file. Paste the line in the user settings (`Preferences: Open User Settings (JSON)`); on WSL, in the Remote Settings (`Preferences: Open Remote Settings (JSON)` in a window connected to WSL). Then run `Developer: Reload Window`. The Claude Code panel then runs through claude-pm (wrapper mode) and uses the account resolved for the workspace folder, the same one `claude-pm which` shows there. Run "Reload Window" again after changing a pin. The integrated terminal already follows the pin, and `/ide` connects as usual.

Notes:

- Do not set `CLAUDE_CONFIG_DIR` in `claudeCode.environmentVariables`; claude-pm sets it per account.
- Wrapper mode has [limitations from the extension](https://code.claude.com/docs/en/vs-code-settings.md): it has no access to your terminals and tabs, a conversation may start in another permission mode, and it needs Claude Code v2.1.339 or newer.
- Settings Sync copies the absolute path to your other machines. Add `claudeCode.claudeProcessWrapper` to `settingsSync.ignoredSettings`.
- `exec <name> -- code .` only forces the account when it starts a new VS Code instance. If VS Code is already open, `code .` hands the folder to it; close VS Code first or use `code --user-data-dir <dir> .`.
- Not tested: VS Code Insiders, VSCodium and Cursor. `doctor` and `uninstall` do not read them, nor `.vscode/settings.json`.
- Security: a `.claude-account` in a cloned folder you do not trust chooses which of your existing accounts the panel uses, and the panel shows no indicator. Run `claude-pm which` in the folder to check.
- If the panel does not open: run `claude-pm which` in the folder (a pin to a missing account fails with a fix hint), run `claude-pm doctor`, and read `Claude Code: Show Logs`.

`claude-pm doctor` adds one `vscode:` line per VS Code settings file that exists (`~/.config/Code/User/settings.json` and `~/.vscode-server/data/Machine/settings.json`): wrapper off, wrapper on, or a warning when the value starts with `~`, is relative, points to another file, or cannot be read. It is never a FAIL. `claude-pm uninstall` warns you to remove the setting, because the panel stops opening without claude-pm.

Rollback: before `claude-pm update --version 1.0.0`, remove the `claudeCode.claudeProcessWrapper` line; version 1.0.0 does not know wrapper mode and the panel would stop opening. Results of manual checks with multi-root workspaces, windows without a folder and an already running WSL server are not available yet.

## Removing accounts

`claude-pm remove <name>` (`-y` or `--yes`, before or after the name) deletes the account directory. It asks `Delete account ... ? [y/N]` first; only `y` or `Y` confirms, anything else or end of input cancels with exit 0. Before deleting, it runs `claude auth logout` for that account as a child process; if the logout fails or `claude` is not in `PATH`, it warns and continues. An adopted account has no prompt and no logout: only the link is removed and the adopted directory is kept. If the account was the default, the default is cleared with a warning (it becomes `main`). `main` cannot be removed (exit 2).

## Warnings

Before launching `claude`, claude-pm warns on stderr when:

- `CLAUDE_CONFIG_DIR` is set outside claude-pm (it is ignored and the resolved account is used);
- a credential or provider variable is set (`CLAUDE_CODE_OAUTH_TOKEN`, `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_API_KEY`, `ANTHROPIC_PROFILE`, `CLAUDE_CODE_USE_BEDROCK`, `CLAUDE_CODE_USE_VERTEX`, `CLAUDE_CODE_USE_FOUNDRY`), because it takes precedence over the account login.

Warnings name the variable, never its value (`doctor` reports the same). When stderr is a terminal, a `[claude-pm] account: <name>` banner is printed before `claude` starts. `claude` is found with `type -P`, so shell functions and aliases are never used.

## Update and uninstall

- `claude-pm update [--version X|vX]` downloads the release asset and its checksum from GitHub releases, verifies it with `sha256sum` and replaces the running file. It needs `curl` or `wget`. It refuses when the executable is a symlink, and prints `already up to date` when there is nothing to do.
- `claude-pm uninstall [--purge] [-y]` removes the executable and keeps your accounts and config. `--purge` asks `Log out of N accounts and delete <config> and <data>? [y/N]` (only `y` or `Y` confirms; `-y` skips the question and is only valid with `--purge`), logs out the accounts claude-pm created (not adopted ones), then removes claude-pm's config and data directories. Symlinks are removed without touching their targets. `~/.claude`, `~/.claude.json` and adopted directories are never touched. Remove the shell rc lines yourself; uninstall reminds you.

## Configuration and data

Config (`default=<name>`, `#` comments) lives in `$XDG_CONFIG_HOME/claude-pm/config` (default `~/.config`). Accounts live in `$XDG_DATA_HOME/claude-pm/accounts` (default `~/.local/share`). Empty or relative XDG values are ignored. A config file that is a symlink is edited in place.

## How it works

Claude Code reads its settings and login from the directory in [`CLAUDE_CONFIG_DIR`](https://code.claude.com/docs/en/settings). On Linux the login is `.credentials.json` inside it and the account data is in its `.claude.json`. `claude-pm` sets that variable per account and runs `claude`; `claude auth login|logout|status` are the official [CLI commands](https://code.claude.com/docs/en/cli-reference). It never copies credentials, and it warns about credential variables without printing their values.

## Limitations

- Credential environment variables (such as `ANTHROPIC_API_KEY` or auth tokens) and third-party provider settings take precedence over the account login in Claude Code; claude-pm warns when it sees them.
- Console keyless usage and `ant` profiles are not separated per account.
- Linux and WSL only.
- A valid `.claude-account` in a cloned repository selects which of your accounts runs there, including in the VS Code panel when wrapper mode is on. There is no trust step: read the file before running `claude-pm` or opening the panel in a repository you do not control.
- A `.claude-account` that is a symlink is ignored with a warning, and `pin` refuses to write over one.
- `adopt` refuses `$HOME` and directories that contain `~/.claude`.
- Use only accounts that are yours.

## Migrating from the old version

Run `claude-pm doctor`. If it finds data in `~/.claude-pm/accounts`, it prints one `claude-pm adopt <name> ~/.claude-pm/accounts/<name>` line per account; run them. `doctor` only reads: it creates and changes nothing, and exits 1 only when a check fails.

## Development

```bash
bash test/run.sh
shellcheck -S warning bin/claude-pm install.sh test/run.sh test/lib.sh test/cases/*.sh
```

To run the suite under bash 3.2, as the `test-bash-3.2` CI job does:

```bash
docker build -t claude-pm-test:bash-3.2 -f test/docker/bash-3.2.Dockerfile test/docker
docker run --rm --network none -v "$PWD:/src:ro" claude-pm-test:bash-3.2
```

CI (`.github/workflows/ci.yml`) runs `lint`, `test` and `test-bash-3.2` on every push and pull request. Pushing a tag `vX.Y.Z` runs `release`: the tag must equal `VERSION` in `bin/claude-pm`, and this README must contain the `install.sh` URL of that tag. It then publishes `claude-pm` and `claude-pm.sha256` as a release. When bumping the version, update the install URLs in this file.

## License

[MIT](LICENSE)

# Implementation log - editor-integration

<!-- Written by /implement only, append-only. One "Run" section per /implement run and one block per task, filled from the agents' YAML reports. The stack agents read this file before coding and follow the decisions recorded here; never re-decide something already logged without a scope request. -->

## Run 2026-12-16

### Task 1 - Dica de correção nos erros de conta inexistente (done)

- **Files:** `bin/claude-pm`, `test/cases/hints.sh` (nova área, 11 casos), `test/cases/launch.sh`
- **Decisions:**
  - `missing_hint <cli|wrapper>` monta a dica; para nome reservado (ex. `list`) omite o `claude-pm add` e deixa só a alternativa.
  - `resolve_for_launch <nome> <cli|wrapper>` sai com 2 para nome inválido e 1 para conta inexistente, com a dica. `cmd_run`, `auth_cmd` e `cmd_exec` passam por ele.
  - `resolve_for_launch` monta `RES_NAME`, `RES_SOURCE=argument`, `RES_ORIGIN` e `RES_ERROR` sozinho e não chama mais `resolve_named`; `resolve_named` e `require_account` continuam para `which`, `use`, `pin`, `env`, `share` e `remove`.
  - `cmd_exec` ainda passa um nome para `resolve_for_launch`; a Task 3 muda a leitura dos argumentos.
  - `missing_hint` ainda não tem o ramo `inherited` (Task 2); origem desconhecida cai no padrão `see the accounts with 'claude-pm list'`.
  - O contexto `wrapper` está implementado, mas só é testado na Task 4.
  - `test/lib.sh` não tem `assert_err_lacks`; o teste do `doctor` confere o stderr com `case`.
- **Assumptions:** none
- **Approved scope:** none
- **Migrations / env vars:** none
- **Docs pending:** none

### Task 2 - Escolha explícita herdada (done)

- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/inherit.sh` (nova área, 14 casos), `test/cases/env.sh`, `test/cases/hints.sh`
- **Decisions:**
  - `inherited_choice` remove espaços das duas variáveis e define `INHERITED` só quando `CLAUDE_PM_CHOSEN` não é vazia, é igual a `CLAUDE_PM_ACCOUNT` e casa com `NAME_RE`; qualquer outro caso é ignorado em silêncio.
  - `RES_ORIGIN` da origem `inherited` é o literal `CLAUDE_PM_CHOSEN`.
  - Texto do erro herdado: `account 'n' chosen by name in a parent claude-pm does not exist` (sem "from").
  - `warn_inherited <tail>` é o helper comum dos avisos de `pin`/`unpin` e chama `inherited_choice` ele mesmo; o aviso só sai depois de gravar com sucesso.
  - `prepare_launch` recebe a origem como segundo argumento opcional (vazio remove a marcação); `cmd_run`, `auth_cmd` e `cmd_exec` passam `"$RES_NAME" "$RES_SOURCE"`. A Task 3 mantém isso no `cmd_exec`.
  - `logout_account` remove a marcação; todas as saídas do `env` (sh e fish, conta, `main`, `--reset`) a removem.
  - O mock do `claude` grava `CLAUDE_PM_CHOSEN` num `MOCK_CHOSEN_LOG` separado, uma linha por chamada, lido por `assert_claude_chosen`; `MOCK_LOG` e stdout não mudam.
- **Assumptions:** none
- **Approved scope:** none
- **Migrations / env vars:** `CLAUDE_PM_CHOSEN` (interna, definida pelo claude-pm)
- **Docs pending:** README: `CLAUDE_PM_CHOSEN` é interna (não definir à mão); comportamento da escolha herdada e sua origem em `which`/`list`/`doctor`; `env <nome>` e `env --reset` a removem; aviso de `pin`/`unpin` dentro da árvore. Texto do `--help` sobre a ordem de resolução fica para a Task 8.
- **Manual checks:** fish: `claude-pm env work | source` sem nada no stderr com `CLAUDE_PM_CHOSEN` ausente (testes de fish pulados localmente); shell aninhado: `claude-pm exec work -- bash`, `cd` numa pasta com pin para outra conta, `claude-pm which` mostra `work` com origem herdada.

### Task 3 - `exec` sem nome (done)

- **Files:** `bin/claude-pm`, `test/cases/launch.sh`, `test/cases/hints.sh`, `test/cases/inherit.sh`, `test/cases/platform.sh`
- **Decisions:**
  - `cmd_exec` lê os argumentos como na seção 4 da spec; sem nome, `resolve_for_launch ""` segue a ordem de resolução e mostra a dica de cada origem (contexto `cli`, como o `run`). `prepare_launch` recebe `RES_SOURCE`, então `exec --` não cria a marcação herdada (e limpa uma marcação velha).
  - `exec work` (sem comando) e `exec --` (sem comando) continuam saindo com 2.
  - Linha de uso: `usage: claude-pm exec <name> [--] <command> [args...] | exec -- <command> [args...]`. O `--help` fica para a Task 8.
- **Assumptions:** none
- **Approved scope:** none
- **Migrations / env vars:** none
- **Docs pending:** README e `--help` (Task 8): forma `exec -- <cmd>`.

### Task 4 - Modo wrapper (done)

- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/wrapper.sh` (nova área, 15 casos), `test/cases/platform.sh`
- **Decisions:**
  - Novo `launch_exec` (banner só quando o stderr é um terminal, depois `exec`), extraído de `launch_claude`.
  - `cmd_wrapper` confere `[ -f ] && [ -x ]` primeiro e falha com `not an executable: <bin sem caracteres de controle>` (exit 1); depois `resolve_for_launch "" wrapper`, `prepare_launch "$RES_NAME" "$RES_SOURCE"` e `launch_exec "$bin" "$@"`. Nunca escreve no stdout; os argumentos passam intocados, inclusive `--`. Caminho relativo não é modo wrapper.
  - O ramo `/*)` do `main` fica antes do `-*)`, então roda depois de `check_platform`, `set_self`, da checagem de `HOME`, `setup_colors` e `init_paths`.
  - Harness: `make_ext_bin` (define `EXT_BIN` e `EXT_LOG`), `assert_ext_called_with`, `assert_ext_not_called`, `assert_ext_field`.
  - O loop de plataforma marca a linha do wrapper como `@WRAPPER@ <args>` e expande para `$SANDBOX_BIN/sh` (heredoc com aspas não expande, e a divisão de palavras quebraria caminho com espaço). `init vscode` já está no loop: `check_platform` recusa antes, então passa antes da Task 5.
  - O PATH do sandbox não tem `rmdir`; os testes usam `rm -rf` para quebrar um diretório adotado.
- **Assumptions:** none
- **Approved scope:** none
- **Migrations / env vars:** none
- **Docs pending:** README: modo wrapper (`claude-pm /caminho/absoluto/claude [args]`) e o uso no VS Code; resolve sem nome (escolha herdada, pin, `CLAUDE_PM_ACCOUNT`, default, main); nunca escreve no stdout; argumentos intocados; caminho relativo não é modo wrapper. `--help` fica para a Task 8.
- **Manual checks:** VS Code com `anthropic.claude-code` e `claudeCode.claudeProcessWrapper` apontando para o `claude-pm`: numa pasta com pin, o painel usa a conta do pin; com pin para conta inexistente, o erro mostra a dica de origem (regra 49).

### Task 5 - `init vscode` (done)

- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/vscode.sh` (nova área, 14 casos), `test/cases/init.sh`, `test/cases/doctor.sh`
- **Decisions:**
  - Novo bloco `--- VS Code ---` em `bin/claude-pm`: `is_wsl`, `self_clean`, `json_quote`, `vscode_steps`, `init_vscode`. O `doctor` usa `self_clean` na primeira linha e `is_wsl`.
  - `cmd_init`: se algum argumento é `vscode`, ele tem de ser o único; senão exit 2 com `usage: claude-pm init <bash|zsh|fish> [--wrapper] | init vscode`.
  - `self_clean` devolve `SELF` sem mudança, a não ser que tenha `/./`, `/../`, `//` ou `/.`/`/..` no fim; aí resolve só a pasta com `CDPATH='' cd -P` e mantém o nome do arquivo. Se o `cd` falhar, devolve `SELF`.
  - stdout do `init vscode` é exatamente uma linha: `"claudeCode.claudeProcessWrapper": <json_quote do caminho>`. Os passos vão sempre para o stderr (`vscode_steps`), com o passo 1 de WSL quando `is_wsl`. Não lê nem grava arquivo do VS Code.
  - Caminho com caracteres de controle: exit 1 com a mensagem da spec, sem os caracteres de controle no caminho impresso.
  - `vscode` não é nome reservado: `add vscode` funciona (testado).
  - `test/lib.sh`: `T_PYTHON3` opcional (mesmo `find_tool` do `T_SCRIPT`, sem abortar quando falta), lido só em `vscode.sh`; os testes decodificam o caminho em bash e também com `json.load` quando há python3.
- **Assumptions:** none
- **Approved scope:** none
- **Migrations / env vars:** none
- **Docs pending:** README: `claude-pm init vscode` (linha no stdout, passos no stderr, variante WSL, limitação conhecida, nenhum arquivo gravado). `--help`, autocompletar e texto de uso ficam para a Task 8.
- **Manual checks:** colar a linha impressa nas configurações de usuário do VS Code, recarregar a janela e confirmar que o painel do Claude Code abre.

### Task 7 - Passos do VS Code no `install.sh` (done)

- **Files:** `install.sh`, `test/cases/install.sh` (8 casos novos e o helper `inst_fake_old`)
- **Decisions:**
  - Novo `show_vscode_hint <dest>` (seção 11 da spec), chamado logo depois de `show_init_hint` no `main`; o retorno antecipado de "already installed" o pula.
  - Roda `"$dest" init vscode` com `</dev/null`, junta stdout e stderr e não mostra nada se o executável falhar (ex. release 1.0.0 sem `init vscode`); o código de saída não muda.
  - A linha `Installed ... to <dir>` da v1 continua mostrando `CLAUDE_PM_BIN_DIR` como foi passado, `..` incluído; só a linha `"claudeCode...` sai limpa.
- **Assumptions:** none
- **Approved scope:** none
- **Migrations / env vars:** none
- **Docs pending:** README, seção de instalação: o instalador mostra a linha e os passos do VS Code (vindos de `claude-pm init vscode`) depois da dica do `init`, e não mostra quando a mesma versão já está instalada.
- **Manual checks:** rodar o `install.sh` contra uma release real e confirmar a linha e os passos do VS Code depois da dica do `init`.

### Task 6 - Linha `vscode` do `doctor` e aviso do `uninstall` (done)

- **Files:** `bin/claude-pm`, `test/cases/vscode.sh` (20 casos novos), `test/cases/doctor.sh`
- **Decisions:**
  - Novos `vscode_files`, `json_unquote`, `vscode_read` e `doc_vscode` no bloco VS Code. `cmd_doctor` chama `doc_vscode` depois de "account used here".
  - `vscode_read` define `VSC_STATE` e `VSC_VALUE`; o valor perde caracteres de controle e é decodificado por `json_unquote`, que trata só `\\`, `\"` e `\/` (outros escapes ficam como estão).
  - "Aponta para este claude-pm" (`here`): valor igual a `self_clean` ou `-ef` a `SELF`. Na linha `other` do `doctor`, o valor e o caminho deste claude-pm saem crus, sem `tilde`; só caminhos de arquivo usam `tilde`. O sufixo `(not found)` só aparece com `! -e` no valor.
  - `cmd_uninstall` guarda os arquivos `here` em `VSC_HERE` antes de qualquer pergunta ou remoção; `uninstall_vscode_warn` avisa via `warn` (`claude-pm: warning: the Claude Code panel in VS Code will not open until you remove "claudeCode.claudeProcessWrapper" from ~/<caminho>`), depois do lembrete do rc, só nos caminhos não cancelados, sem mudar o código de saída. Um `--purge` cancelado retorna antes do aviso.
  - O PATH do sandbox não tem `dirname`; `vsc_settings` usa `${1%/*}`. Os casos `unreadable` usam `chmod 000` e `need_non_root`.
- **Assumptions:** none
- **Approved scope:** none
- **Migrations / env vars:** none
- **Docs pending:** README: linha `vscode:` do `doctor` (estados off, on, tilde, relative, other, unreadable; nunca FAIL; só para arquivos que existem) e o aviso do `uninstall`.
- **Manual checks:** `claude-pm doctor` com o `settings.json` real do VS Code (`wrapper on` com caminho absoluto; aviso quando trocado para `~/.local/bin/claude-pm`); `claude-pm uninstall` de uma instalação apontada pelo `settings.json`, conferindo o texto do aviso.

### Task 8 - Ajuda, autocompletar e versão 1.1.0 (done)

- **Files:** `bin/claude-pm`, `test/cases/cli.sh`, `test/cases/init.sh`, `test/cases/update.sh`
- **Decisions:**
  - Ajuda conforme a seção 12 da spec: linhas `exec [name] -- <cmd>` e `/path/to/claude [args...]`, `init <bash|zsh|fish|vscode> [--wrapper]`, ordem de resolução com cinco regras, linha `env <name>` / `env --reset` e o exemplo `claude-pm exec -- nvim`.
  - `vscode` depois de `init` nos autocompletares de bash, zsh e fish. `VERSION` é `1.1.0`.
  - `test/cases/update.sh`: releases falsas "mais novas" em `9.1.0`; as asserções "updated: ... ->" usam `$(repo_version)`, sem `1.0.0` fixo.
- **Assumptions:** none
- **Approved scope:** none
- **Migrations / env vars:** none
- **Docs pending:** README: mudanças do `--help` (exec sem nome, modo wrapper, `init vscode`, ordem de resolução, `env` removendo a escolha herdada) e o one-liner da `v1.1.0` (exigido pelo job `release`).

### Correções da revisão (done)

- **Files:** `bin/claude-pm`, `test/cases/vscode.sh`, `test/cases/env.sh`, `test/cases/hints.sh`
- **Decisions:**
  - `cmd_uninstall` inicia `VSC_HERE` vazio antes do loop de `vscode_files` (uma variável herdada não gera aviso falso).
  - Com `SELF` symlink, o aviso do `uninstall` só vale para valor igual a `SELF` ou `self_clean` (o caminho que será removido); o `doctor` continua com `-ef`.
  - Quebra de linha com `$'\n'`, como em `WARN_LINES`.
  - Fish: toda linha `set -e` das saídas do `env` (conta, `main`, `--reset`) termina com ` 2>/dev/null; or true`, para o `| source` terminar com status 0 e sem stderr. O exemplo de fish no README não deve mostrar as linhas antigas.
  - `res_source_text` e `missing_hint` (caso pin) removem caracteres de controle do caminho antes de imprimir (achado de segurança baixo: injeção de escape por nome de pasta de repositório clonado).
- **Assumptions:** none
- **Approved scope:** none
- **Migrations / env vars:** none
- **Docs pending:** README: pins em pastas não confiáveis escolhem a conta do painel do VS Code sem indicador visível (achado de segurança baixo, sem mudança de código); `claude-pm which` na pasta como verificação. Tabela da seção 11 da spec (linhas do fish no `env`) deve refletir o fallback.
- **Manual checks:** no fish, `claude-pm env work | source; and echo ok` imprime `ok` sem stderr, com `CLAUDE_PM_CHOSEN` ausente.

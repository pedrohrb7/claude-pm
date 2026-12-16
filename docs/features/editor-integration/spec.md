# Integração com editores (Neovim e VS Code) - especificação técnica

- **Date:** 2026-12-16
- **Status:** Implemented
- **Plan:** [plan.md](plan.md)
- **Implementation log:** [log.md](log.md)

## Summary

Esta spec implementa o [plano](plan.md) da versão 1.1.0. Os números entre parênteses ("regra 40") se referem a ele; "regra 25 da v1" se refere ao [plano da v1](../claude-pm-v1/plan.md). Tudo muda em dois scripts e na suíte de testes:

- `bin/claude-pm`:
  - escolha explícita herdada, pela variável nova `CLAUDE_PM_CHOSEN`;
  - dica de correção em todo erro de conta inexistente dos comandos que iniciam processos;
  - `exec -- <cmd>` sem nome;
  - modo wrapper (`claude-pm /caminho/absoluto [args]`);
  - `init vscode`, a linha `vscode` do `doctor` e o aviso do `uninstall`;
  - ajuda, autocompletar e `VERSION="1.1.0"`.
- `install.sh`: no fim de uma instalação, os passos do VS Code, gerados pelo próprio executável instalado (`claude-pm init vscode`).
- `test/lib.sh` e `test/cases/*.sh`: mock do `claude` com a escolha herdada, binário falso da extensão, áreas novas `hints`, `inherit`, `wrapper` e `vscode`, e os ajustes das áreas da v1 cujas regras mudaram.

Sem mudança no CI (`.github/workflows/ci.yml`), na imagem do bash 3.2 e no `CLAUDE.md` da raiz: as áreas novas entram sozinhas no `bash test/run.sh` e no glob `test/cases/*.sh` do `shellcheck`. Todas as tasks usam `Stack: shell`.

## Background

- **Regras:** o plano, regras 1 a 51, aprovado em 2026-12-16. As regras 39, 43, 44 e 47, marcadas "a confirmar" no rascunho, foram aprovadas pelo usuário junto com o plano e valem como decididas.
- **Código da v1 que esta spec estende** (`bin/claude-pm`, seções da spec da v1):
  - `resolve_account` (pin > `CLAUDE_PM_ACCOUNT` > `default` > `main`), `res_check`, `res_source_text` e `RES_NAME`/`RES_SOURCE`/`RES_ORIGIN`/`RES_ERROR`;
  - `resolve_named`/`require_account` (inválido 2, inexistente 1 com `account 'x' does not exist (see: claude-pm list)`);
  - `resolve_for_launch` e `prepare_launch`, que hoje exporta `CLAUDE_PM_ACCOUNT` em todo lançamento, inclusive quando a conta veio do pin; por isso um processo filho não sabe se a conta foi escolhida por nome;
  - `cmd_exec` (nome obrigatório), `cmd_env`, `cmd_pin`/`cmd_unpin`, `cmd_which`, `cmd_list`, `cmd_doctor` (com o WSL detectado por `WSL_DISTRO_NAME` ou `/proc/version`), `cmd_uninstall` (`uninstall_self`), `cmd_init` e os geradores do autocompletar;
  - `set_self`: `SELF` vem de `$0`, absoluto, nunca canonicalizado;
  - as regras de portabilidade (bash 3.2, só as ferramentas da lista fechada, nada fora de funções) e as armadilhas do `set -euo pipefail` da seção 2 da spec da v1 continuam obrigatórias. Nenhuma ferramenta externa nova entra no CLI.
- **Harness da v1** (`test/lib.sh`): sandbox de `PATH`, mock `claude` que imprime `CONFIG=... ACCOUNT=... ARGS=[..]` e grava em `MOCK_LOG`, `cli`, `cli_copy`, `installer`, `run_tty`, `snapshot_tree`/`assert_tree_unchanged`, `CLAUDE_PM_TEST_STRICT`. O `reset_env` já remove toda `CLAUDE_PM_*` (menos `CLAUDE_PM_TEST_*`), o que cobre a variável nova.
- **Fatos da extensão** ([VS Code extension settings - Startup settings](https://code.claude.com/docs/en/vs-code-settings#startup-settings), consultado em 2026-12-16):
  - `claudeProcessWrapper` é o "executable used to launch the Claude process"; "the bundled binary path is passed as the first argument when present";
  - com o wrapper, "conversations can start in a different permission mode, and terminal and tab access is unavailable"; um wrapper que é o próprio `claude` precisa ser v2.1.339 ou mais novo;
  - a extensão não expande `~` (dito para `CLAUDE_CONFIG_DIR` em `environmentVariables`; o spike do plano confirmou o mesmo para o wrapper);
  - "If you start VS Code with `CLAUDE_CONFIG_DIR` in its environment, the lock file is written to `$CLAUDE_CONFIG_DIR/ide/`". Uma instância aberta por `claude-pm exec work -- code .` grava o lock na pasta de `work`, e o `claude` do terminal integrado dessa instância também usa `work` (escolha herdada), então o `/ide` continua conectando.
- **Spike do plano (2026-12-16):** a extensão inicia o wrapper com a pasta do workspace como pasta de trabalho, primeiro argumento = binário embutido, várias chamadas por abertura do painel (sessão principal e auxiliares), `CLAUDE_CONFIG_DIR` vazio.
- **Comando de configurações remotas:** a doc do VS Code descreve "Preferences: Open Remote Settings" numa janela conectada ao WSL ([Developing in WSL](https://code.visualstudio.com/docs/remote/wsl)). A variante "(JSON)" não aparece na doc; o texto do passo usa "Preferences: Open Remote Settings (JSON)", e a verificação manual confere o rótulo exato.

## Design

### 1. Arquivos alterados

| Caminho | Mudança | Task |
|---|---|---|
| `bin/claude-pm` | seções 2 a 12 abaixo | 1 a 6, 8 |
| `install.sh` | passos do VS Code no fim (seção 11) | 7 |
| `test/lib.sh` | `MOCK_CHOSEN_LOG` e `assert_claude_chosen`, `make_ext_bin`, `T_PYTHON3` opcional (seção 13) | 2, 4, 5 |
| `test/cases/hints.sh` | novo: regras 50 e 51 | 1, 2, 3 |
| `test/cases/inherit.sh` | novo: regras 39 a 48 | 2, 3 |
| `test/cases/wrapper.sh` | novo: regras 8 a 17 | 4 |
| `test/cases/vscode.sh` | novo: regras 18 a 22, 26 a 34, 37 | 5, 6 |
| `test/cases/launch.sh`, `env.sh`, `cli.sh`, `init.sh`, `update.sh`, `doctor.sh`, `platform.sh`, `install.sh` | casos novos e expectativas das regras alteradas (Testing) | por task |

### 2. Escolha explícita herdada (regras 39 a 48)

**Mecanismo: a variável `CLAUDE_PM_CHOSEN`.**

| Variável | Quem define | Valor | Significado |
|---|---|---|---|
| `CLAUDE_PM_ACCOUNT` | `prepare_launch` (todo lançamento), `env`, o usuário | nome | a conta do processo (v1, sem mudança) |
| `CLAUDE_PM_CHOSEN` | só `prepare_launch`, quando a conta veio de um nome explícito ou da própria escolha herdada | nome | "esta conta foi escolhida por nome num `claude-pm` pai" |

A escolha herdada está **ativa** quando, depois do trim das duas variáveis (`trim`, o mesmo do `config`):

1. `CLAUDE_PM_CHOSEN` não está vazia;
2. `CLAUDE_PM_CHOSEN` é igual a `CLAUDE_PM_ACCOUNT`;
3. o valor casa com `NAME_RE`.

Qualquer outro caso é ignorado em silêncio, sem aviso: a variável que não bate é exatamente o descarte da regra 43 (o usuário trocou ou apagou `CLAUDE_PM_ACCOUNT`). Um valor inválido nas duas cai no aviso de `CLAUDE_PM_ACCOUNT` inválida do passo 3 (regra 24 da v1).

Por que o nome na marcação, e não um booleano: com `CLAUDE_PM_CHOSEN=1`, um `export CLAUDE_PM_ACCOUNT=personal` feito à mão dentro de uma árvore de `work` seria lido como escolha herdada de `personal`, e a regra 43 não teria como ser cumprida. Guardar o nome e exigir igualdade detecta a troca e a remoção sem estado, sem arquivos e sem processos externos (regras 13 e 17), e sobrevive a qualquer árvore de processos que herde o ambiente (Neovim, `:terminal`, `code`, `tmux`). Outras opções estão em [Alternatives considered](#alternatives-considered).

**`inherited_choice`** (seção 7, nova): grava `INHERITED` com o nome ativo, ou vazio. Não imprime nada e sempre retorna 0.

**`resolve_account`** ganha um passo antes do pin (regra 40):

| Passo | Origem | `RES_SOURCE` | `RES_ORIGIN` |
|---|---|---|---|
| 1 | escolha herdada (`inherited_choice`) | `inherited` | `CLAUDE_PM_CHOSEN` |
| 2 | `.claude-account` | `pin` | caminho do arquivo |
| 3 | `CLAUDE_PM_ACCOUNT` | `env` | `CLAUDE_PM_ACCOUNT` |
| 4 | `default` do `config` | `config` | `<config>:<linha>` |
| 5 | `main` | `fallback` | vazio |

No passo 1 o pin não é lido (nenhum aviso de pin inválido) e `res_check` roda como nos outros passos. Conta herdada inexistente grava `RES_ERROR` e nunca cai para o pin (regra 45).

**Textos da origem:**

| `RES_SOURCE` | `res_source_text` | `RES_ERROR` |
|---|---|---|
| `inherited` | `chosen by name in a parent claude-pm` | `account '<n>' chosen by name in a parent claude-pm does not exist` |
| os outros | como na v1 | `account '<n>' from <texto> does not exist` (v1, sem mudança) |

Com isso, sem código próprio (regra 46):

- `which`: `source:    chosen by name in a parent claude-pm`;
- rodapé do `list`: `> used here: work (chosen by name in a parent claude-pm)`;
- `doctor`: `[ok]    account used here: work (source: chosen by name in a parent claude-pm)`.

**`prepare_launch <nome> <origem>`** (a origem é o `RES_SOURCE` da resolução que acabou de rodar). Todos os chamadores passam `"$RES_NAME" "$RES_SOURCE"`:

1. adotada quebrada sai com 1 (v1);
2. `warn_env` (regras 27 e 49 da v1), antes de mexer nas variáveis, como hoje;
3. `export CLAUDE_PM_ACCOUNT=<n>`;
4. origem `argument` ou `inherited`: `export CLAUDE_PM_CHOSEN=<n>`. Qualquer outra: `unset CLAUDE_PM_CHOSEN` (regra 41). O `unset` também limpa uma marcação velha que não batia mais, para que ela não volte a valer quando `CLAUDE_PM_ACCOUNT` for regravada com o mesmo nome;
5. `CLAUDE_CONFIG_DIR` como na v1.

| Comando | Origem possível | Filhos recebem `CLAUDE_PM_CHOSEN` |
|---|---|---|
| `run <n>`, atalho `claude-pm <n>`, `login`/`logout`/`status <n>`, `exec <n> -- cmd` | `argument` | sim, `<n>` (regra 39) |
| `run`, `claude-pm` sem argumentos ou com opção, `login`/`logout`/`status` sem nome, `exec -- cmd`, modo wrapper | `inherited` | sim, o mesmo nome (regra 41, última frase) |
| os mesmos | `pin`, `env`, `config`, `fallback` | não (`unset`) |

Um nome explícito ganha da escolha herdada porque `resolve_for_launch` com nome nem chama `resolve_account` (regra 42).

**`logout_account`** (usado por `remove` e `uninstall --purge`): o subshell que roda `claude auth logout` também faz `unset CLAUDE_PM_CHOSEN`, para manter a invariante "todo processo iniciado pelo `claude-pm` tem `CLAUDE_PM_CHOSEN` igual a `CLAUDE_PM_ACCOUNT` por decisão explícita, ou não tem a variável".

**`env`** (regra 44): toda saída remove a marcação. O `env` nunca a cria.

| Caso | `sh` | `fish` |
|---|---|---|
| conta | `export CLAUDE_CONFIG_DIR='<dir>'`, `export CLAUDE_PM_ACCOUNT='<n>'`, `unset CLAUDE_PM_CHOSEN` | `set -gx CLAUDE_CONFIG_DIR '<dir>'`, `set -gx CLAUDE_PM_ACCOUNT '<n>'`, `set -e CLAUDE_PM_CHOSEN 2>/dev/null; or true` |
| `main` | `unset CLAUDE_CONFIG_DIR`, `export CLAUDE_PM_ACCOUNT='main'`, `unset CLAUDE_PM_CHOSEN` | `set -e CLAUDE_CONFIG_DIR 2>/dev/null; or true`, `set -gx CLAUDE_PM_ACCOUNT 'main'`, `set -e CLAUDE_PM_CHOSEN 2>/dev/null; or true` |
| `--reset` | `unset CLAUDE_CONFIG_DIR CLAUDE_PM_ACCOUNT CLAUDE_PM_CHOSEN` | `set -e CLAUDE_CONFIG_DIR 2>/dev/null; or true`, `set -e CLAUDE_PM_ACCOUNT 2>/dev/null; or true`, `set -e CLAUDE_PM_CHOSEN 2>/dev/null; or true` |

Uma linha por item, nesta ordem. No fish, toda linha `set -e` termina com `2>/dev/null; or true`.

**Decisão de revisão (2026-12-16):** a contingência prevista aqui na versão aprovada ("se o teste real mostrar ruído no stderr") foi aplicada a todas as linhas `set -e` do fish, nas três saídas (conta, `main` e `--reset`), inclusive `set -e CLAUDE_PM_CHOSEN`. O fish devolve status diferente de 0 ao apagar uma variável que não existe; com o sufixo, `claude-pm env work | source` termina com status 0 e sem nada no stderr. As linhas `set -gx` não mudam e as saídas `sh` também não.

**`pin` e `unpin`** (regra 47): depois do sucesso (a linha `Pinned ...` ou `Removed ...` no stdout), quando `inherited_choice` está ativa, um aviso no stderr. O código de saída não muda, e um `unpin` que sai com 1 (sem arquivo) não avisa.

| Comando | Aviso |
|---|---|
| `pin` | `claude-pm: warning: this terminal keeps using account '<n>' (chosen by name in a parent claude-pm); the pin applies outside it` |
| `unpin` | `claude-pm: warning: this terminal keeps using account '<n>' (chosen by name in a parent claude-pm); removing the pin applies outside it` |

O aviso aparece mesmo quando o pin gravado é a própria conta herdada: a regra é simples, e a mensagem continua verdadeira.

**Variáveis reconhecidas (regra 6 da v1):** a lista do CLI ganha `CLAUDE_PM_CHOSEN`, interna. O README documenta que ela é definida pelo `claude-pm` e que o usuário não deve defini-la à mão.

### 3. Dica de correção (regras 50 e 51)

Vale só nos caminhos que iniciam processos: `run` e atalho, `login`, `logout`, `status`, `exec` (com e sem nome) e o modo wrapper. `use`, `pin`, `env`, `share`, `remove`, `which`, `list` e `doctor` mantêm as mensagens da v1.

**`resolve_for_launch <nome> <contexto>`**, com contexto `cli` ou `wrapper`, é o único ponto que sai por conta inexistente:

- com nome: `is_valid_name` (inválido: 2, mensagem da v1), `main` passa, `account_kind` `none` ou `other` sai com 1 e a mensagem com a dica abaixo. Grava `RES_*` como `resolve_named`;
- sem nome: `resolve_account`; com `RES_ERROR`, sai com 1: `"$RES_ERROR; $(missing_hint <contexto>)"`.

**`missing_hint <contexto>`** lê `RES_NAME`, `RES_SOURCE` e `RES_ORIGIN` e imprime o texto depois de `; `:

| Origem | Mensagem completa no stderr (código 1) |
|---|---|
| `argument` | `claude-pm: error: account 'w' does not exist; create it with 'claude-pm add w' or see the accounts with 'claude-pm list'` |
| `inherited` | `claude-pm: error: account 'w' chosen by name in a parent claude-pm does not exist; create it with 'claude-pm add w' or start the program again without that name` |
| `pin` | `claude-pm: error: account 'w' from pin /p/.claude-account does not exist; create it with 'claude-pm add w' or run 'claude-pm unpin' in /p` |
| `env`, contexto `cli` | `claude-pm: error: account 'w' from CLAUDE_PM_ACCOUNT does not exist; create it with 'claude-pm add w' or unset CLAUDE_PM_ACCOUNT` |
| `env`, contexto `wrapper` | `claude-pm: error: account 'w' from CLAUDE_PM_ACCOUNT does not exist; create it with 'claude-pm add w' or remove CLAUDE_PM_ACCOUNT from the environment VS Code was started with` |
| `config` | `claude-pm: error: account 'w' from config /c/config line 2 does not exist; create it with 'claude-pm add w' or choose another default with 'claude-pm use <name>'` |

- A pasta do pin é `${RES_ORIGIN%/*}`, ou `/` quando o pin está na raiz. Caminhos completos, sem `~`, como no `RES_ERROR` da v1. Os caracteres de controle do caminho saem, como em `res_source_text` (seção 14).
- Nome reservado (`is_reserved`, por exemplo um pin com `list`): `claude-pm add` falharia, então o trecho `create it with 'claude-pm add <n>' or ` sai e fica só a alternativa, com a primeira letra minúscula: `...does not exist; run 'claude-pm unpin' in /p`.
- Os códigos não mudam (regra 51): inexistente 1, inválido 2. O atalho `claude-pm wrok` continua com 2 e a mensagem da regra 21 da v1, porque o dispatch só chama `cmd_run` quando a conta existe.

### 4. `exec` sem nome (regras 1 a 7)

`cmd_exec`, nesta ordem:

| Primeiro argumento | Ação |
|---|---|
| ausente | 2, uso |
| `--` | sem nome; `shift`; o próximo é o comando |
| começa com `-` | 2, uso |
| qualquer outro | nome; `shift`; um `--` logo depois é removido uma vez (v1) |

1. Sem comando depois disso: 2, uso. A linha de uso passa a ser `usage: claude-pm exec <name> [--] <command> [args...] | exec -- <command> [args...]`.
2. `resolve_for_launch "$name" cli` (seção 3): com nome é `argument`; sem nome é a ordem da seção 2.
3. Comando como na v1: com `/`, `-f` e `-x`; sem `/`, `type -P`. Ausente: 1, `command not found: <cmd>`.
4. `prepare_launch "$RES_NAME" "$RES_SOURCE"` e `exec "$path" "$@"`, sem banner (v1).

A resolução acontece uma vez, aqui (regra 1). `claude-pm exec nvim` (um argumento só) continua erro de uso; `claude-pm exec nvim foo` lê `nvim` como conta e sai com 1 com a dica de `argument`.

### 5. Modo wrapper (regras 8 a 17)

**Dispatch:** em `main`, `case $first in /*) cmd_wrapper "$first" "$@" ;;`. Nenhum subcomando nem nome de conta começa com `/`, então a posição no `case` não importa. Depois de `check_platform`, de `set_self`, da checagem de `HOME`, de `setup_colors` e de `init_paths`, como todo comando.

**`cmd_wrapper <bin> [args...]`:**

1. `[ -f "$bin" ] && [ -x "$bin" ]` (segue symlinks; um diretório falha no `-f`). Senão: `die 1 "not an executable: <bin sem caracteres de controle>"`, sem resolver conta e sem executar nada (regra 9).
2. `resolve_for_launch "" wrapper` (regras 10 e 14).
3. `prepare_launch "$RES_NAME" "$RES_SOURCE"`. Adotada quebrada: 1 com a mensagem da v1 (regra 15). Avisos das regras 24, 27 e 49 da v1 no stderr (regra 12).
4. `launch_exec "$bin" "$@"`: o banner `[claude-pm] account: <n>` só se `[ -t 2 ]` (regra 28 da v1), e depois `exec "$bin" "$@"`. Os argumentos passam sem interpretação, inclusive `--` (regra 11).

`launch_exec <caminho> <args...>` é extraída de `launch_claude`, que passa a ser "procura o `claude` com `type -P` e chama `launch_exec`".

**Contrato do stdout (regra 12):** nenhum `info`, `printf` ou `cat` para o fd 1 em todo o caminho do modo wrapper. Tudo que o `main` roda antes (`set_self`, `init_paths`, `canon_path`) só escreve em substituições de comando. O teste confere com todos os avisos ligados.

**Pasta de trabalho:** a resolução usa `$PWD`. Ao iniciar, o bash só aceita o `PWD` herdado quando ele aponta para a mesma pasta do processo; senão, recalcula. Um `PWD` velho no ambiente do VS Code não muda a conta, e um teste confere isso.

**Sem estado (regras 13 e 17):** nada é criado, alterado ou lido além do que o `run` já lê. Cada chamada resolve de novo.

**Casos que não mudam (regra 16):** primeiro argumento com `-` segue para `cmd_run` (regra 19 da v1); sem argumentos, regra 20 da v1. Caminho relativo (`./claude`) não é modo wrapper: comando ou conta desconhecida, 2.

### 6. Caminho do executável, JSON e WSL (funções comuns)

Funções novas na seção 9 do `bin/claude-pm`, num bloco `--- VS Code ---` antes do `doctor`:

| Função | Contrato |
|---|---|
| `self_clean` | Imprime `SELF` absoluto e sem segmentos `.`, `..` ou `//`. Quando `SELF` não tem nenhum deles (o caso comum: o caminho que o shell achou no `PATH`), devolve `SELF` sem mudança. Quando tem, a pasta vem de `(CDPATH='' cd -P -- "${SELF%/*}" && pwd -P)` e o nome do arquivo é mantido; o arquivo em si nunca é resolvido, então um symlink continua sendo o caminho do link (regra 18). Se o `cd` falhar, devolve `SELF`. |
| `json_quote <s>` | Imprime `"<s>"` com `\` como `\\` e `"` como `\"`, por um laço de caracteres (como `fish_quote`: a substituição `${s//x/y}` escapa diferente entre o bash 3.2 e o 5). |
| `json_unquote <s>` | O inverso, para a leitura do `settings.json`: `\\`, `\"` e `\/` viram `\`, `"` e `/`; outras sequências ficam como estão. |
| `is_wsl` | Verdadeiro quando `WSL_DISTRO_NAME` não está vazia ou `grep -q icrosoft /proc/version`. O `doctor` (aviso do `claude` do Windows) passa a usar esta função. |

O `doctor` mostra `self_clean` na primeira linha (`claude-pm <VERSION> (<caminho>)`), para que `init vscode` imprima o mesmo caminho do `doctor` (regra 18). `update` e `uninstall` continuam usando `SELF`.

Por que `cd -P` só nesse caso: o caminho relativo vem do `$0`, e o kernel resolve um `..` depois de uma pasta em symlink pela pasta física. A normalização só de texto (`a/link/../b` vira `a/b`) poderia apontar para outro arquivo. Resolver sempre com `cd -P` trocaria `~/.local/bin` por um alvo de dotfiles em toda instalação comum.

### 7. `init vscode` (regras 18 a 22)

**Leitura dos argumentos de `cmd_init`:** se algum argumento for `vscode`, ele precisa ser o único; senão, 2. A linha de uso passa a ser `usage: claude-pm init <bash|zsh|fish> [--wrapper] | init vscode`. `init vscode --wrapper`, `init vscode bash`, `init bash vscode` e `init vscode x` saem com 2 (regra 21). Os outros casos da v1 não mudam.

**`init_vscode`:**

1. `p=$(self_clean)`. Se `p` tiver caracteres de controle: `die 1 "the path of claude-pm has control characters; VS Code needs a plain absolute path: <p sem eles>"`.
2. stdout, uma linha: `"claudeCode.claudeProcessWrapper": <json_quote p>`, por exemplo `"claudeCode.claudeProcessWrapper": "/home/me/.local/bin/claude-pm"`.
3. stderr, sempre (não só em TTY), `vscode_steps`:

```
To use claude-pm in the Claude Code panel of VS Code:
  1. Run "Preferences: Open User Settings (JSON)" from the Command Palette (Ctrl+Shift+P).
  2. Paste the "claudeCode.claudeProcessWrapper" line above inside the top-level { } of that file; add a comma after it if another entry follows.
  3. Run "Developer: Reload Window".
  4. In the workspace folder, run 'claude-pm which' to see the account the panel uses.
  Known limitation: with the wrapper on, the extension turns off its access to your terminals and tabs, and a conversation may start in another permission mode.
  See: https://code.claude.com/docs/en/vs-code-settings#run-your-own-claude-code-binary
```

Com `is_wsl`, o passo 1 é: `1. In a VS Code window connected to WSL, run "Preferences: Open Remote Settings (JSON)" from the Command Palette (Ctrl+Shift+P).` (regra 20).

Não lê nem escreve nenhum arquivo do VS Code (regra 22): nenhuma função desta seção toca nos caminhos da seção 8.

### 8. Leitura do `settings.json` (regras 26 a 29)

**`vscode_files`:** imprime os arquivos conhecidos, um por linha, nesta ordem:

1. `$(xdg_base XDG_CONFIG_HOME .config)/Code/User/settings.json` (Linux desktop; `xdg_base` já aplica o fallback da regra 1 da v1);
2. `$HOME/.vscode-server/data/Machine/settings.json` (WSL e Remote).

**`vscode_read <arquivo>`** grava `VSC_STATE` e `VSC_VALUE` e nunca imprime nada:

1. Não é arquivo regular legível (`-f` e `-r`; segue symlink): `unreadable`.
2. `grep -E 'claudeCode\.claudeProcessWrapper' -- <arquivo> || true` filtra as linhas candidatas, e o bash percorre o resultado com `while IFS= read -r`:
   - depois do trim, uma linha que começa com `//` é ignorada (regra 29);
   - `key_re='"claudeCode\.claudeProcessWrapper"[[:space:]]*:'` não casa: ignorada;
   - casa: o valor é `BASH_REMATCH[1]` de `str_re='"claudeCode\.claudeProcessWrapper"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)"'`, passado por `json_unquote`, ou vazio se o valor não for uma string (`null`, por exemplo);
   - cada linha que casa substitui a anterior: vale a última (regra 29).
   As regex ficam em variáveis, como manda a seção 2 da spec da v1.
3. Estado, nesta ordem de teste:

| Valor | `VSC_STATE` |
|---|---|
| sem a chave, vazio ou não string | `off` |
| começa com `~` | `tilde` |
| não começa com `/` | `relative` |
| igual a `self_clean`, ou `[ "$valor" -ef "$SELF" ]` (mesmo arquivo depois dos symlinks, regra 28) | `here` |
| qualquer outro | `other` |

Limites conhecidos, aceitos pelo plano porque a linha é só informativa: comentário de bloco `/* */`, comentário `//` depois de código na mesma linha e a chave e o valor em linhas diferentes. O arquivo nunca é executado nem passado a `eval`, e todo valor impresso sai sem caracteres de controle.

### 9. `doctor` (regras 26 a 31)

Item novo, depois de "account used here" e antes dos dados antigos. Uma linha por arquivo de `vscode_files` que existe (`-e` ou `-L`); nenhum arquivo, nenhuma linha (regra 30). Caminhos de arquivo com `tilde`.

| `VSC_STATE` | Linha |
|---|---|
| `off` | `[ok]    vscode: wrapper off (~/.config/Code/User/settings.json); to turn it on: claude-pm init vscode` |
| `here` | `[ok]    vscode: wrapper on (~/.config/Code/User/settings.json)` |
| `tilde` | `[warn]  vscode: wrapper '~/.local/bin/claude-pm' in ~/.config/Code/User/settings.json starts with '~', which VS Code does not expand; use the absolute path from: claude-pm init vscode` |
| `relative` | `[warn]  vscode: wrapper 'bin/claude-pm' in ~/.config/Code/User/settings.json is not an absolute path; use the absolute path from: claude-pm init vscode` |
| `other` | `[warn]  vscode: wrapper in ~/.config/Code/User/settings.json points to /opt/old/claude-pm (not found), not to this claude-pm (/home/me/.local/bin/claude-pm)`; o ` (not found)` só quando `! -e` no valor |
| `unreadable` | `[warn]  vscode: cannot read ~/.config/Code/User/settings.json` |

Nunca é `FAIL` e nunca muda o código de saída (regra 31).

### 10. `uninstall` (regras 32 a 34)

1. Depois da leitura das opções e da checagem de escrita, e **antes** de qualquer pergunta ou remoção, `cmd_uninstall` grava em `VSC_HERE` os arquivos de `vscode_files` com `VSC_STATE=here`. Isso precisa acontecer antes, porque o `-ef` só funciona enquanto `SELF` existe.
2. Sem `--purge`, ou com `--purge` confirmado: o fluxo da v1 segue igual. No fim, depois do lembrete do rc, um aviso por arquivo de `VSC_HERE`:
   `claude-pm: warning: the Claude Code panel in VS Code will not open until you remove "claudeCode.claudeProcessWrapper" from ~/.config/Code/User/settings.json`
3. `--purge` cancelado: `Cancelled` e saída 0, sem aviso.
4. Arquivo ilegível, wrapper desligado, `~`, relativo ou outro caminho: sem aviso (regra 33). O aviso nunca muda o código de saída, e nenhum caminho do `uninstall` escreve nos arquivos do VS Code (regra 34).

### 11. `install.sh` (regras 23 a 25)

Nova função `show_vscode_hint <dest>`, chamada depois de `show_init_hint`. Com isso, o retorno antecipado de "already installed" também pula os passos (regra 24):

```bash
show_vscode_hint() {
  local out
  out=$("$1" init vscode </dev/null 2>&1) || return 0
  info ""
  info "$out"
}
```

- O texto vem do próprio executável instalado, chamado pelo caminho de destino absoluto (`$dir/claude-pm`, com `dir` já validado como absoluto e sem `/` no fim). Por isso a linha, os passos, o JSON e a variante do WSL são exatamente os de `init vscode` (regra 23), e `self_clean` cuida de um `CLAUDE_PM_BIN_DIR` com `..`.
- A saída combinada sai na ordem certa: o `printf` do bash escreve na hora, e a linha do stdout vem antes dos passos.
- Se o executável falhar (uma versão sem `init vscode`, instalada com `CLAUDE_PM_VERSION=1.0.0`; `HOME` vazio; caminho com caracteres de controle), o `install.sh` não mostra nada sobre o VS Code e não muda o próprio código de saída. Isso é o correto para a 1.0.0, que não tem o modo wrapper.
- `</dev/null` protege o `curl | bash`, em que o stdin do `install.sh` é o próprio script.
- O `install.sh` não lê nem escreve nenhum arquivo do VS Code (regra 25), e o `init vscode` também não (regra 22).

### 12. Ajuda, autocompletar e versão (regras 35 a 38)

**Ajuda** (`cmd_help`), mudanças:

- `Running claude:`
  - `exec [name] -- <cmd> [args...]     run any command with an account's environment` e, na linha seguinte, alinhado: `(without a name: the account resolved here; '--' is required)`;
  - `/path/to/claude [args...]          VS Code wrapper mode: run that binary with the account resolved here` e, alinhado: `(for claudeCode.claudeProcessWrapper; see: claude-pm init vscode)`.
- `Setup and maintenance:`
  - `init <bash|zsh|fish|vscode> [--wrapper]` com `print shell integration, or the VS Code setting` e, alinhado: `(--wrapper: shells only; also defines a claude function)`.
- Ordem de escolha:

  ```
  Without an explicit name, the account is the first that matches:
    1. an account chosen by name in a parent claude-pm (claude-pm <name>, run <name>, exec <name> ...)
    2. a .claude-account file in this directory or any parent directory
    3. the CLAUDE_PM_ACCOUNT environment variable
    4. the default account set with 'claude-pm use'
    5. main
  ```

  e, depois do parágrafo "An account that does not exist...", a linha: `'claude-pm env <name>' and 'claude-pm env --reset' drop the account chosen in a parent claude-pm.`
- `Examples:` ganha `claude-pm exec -- nvim               open nvim with the account resolved here`.

**Autocompletar** (regra 36): depois de `init`, `bash zsh fish vscode` nos três geradores (`compgen -W` do bash, `shells=(...)` do zsh, `-a` do fish). `vscode` não entra em `is_reserved` (regra 37).

**Versão** (regra 38): `readonly VERSION="1.1.0"`. A release sai pela tag `v1.1.0`, com o job `release` da v1 sem mudança.

### 13. Harness de testes (`test/lib.sh`)

- **Mock `claude`:** grava também `${CLAUDE_PM_CHOSEN-<unset>}`, uma linha por chamada, num log novo, `MOCK_CHOSEN_LOG` (criado vazio por `reset_env`). O stdout e o `MOCK_LOG` não mudam, então nenhuma asserção da v1 muda. Helper `assert_claude_chosen <valor|<unset>>` confere a última linha.
- **Binário falso da extensão** (`make_ext_bin`): cria `$TEST_ROOT/ext $TEST_N/resources/native-binary/claude` (caminho absoluto com espaço), `#!/bin/sh`, modo 755, e exporta `EXT_BIN` e `EXT_LOG`. A cada chamada:
  - acrescenta a `EXT_LOG` a linha `CWD=<pwd> CONFIG=<CLAUDE_CONFIG_DIR ou <unset>> ACCOUNT=<...> CHOSEN=<... ou <unset>> ARGS=[a1][a2]...`;
  - imprime no stdout `EXT-OUT ARGS=[a1]...`; com `FAKE_EXT_STDIN=1`, copia o stdin para o stdout com `cat`;
  - sai com `FAKE_EXT_EXIT` (padrão 0).

  Helpers: `assert_ext_called_with <args...>`, `assert_ext_not_called`, `assert_ext_field <campo> <valor>` (última linha).
- **`T_PYTHON3`** (opcional, como `T_SCRIPT`): `find_tool python3`. Vazio, o teste de JSON faz só a checagem estrutural, sem pular (um pulo falharia no modo estrito do job `test-bash-3.2`, cuja imagem não tem Python).
- **Settings falsos:** `vsc_user` e `vsc_remote` são os dois caminhos da seção 8 sob o `HOME` de teste; `write_settings <arquivo> <conteúdo>` cria a pasta e o arquivo. Ficam em `test/cases/vscode.sh`, não no `lib.sh`.

### 14. Segurança, privacidade e observabilidade

- **Modo wrapper:** executa o caminho que o chamador passou, como o próprio VS Code faria sem o `claude-pm`. Não ganha nem perde privilégios e não executa nada antes da checagem de executável. Um `claudeProcessWrapper` no `.vscode/settings.json` de um repositório é assunto do VS Code (confiança do workspace), fora do `claude-pm`.
- **`CLAUDE_PM_CHOSEN`:** só escolhe entre contas que já existem, com a mesma confiança do `CLAUDE_PM_ACCOUNT` (o ambiente é do usuário). Um repositório não define variáveis de ambiente. Conta inexistente é erro, nunca fallback (regra 45).
- **`settings.json`:** lido como texto, nunca executado. Valores impressos sem caracteres de controle. Nenhuma escrita em arquivo do VS Code, conferida byte a byte nos testes.
- **Caminho do pin nas mensagens:** `res_source_text` (o texto `pin <arquivo>` do `RES_ERROR`, do `which`, do `list` e do `doctor`) e `missing_hint` (a pasta em `run 'claude-pm unpin' in <pasta>`) removem os caracteres de controle do caminho (`${x//[[:cntrl:]]/}`) antes de imprimir. O nome de uma pasta vem do disco, inclusive de um repositório clonado, e não pode mexer no terminal nem forjar linhas nas mensagens; o nome da conta já é restrito pela regex de nome.
- **JSON impresso:** escape de `"` e `\`, e recusa de caminho com caracteres de controle, para que colar a linha nunca quebre o arquivo nem injete outra chave.
- **`install.sh`:** passa a executar o binário instalado uma vez (`init vscode`), depois da conferência do sha256 e da troca atômica. É o mesmo arquivo que o usuário vai rodar em seguida, e o job `release` da v1 já roda `bash claude-pm --version` no asset. Sem rede, sem escrita.
- **Tokens:** nada muda; o CLI continua sem ler credenciais (regra 7 da v1).
- **Observabilidade:** sem telemetria. O diagnóstico é a mensagem de erro com origem e dica (seção 3), o `claude-pm which` na pasta do workspace, a linha `vscode` do `doctor` e o "Claude Code: Show Logs" da extensão.

### 15. Rollout

1. As tasks 1 a 8 entram por PRs num branch, com os jobs `lint`, `test` e `test-bash-3.2` verdes.
2. O `docs-writer` atualiza o `README.md` (seção [Documentação](#documentação)), inclusive o one-liner com `v1.1.0`, que o job `release` exige.
3. Verificação manual (seção Verification).
4. Tag `v1.1.0`; o workflow publica a release.
5. **Reverter:** `claude-pm update --version 1.0.0`. **Antes**, é preciso remover `claudeCode.claudeProcessWrapper` do `settings.json`: a 1.0.0 lê `/caminho` como comando desconhecido (2) e o painel deixa de abrir. A nota da release diz isso. Sem feature flag: o modo wrapper só roda quando o usuário liga a configuração, e a escolha herdada é a mudança de comportamento decidida pelo usuário.

## Alternatives considered

| Decisão | Escolhida | Alternativas e por que não |
|---|---|---|
| Marcação da escolha herdada | `CLAUDE_PM_CHOSEN=<nome>`, válida só quando é igual a `CLAUDE_PM_ACCOUNT` | **Booleano** (`CLAUDE_PM_EXPLICIT=1`): não detecta a troca manual de `CLAUDE_PM_ACCOUNT` (regra 43). **Codificar no próprio `CLAUDE_PM_ACCOUNT`** (`work!`, `arg:work`): quebra quem lê a variável (prompts, scripts, o `env` da v1) e a regex de nome. **Parar de exportar `CLAUDE_PM_ACCOUNT` quando a conta vem do pin**, para que a presença signifique "nome explícito": quebra a regra 26 da v1 (o filho sabe a conta), a detecção da regra 27 e confunde com a variável do `env`. **Comparar `CLAUDE_CONFIG_DIR` com a pasta da conta:** o `env` define as duas de forma coerente e viraria escolha herdada, contra a regra 44. **Arquivo de estado por sessão ou PID:** contraria as regras 13 e 17, PIDs são reaproveitados e não atravessa `tmux` nem `code`. |
| Detecção do modo wrapper | primeiro argumento começando com `/` | **Flag** (`claude-pm --vscode-wrapper`): o `claudeProcessWrapper` é um caminho de executável, sem argumentos próprios. **Executável separado** (`claude-pm-vscode`): dois arquivos para instalar, atualizar e remover, contra o script único. **Nome do link (`argv0`)**: exige criar um symlink na instalação e não funciona com o caminho direto. |
| Passos do VS Code no `install.sh` | o `install.sh` roda `"$dest" init vscode` | **Duplicar `vscode_steps`, `json_quote`, `is_wsl` e a limpeza do caminho no `install.sh`**, com teste de igualdade como o `check_platform`: quatro funções duplicadas, e o `install.sh` mostraria os passos também ao instalar a 1.0.0, que não tem o modo wrapper, quebrando o painel de quem seguisse. Chamar o binário mantém uma única fonte e mostra os passos só quando a versão instalada os tem. |
| Leitura do `settings.json` | `grep -E` das linhas candidatas e regex do bash, tolerante | **`jq` ou `python3`:** dependências de execução que o PRD exclui (e `jq` não lê JSONC). **Parser JSONC completo em bash:** muito código para uma linha que só informa e nunca é `FAIL`. |
| "Aponta para este `claude-pm`" | igualdade de texto ou `[ a -ef b ]` | **Só texto:** erra com symlinks (`~/bin/claude-pm` vs `~/.local/bin/claude-pm`). **`readlink -f`/`realpath`:** extensões GNU que a regra 64 da v1 manda evitar; o `-ef` é do próprio `test` do bash 3.2 e compara dispositivo e inode. |
| Caminho impresso por `init vscode` | `SELF` como está; `cd -P` só na pasta quando há `.`, `..` ou `//` | **Sempre `cd -P`:** troca `~/.local/bin` pelo alvo de um symlink de dotfiles em instalações comuns. **Normalização só de texto:** com `..` depois de uma pasta em symlink, aponta para outro arquivo que o kernel não usaria. |
| Momento da checagem no `uninstall` | antes de remover, aviso depois | **Checar depois da remoção:** `-ef` não funciona mais e só sobra a comparação de texto. |
| Caminho com caracteres de controle em `init vscode` | erro 1 | **Escapar como `\u00XX`:** mais código para um caso que só aparece por acidente; colar um caminho desses no VS Code já é um problema. |
| Dica de correção nos outros comandos (`use`, `remove`...) | só nos que iniciam processos | **Em todos:** fora da regra 50, e mudaria as mensagens e testes da v1 sem pedido. |

## Trade-offs

- **Mudança de comportamento para quem roda `claude-pm` sem nome dentro de um programa aberto com nome.** Por exemplo, o `claude` de `claude-pm work` rodando `claude-pm which` numa pasta com pin para outra conta passa a ver `work`. É a decisão do usuário. Em troca, a origem aparece no `which`, no `list` e no `doctor`, e `env --reset` libera o terminal.
- **Escolha herdada "gruda" em processos longos** (`tmux`, servidor do VS Code). Em troca, não há estado nem limpeza; a regra 43 e a regra 45 evitam o pior caso (conta errada sem aviso).
- **Leitura textual do JSONC.** Erra em formatos raros (comentário de bloco, chave quebrada em duas linhas). Em troca, zero dependências; a linha só informa e o aviso do `uninstall` é só um lembrete.
- **O `install.sh` passa a executar o binário instalado.** Uma chamada local a mais, sem rede e sem escrita. Em troca, uma fonte única para a linha e os passos, e a ausência correta dos passos ao instalar a 1.0.0.
- **`doctor` e `uninstall` não leem Insiders, VSCodium, Cursor nem `.vscode/settings.json`** (fora do escopo). Quem usa esses editores não recebe a linha nem o aviso.
- **Mensagens mais longas nos erros de conta inexistente.** Em troca, o usuário sabe como sair do erro, o que importa no painel do VS Code, onde o stderr fica nos logs.

## Testing

Suítes do `CLAUDE.md`: `cli` (`bash test/run.sh`) e `lint` (`shellcheck -S warning ...`). Cada caso é uma função `test_*` no arquivo da área. No CI, a suíte `cli` roda com o bash do runner (job `test`) e com o bash 3.2 (job `test-bash-3.2`), as duas com `CLAUDE_PM_TEST_STRICT=1`.

| Arquivo | Casos |
|---|---|
| `hints.sh` (novo) | Para `run`, `login`, `logout`, `status` e `exec`: nome explícito inexistente dá 1 com a mensagem exata de `argument` (`assert_err_eq`), stdout vazio e sem chamar o mock; nome inválido continua 2; nome reservado (`run list`) omite o trecho do `add`. Sem nome (`run`, `claude-pm` sem argumentos, `login`): pin (num subdiretório, conferindo a pasta do pin na dica), `CLAUDE_PM_ACCOUNT` e `default` inexistentes dão 1 com a mensagem exata de cada origem; pin com nome reservado (`list`) omite o trecho do `add`; escolha herdada inexistente dá a mensagem de `inherited` (Task 2); `exec --` dá as mesmas dicas (Task 3). `claude-pm wrok` continua 2 com a mensagem da v1 (o atalho só roda com conta existente). `use ghost`, `pin ghost`, `env ghost`, `remove ghost` e `which ghost` mantêm as mensagens da v1. `list`, `which` e `doctor` com pin inexistente continuam 0 e sem a dica. |
| `inherit.sh` (novo) | **Cria:** `run work`, o atalho `work`, `login work`, `exec work -- sh` e `claude-pm main` passam `CLAUDE_PM_CHOSEN` igual à conta (`assert_claude_chosen`, ou `sh -c` imprimindo a variável). **Não cria:** `run` resolvido por pin, por `CLAUDE_PM_ACCOUNT`, por `default` e por `main`, e `exec -- sh` (Task 3), deixam `<unset>`, inclusive com uma `CLAUDE_PM_CHOSEN` velha no ambiente que não bate. **Herda:** dentro de `cli exec work -- sh -c '...'`, um `"$REPO/bin/claude-pm"` filho numa pasta com pin para `other` resolve `work` em `which` (`source:    chosen by name in a parent claude-pm`), em `run` (mock com `ACCOUNT=work` e `CHOSEN=work`), em `exec -- sh`, no `list` (`>` em `work` e o rodapé) e no `doctor` (linha "account used here"). **Nome ganha:** `run other` dentro da árvore de `work` usa `other` e os filhos herdam `other`. **Regra 43:** `CLAUDE_PM_ACCOUNT` trocada (`CHOSEN=work`, `ACCOUNT=other`) e apagada (`CHOSEN=work` só) caem na ordem da v1 (pin ganha). **Regra 44:** `env work`, `env main` e `env --reset`, com `eval` real em `sh`, `bash`, `zsh` e `fish`, deixam `CLAUDE_PM_CHOSEN` ausente; o `fish` sem a variável não imprime nada no stderr. **Regra 45:** `CHOSEN=ACCOUNT=ghost` com pin válido para `work` sai com 1, sem chamar o mock. **Regra 47:** `pin other` e `unpin` dentro da árvore gravam e removem o arquivo, saem com 0 e mostram o aviso exato; fora da árvore, sem aviso; `unpin` sem arquivo sai com 1 sem o aviso. **Logout:** `remove work -y` com `CLAUDE_PM_CHOSEN` no ambiente chama o mock com `<unset>`. **Invalidez:** `CHOSEN=ACCOUNT=Bad` avisa só o `CLAUDE_PM_ACCOUNT` inválido e segue. |
| `wrapper.sh` (novo) | `cli "$EXT_BIN" --output-format stream-json -- x` numa pasta com pin: o binário recebe exatamente `[--output-format][stream-json][--][x]`, `CWD` da pasta, `CONFIG` e `ACCOUNT` da conta do pin, `CHOSEN` `<unset>`; stdout é só o do binário (`assert_out_eq`), também com pin inválido, `CLAUDE_CONFIG_DIR` de fora e todas as variáveis da regra 49 da v1 ligadas (os avisos aparecem no stderr); stdin passa (`FAKE_EXT_STDIN=1`); código de saída do binário (`FAKE_EXT_EXIT=7`); `auth status --json` também passa; sem pin, `default` e `main` (sem `CONFIG`); escolha herdada ganha do pin (`CHOSEN=ACCOUNT=work`, pin para `other`) e é repassada; `PWD=/` velho no ambiente não muda a conta; erros: inexistente, diretório, arquivo sem `+x` e symlink quebrado dão 1 com `not an executable: <caminho>`, sem chamar o binário nem resolver conta; pin, `CLAUDE_PM_ACCOUNT` (dica de VS Code) e `default` inexistentes dão 1 com a mensagem exata e sem executar; adotada quebrada dá 1 com a mensagem da v1; banner só em TTY (`run_tty`), nunca no stdout; `snapshot_tree` do `HOME` igual depois de várias chamadas (nada criado); `claude-pm ./x` dá 2; `claude-pm --continue` e sem argumentos continuam no `run`. |
| `vscode.sh` (novo) | **`init vscode`:** stdout é uma linha exata com `$REPO/bin/claude-pm`; stderr tem os 4 passos, a limitação e o link, com o passo 1 do Linux desktop (pula se `/proc/version` tiver `icrosoft`) e, com `WSL_DISTRO_NAME=Ubuntu`, o passo 1 do WSL; a linha passa no `json.loads` do `T_PYTHON3` quando existe, e sempre na checagem estrutural (prefixo exato, decodificação de `\\` e `\"` igual ao caminho); cópia em pasta com espaço, `"` e `\` no nome dá JSON correto; execução por `./claude-pm` (com `cd` para a pasta), por `dir/../dir/claude-pm` e por symlink: caminho sem `.`/`..` e, no symlink, o caminho do link; caminho com caractere de controle dá 1; `init vscode --wrapper`, `init vscode bash`, `init bash vscode` e `init vscode x` dão 2; `add vscode` funciona (não é reservado). **`doctor`:** para cada estado da seção 8 (chave ausente, `""`, `null`, este `claude-pm` pelo mesmo caminho, por um symlink para ele, outro caminho existente, outro inexistente, `~`, relativo, linha comentada com `//`, chave repetida valendo a última, arquivo ilegível com `need_non_root`) a linha exata; os dois arquivos ao mesmo tempo dão duas linhas; `XDG_CONFIG_HOME` vazio e relativo caem em `~/.config`; nenhum arquivo, nenhuma linha `vscode`; nenhuma linha vira `FAIL` e o código é 0 quando todo o resto está ok. **`uninstall`** (pela cópia de `cli_copy`, com o valor = `$COPY_BIN`): avisa por arquivo que aponta para a cópia, depois da remoção; sem arquivo, desligado, outro caminho, comentado, `~` e ilegível: sem aviso; `--purge -y` avisa; `--purge` cancelado não avisa; código 0 em todos. **Arquivos intactos:** com os dois `settings.json` (um deles por symlink), `snapshot_tree` de `~/.config/Code` e `~/.vscode-server` igual depois de `init vscode`, `doctor`, `uninstall` e `uninstall --purge -y`. |
| `launch.sh` | `exec -- sh -c '...'` numa pasta com pin roda com a conta do pin; sem pin, `main` sem `CLAUDE_CONFIG_DIR`; `exec work -- sh` com pin para `other` usa `work`; `exec`, `exec --`, `exec -x`, `exec work` e `exec work --` dão 2 com a linha de uso das duas formas; `exec -- comando-inexistente` dá 1 com `command not found`; `exec -- ./nada` dá 1; `exec -- sh` não cria nada no `HOME` (regra 7). **Expectativas alteradas:** `test_launch_run_unknown_account_is_1_without_claude` passa a esperar a mensagem com a dica; `test_launch_exec_usage_errors_are_2` deixa de esperar 2 em `exec -- sh`. |
| `env.sh` | As saídas exatas de `sh` e `fish` (conta, `main`, `--reset`) passam a ter a linha de `CLAUDE_PM_CHOSEN` da seção 2; os testes de `eval` real conferem que a variável sumiu. |
| `cli.sh` | Ajuda com `exec [name] -- <cmd>`, o modo wrapper, `init <bash\|zsh\|fish\|vscode>`, o exemplo `claude-pm exec -- nvim`, `1. an account chosen by name` e `5. main` (no lugar do `4. main` da v1); `--version` = `claude-pm 1.1.0`. |
| `init.sh` | O completar do bash depois de `init` devolve `bash zsh fish vscode`; o do zsh, com `_describe` simulado, também; o do fish (`complete -C 'claude-pm init '`) também. Os casos de uso da v1 continuam (a linha de uso nova ainda contém `usage: claude-pm init`). |
| `update.sh` | As releases falsas "mais novas" passam de `1.1.0` para `9.1.0`, e a mensagem `1.0.0 -> 0.9.0` passa a usar `$(repo_version)`, porque a versão do repositório vira `1.1.0`. Nenhum caso novo. |
| `doctor.sh` | `test_doctor_line_order` com um `settings.json` de usuário: a linha `vscode: ` vem depois de "account used here"; a linha do WSL continua funcionando com `is_wsl`. |
| `platform.sh` | O laço dos comandos fora do Linux ganha `exec -- sh`, o modo wrapper (`"$SANDBOX_BIN/sh"`, um executável absoluto) e `init vscode`, com as mesmas asserções da v1 (1, stderr exato, nada executado nem criado). |
| `install.sh` | Instalação limpa e atualização mostram, depois da linha de `init`, a linha `"claudeCode.claudeProcessWrapper": "<INST_DIR>/claude-pm"` e os passos; com `CLAUDE_PM_BIN_DIR` contendo `..`, o caminho sai limpo; com `WSL_DISTRO_NAME`, o passo 1 do WSL; mesma versão já instalada: sem linha de `init` e sem passos; release falsa "antiga" (um script mínimo com `VERSION="1.0.0"` e sha256 certo, que sai com 2 em `init vscode`): instala, sem passos e sem texto de erro; `HOME` vazio com `CLAUDE_PM_BIN_DIR`: instala, sem passos, código 0; `snapshot_tree` de `~/.config/Code` e `~/.vscode-server` (criados antes) igual depois. |

**Regras do plano -> testes:**

| Regras | Arquivo |
|---|---|
| 1 a 6 | `launch.sh`; 1 (herança e `:cd`) também em `inherit.sh` |
| 7 | `launch.sh` (`snapshot_tree` do `HOME` em `exec -- sh`) |
| 8 a 17 | `wrapper.sh`; 16 também em `cli.sh` (casos da v1) |
| 18 a 22, 37 | `vscode.sh`; 21 também em `init.sh` |
| 23 a 25 | `install.sh` |
| 26 a 31 | `vscode.sh`; ordem em `doctor.sh` |
| 32 a 34 | `vscode.sh` |
| 35, 38 | `cli.sh`; 38 também em `update.sh` e no job `release` |
| 36 | `init.sh` |
| 39 a 48 | `inherit.sh`; 44 também em `env.sh` |
| 49 | só verificação manual (comportamento do VS Code) |
| 50, 51 | `hints.sh`; contexto wrapper em `wrapper.sh` |
| Critérios 3 (tempo) e 1, 5, 6 (com o editor real) | verificação manual |

## Implementation order

### Task 1 - Dica de correção nos erros de conta inexistente

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/cases/hints.sh`, `test/cases/launch.sh`
- **Depends on:** -
- **Done when:**
  - `resolve_for_launch <nome> <contexto>` e `missing_hint` (seção 3) implementados para `argument`, `pin`, `env` (contextos `cli` e `wrapper`; o `wrapper` é exercitado pelos testes da Task 4) e `config`, com a regra do nome reservado; `run`, atalho, `login`, `logout`, `status` e `exec <nome>` passam por eles;
  - `use`, `pin`, `env`, `share`, `remove`, `which`, `list` e `doctor` mantêm as mensagens da v1;
  - `bash test/run.sh hints launch resolve config remove` e `lint` passam, com a expectativa de `test_launch_run_unknown_account_is_1_without_claude` atualizada.
- **Status:** done

### Task 2 - Escolha explícita herdada

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/inherit.sh`, `test/cases/env.sh`, `test/cases/hints.sh`
- **Depends on:** Task 1
- **Done when:**
  - seção 2 implementada: `inherited_choice`, o passo 1 de `resolve_account`, `res_source_text`/`res_check` para `inherited`, `prepare_launch <nome> <origem>` com `export`/`unset` de `CLAUDE_PM_CHOSEN`, `logout_account`, as saídas novas do `env` e os avisos de `pin`/`unpin`;
  - `missing_hint` cobre `inherited`;
  - mock do `claude` com `MOCK_CHOSEN_LOG` e `assert_claude_chosen` no `lib.sh`, sem mudar o stdout nem o `MOCK_LOG`;
  - `bash test/run.sh inherit env hints launch resolve accounts doctor remove init` e `lint` passam.
- **Status:** done

### Task 3 - `exec` sem nome

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/cases/launch.sh`, `test/cases/inherit.sh`, `test/cases/hints.sh`, `test/cases/platform.sh`
- **Depends on:** Task 2
- **Done when:**
  - `cmd_exec` lê os argumentos como na seção 4, com a linha de uso nova, resolve uma vez e não cria escolha herdada sem nome;
  - `exec -- sh` funciona com pin, `main`, escolha herdada e cada dica de origem; `exec work` e `exec --` continuam 2;
  - `bash test/run.sh launch inherit hints platform` e `lint` passam, com `test_launch_exec_usage_errors_are_2` atualizado.
- **Status:** done

### Task 4 - Modo wrapper

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/wrapper.sh`, `test/cases/platform.sh`
- **Depends on:** Task 3
- **Done when:**
  - dispatch `/*` e `cmd_wrapper` da seção 5, com `launch_exec` extraída de `launch_claude`;
  - `make_ext_bin` e os helpers `assert_ext_*` no `lib.sh`;
  - stdout do modo wrapper idêntico ao do binário falso com todos os avisos ligados; nenhum caminho de erro executa o binário;
  - `bash test/run.sh wrapper launch cli platform` e `lint` passam.
- **Status:** done

### Task 5 - `init vscode`

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/vscode.sh`, `test/cases/init.sh`, `test/cases/doctor.sh`, `test/cases/platform.sh`
- **Depends on:** Task 4
- **Done when:**
  - `self_clean`, `json_quote`, `is_wsl` (com o `doctor` usando `is_wsl` e `self_clean` na primeira linha), `vscode_steps` e `init_vscode` da seção 7; `cmd_init` com a leitura e a linha de uso novas;
  - `T_PYTHON3` opcional no `lib.sh`;
  - os casos de `init vscode` de `vscode.sh` passam, inclusive JSON com espaço, `"` e `\`, `./`, `..` e symlink, os dois textos do passo 1 e `add vscode`;
  - `bash test/run.sh vscode init doctor platform` e `lint` passam.
- **Status:** done

### Task 6 - Linha `vscode` do `doctor` e aviso do `uninstall`

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/cases/vscode.sh`, `test/cases/doctor.sh`
- **Depends on:** Task 5
- **Done when:**
  - `vscode_files`, `json_unquote` e `vscode_read` (seção 8), o item do `doctor` (seção 9) e o aviso do `uninstall` (seção 10);
  - todos os estados da seção 8 mostram a linha exata; o `uninstall` avisa só para `here`, depois da remoção, e não avisa no `--purge` cancelado;
  - os `settings.json` ficam idênticos (`assert_tree_unchanged`) depois de `init vscode`, `doctor`, `uninstall` e `uninstall --purge -y`;
  - `bash test/run.sh vscode doctor uninstall` e `lint` passam.
- **Status:** done

### Task 7 - Passos do VS Code no `install.sh`

- **Stack:** shell
- **Files:** `install.sh`, `test/cases/install.sh`
- **Depends on:** Task 5
- **Done when:**
  - `show_vscode_hint` da seção 11 chamada depois de `show_init_hint`, só no caminho que já mostra as dicas;
  - os casos de `install.sh` da seção Testing passam, inclusive a release "antiga" sem `init vscode`, `HOME` vazio e `settings.json` intactos;
  - os testes da regra 68 e de truncamento da v1 continuam passando;
  - `bash test/run.sh install portability` e `lint` passam.
- **Status:** done

### Task 8 - Ajuda, autocompletar e versão 1.1.0

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/cases/cli.sh`, `test/cases/init.sh`, `test/cases/update.sh`
- **Depends on:** Task 6, Task 7
- **Done when:**
  - ajuda da seção 12 e `vscode` depois de `init` nos três autocompletares;
  - `readonly VERSION="1.1.0"`, e `claude-pm --version` imprime `claude-pm 1.1.0`;
  - `update.sh` com as releases falsas em `9.1.0` e sem `1.0.0` fixo;
  - a suíte `cli` inteira (`bash test/run.sh`) e a `lint` passam com o bash do sistema.
- **Status:** done

## Verification

**Suítes**, rodadas pelo `test-runner`:

- `cli` (`bash test/run.sh`), com o bash do sistema;
- `lint`;
- não há suíte `on-demand`. O bash 3.2 é provado pelo job `test-bash-3.2` do CI (gate dessa versão, decisão da v1).

**CI:** os jobs `lint`, `test` e `test-bash-3.2` verdes no PR final, com `0 skipped` nos dois jobs de teste.

**Requests ao backend local:** não se aplica (CLI local, sem serviço).

**Manual, pelo usuário, antes da tag `v1.1.0`** (com o `claude-pm` do branch instalado, por exemplo `CLAUDE_PM_BIN_DIR` apontando para uma cópia, ou um symlink para `bin/claude-pm`):

*Linux desktop, VS Code com a extensão `anthropic.claude-code`:*

1. `claude-pm init vscode`: a linha no stdout e os passos no stderr; cole a linha em "Preferences: Open User Settings (JSON)" e rode "Developer: Reload Window".
2. Pasta com pin para `work`: o painel abre e o login mostrado é o de `work`; `claude-pm which` na pasta confirma.
3. Pasta sem pin: com `claude-pm use work`, o painel usa `work`; sem `default`, usa `main` (`~/.claude`).
4. Pin para conta inexistente: o painel não abre; em "Claude Code: Show Logs", a mensagem com a origem e `claude-pm unpin` (anote em que log ela aparece, para o README).
5. Conta sem login: o painel pede login, e depois `ls -l ~/.local/share/claude-pm/accounts/<conta>/.credentials.json` existe (`-rw-------`).
6. Troca de pin com o painel aberto: a conversa em andamento continua; uma conversa nova, depois do "Reload Window", usa a conta nova.
7. Workspace multi-root (duas pastas com pins diferentes) e janela sem pasta: anote qual conta o painel usa em cada caso (`claude-pm which` na pasta que a extensão usou), para o README.
8. Caminho do `claude-pm` com espaço (instale numa pasta com espaço e use a linha de `init vscode`): o painel abre.
9. Tempo por chamada: `bin=$(ls -d ~/.vscode/extensions/anthropic.claude-code-*/resources/native-binary/claude | tail -n 1)`, depois `time (for i in $(seq 20); do claude-pm "$bin" --version >/dev/null; done)` comparado com o mesmo laço sem o `claude-pm`; a diferença por chamada fica abaixo de 100 ms.
10. `claude-pm doctor` mostra `vscode: wrapper on (...)`; troque o valor por `~/.local/bin/claude-pm` e confira o `warn`; volte o valor.
11. Terminal integrado: com `eval "$(claude-pm init <shell> --wrapper)"`, `claude` segue o pin e conecta ao VS Code pelo `/ide` (seleção de linhas chega).
12. Instância nova: feche todas as janelas do VS Code e rode `claude-pm exec work -- code .` numa pasta com pin para outra conta: o painel e o `claude` do terminal integrado usam `work`, e `claude-pm which` no terminal integrado mostra `chosen by name in a parent claude-pm`.
13. Instância já aberta: com o VS Code aberto, `claude-pm exec work -- code <outra pasta com pin>`: confirme que o painel segue a escolha da instância antiga (regra 49); repita com `code --user-data-dir <pasta> .` e confirme que vale `work`.

*WSL, com o VS Code do Windows conectado ao WSL:*

1. `claude-pm init vscode` mostra o passo 1 de "Remote Settings"; confira o rótulo exato do comando na paleta e anote se difere de "Preferences: Open Remote Settings (JSON)".
2. Cole a linha nas configurações remotas e recarregue: o painel abre com a conta do pin.
3. `claude-pm doctor` lê `~/.vscode-server/data/Machine/settings.json` e mostra `wrapper on`.
4. `claude-pm exec work -- code .` com o servidor remoto parado e com ele já em execução: anote qual conta o painel usa em cada caso (regra 49).
5. A instalação pelo `install.sh` do branch mostra os passos do WSL no fim.

*Neovim com o claudinho.nvim:*

1. `claude-pm exec -- nvim` numa pasta com pin para `work`: as abas do claudinho usam `work`.
2. `claude-pm exec personal -- nvim` na mesma pasta: as abas usam `personal`.
3. Dentro do Neovim aberto por `exec personal`, `:cd` para uma pasta com pin para `work` e `:terminal` com `claude-pm which`: mostra `personal` (escolha herdada).
4. Dentro do Neovim aberto por `exec -- nvim`, o mesmo `:terminal` numa pasta com pin para outra conta: mostra a conta do pin dessa pasta (sem escolha herdada).

*Sempre:* `~/.claude` e `~/.claude.json` iguais ao antes (listagem com `sha256sum` antes e depois), e os `settings.json` só mudam pelas mãos do usuário.

## Documentação

Escrita pelo `docs-writer` no fim do `/implement` (needs_docs), não por tasks:

- **`README.md`**, em inglês:
  - seção de editores: Neovim (`claude-pm exec -- nvim`, o alias sugerido `alias nv='claude-pm exec -- nvim'`, a conta fixa na abertura); VS Code (`claude-pm init vscode`, a linha, os passos no Linux desktop e no WSL, o terminal integrado sem mudança);
  - a limitação do wrapper (terminal e abas, modo de permissão, mínimo v2.1.339 da doc oficial), com o link;
  - Settings Sync: o caminho absoluto vai para outras máquinas; sugerir `claudeCode.claudeProcessWrapper` em `settingsSync.ignoredSettings`;
  - editores não testados (Insiders, VSCodium, Cursor) e o `.vscode/settings.json` fora do `doctor`/`uninstall`;
  - diagnóstico quando o painel não abre: `claude-pm which` na pasta, `claude-pm doctor`, "Claude Code: Show Logs"; não definir `CLAUDE_CONFIG_DIR` em `claudeCode.environmentVariables`;
  - "Reload Window" depois de trocar o pin;
  - escolha explícita herdada: o que ganha do pin, a origem no `which`/`list`/`doctor`, `env <nome>` e `env --reset` a removem, o caso do `tmux`, `CLAUDE_PM_CHOSEN` como variável interna;
  - a limitação de `code .` com o VS Code já aberto e a saída por `--user-data-dir`;
  - os resultados da verificação manual de multi-root, janela sem pasta e WSL com o servidor já aberto;
  - `exec [name] -- <cmd>` na tabela de comandos e a ordem de escolha com 5 passos;
  - o one-liner com `v1.1.0` (exigido pelo job `release`) e a nota da release: antes de `update --version 1.0.0`, remover a linha do wrapper.
- **Plano da v1** ([plan.md](../claude-pm-v1/plan.md)): nota datada apontando para o [plano desta feature](plan.md) nas regras alteradas (21, 22, 25, 32, 34, 35, 36, 37, 41, 43, 44, 45, 47, 50, 55, 61 e 62).

## Open questions

Nenhuma. As regras 39, 43, 44 e 47 foram aprovadas com o plano em 2026-12-16; os pontos que dependem do comportamento do VS Code (multi-root, janela sem pasta, servidor do WSL já aberto, rótulo do comando de configurações remotas, onde a mensagem de erro aparece) são registrados na verificação manual e vão para o README.

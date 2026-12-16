# Implementation log - claude-pm-v1

<!-- Written by /implement only, append-only. One "Run" section per /implement run and one block per task, filled from the agents' YAML reports. The stack agents read this file before coding and follow the decisions recorded here; never re-decide something already logged without a scope request. -->

## Run 2026-12-15

### Task 1 - Esqueleto do CLI, recusa de plataforma e harness de testes (done)

- **Files:** `bin/claude-pm` (novo, 755), `test/run.sh` (novo, 755), `test/lib.sh`, `test/cases/cli.sh`, `test/cases/platform.sh`, `test/cases/portability.sh`
- **Decisions:**
  - Funções de teste começam com `test_` e são únicas por arquivo de área; o `run.sh` carrega uma área por vez e faz `unset` das `test_*` depois de rodá-las.
  - API de snapshot: `snapshot_tree <dir>` antes do comando, `assert_tree_unchanged <dir>` depois (GNU `find -printf` + `sha256sum`, por caminho absoluto).
  - `fake_uname`, `sandbox_without` e `run_tty` usam o contador por teste `SUB_N` para nomes temporários únicos; `sandbox_without` reescreve o `PATH` mantendo na frente o diretório do `fake_uname`.
  - O harness expõe `BASH_UNDER_TEST`, `BASH_UNDER_TEST_VERSION`, `ORIG_PATH`, `COPY_BIN` e os helpers `repo_version`, `copy_cli`, `is_busybox`, `build_sandbox` e `_show`, para as próximas tasks reutilizarem.
  - As variáveis de cor `C_OUT_*`/`C_ERR_*` só são definidas em `setup_colors` e lidas com `${VAR:-}` em `err`/`warn`; nenhuma atribuição fora de funções (o `portability.sh` verifica).
  - Um único `shellcheck disable=SC2034` no topo do `bin/claude-pm` cobre constantes e globais das próximas tasks (`RELEASES_URL`, `NAME_RE`, `SELF`, `C_OUT_*`): remover quando todas estiverem em uso.
- **Assumptions:**
  - Um nome que não é subcomando vai direto para o erro de comando desconhecido (exit 2); o ramo do atalho de conta (`account_kind`) entra na Task 2/3.
  - O `HOME` é verificado no `main` depois de `check_platform` e `set_self` e antes de `setup_colors`, então o erro `HOME is not set` (exit 1) sai sem cor.
  - O `portability.sh` pula as verificações do `install.sh` enquanto ele não existe; a Task 12 as liga.
  - Casos da spec que dependem de tasks futuras ainda não foram escritos: `claude-pm --continue` virando `run`, sem argumentos usando `main`, atalho de conta, `run wrok` = 1 e o banner num TTY.
- **Approved scope:** nenhum.
- **Migrations / env vars:** `CLAUDE_PM_TEST_BASH`, `CLAUDE_PM_TEST_REQUIRE_BASH`, `CLAUDE_PM_TEST_STRICT` (só no harness; o CLI não as lê).
- **Docs pending:** README: só Linux e WSL, com a mensagem de recusa do macOS e do Windows (regra 68); o `help` é a base da seção de uso.
- **Notes:** só o bash 5.3 rodou localmente; o piso 3.2 depende das verificações estáticas e do job de CI. O caso de `uname` ausente depende de o bash mandar o "command not found" para o `2>/dev/null` (confirmar no job 3.2). O comando de lint do `CLAUDE.md` cita o `install.sh`, que só existe a partir da Task 12.

### Task 2 - Caminhos, config, nomes e `use` (done)

- **Files:** `bin/claude-pm` (caminhos, config, nomes, `cmd_use`, chamada de `init_paths` no `main`), `test/cases/config.sh` (novo, 30 casos `test_config_*`)
- **Decisions:**
  - Globais definidas por `init_paths`: `CONFIG_DIR`, `CONFIG_FILE`, `HOME_CANON`, `DATA_DIR`, `ACCOUNTS_DIR`, `CONFIG_LOADED`, `CONFIG_DEFAULT`, `CONFIG_DEFAULT_LINE`. O `main` chama `init_paths` depois de `setup_colors`; nada é criado em disco.
  - `trim <s>` grava na global `TRIMMED` (sem subshell).
  - `config_load` roda uma vez por execução; a reescrita do config volta `CONFIG_LOADED` para 0.
  - `require_account <nome>` é a verificação comum de nomes explícitos: `main` passa, inválido sai com 2, `none`/`other` sai com 1 ("does not exist").
  - `account_kind`: symlink para arquivo comum, ou arquivo comum, é `other`; symlink sem alvo é `broken`.
  - Falha de escrita no config sai com 1 e `cannot write <caminho real>`; um trap EXIT remove o temporário.
  - Modo do config novo: `0666 & ~umask`, calculado a partir da saída do `umask`.
  - Config ilegível ou que não é arquivo comum só gera aviso (`cannot read <path>, ignoring it`).
  - Testes unitários carregam uma cópia do `bin/claude-pm` sem a última linha (`config_unit` em `config.sh`); outras áreas podem reutilizar.
  - O sandbox de testes não tem `seq`: `config.sh` usa o helper próprio `config_repeat`.
- **Assumptions:**
  - `use` mostra o caminho do config com til: `Default account: work (~/.config/claude-pm/config)`.
  - `use` aceita uma adotada quebrada como conta existente (`broken` não é `none`/`other`); a spec só faz falhar com `broken` os comandos que iniciam processos (seção 8).
  - `use` chama `config_load` antes, então avisos sobre linhas ruins do config aparecem durante o `use`.
  - O ramo do atalho de conta no dispatch fica para a Task 5.
- **Approved scope:** nenhum.
- **Migrations / env vars:** nenhuma.
- **Docs pending:** README: formato do `config` (chave `default=`, comentários `#`, config em symlink é editado no lugar) e regras de `XDG_CONFIG_HOME`/`XDG_DATA_HOME` (valores vazios ou relativos são ignorados).
- **Notes:** dois testes pulam como root (`need_non_root`): diretório do config sem escrita e config ilegível.

### Task 3 - Contas: `add`, `adopt`, `list` e `__accounts` (done)

- **Files:** `bin/claude-pm` (`account_dir`, `list_account_names`, `read_login`, `ensure_data_dir`, `check_new_name`, `cmd_add` sem `--share`, `cmd_adopt`, `cmd_list`, `cmd_accounts`), `test/lib.sh` (helper `write_login <file> [email] [org]`), `test/cases/accounts.sh` (novo, 31 casos `test_accounts_*`)
- **Decisions:**
  - `list_account_names` imprime um nome por linha (sem `main`); quem chama lê com `while read ... < <(list_account_names)`.
  - `read_login <file>` imprime o texto, com `grep -o` e corte de string do bash, sem `sed`. Marcadores: `(not logged in)`, `(unknown)`, `(unreadable)`.
  - `check_new_name <nome>` é a verificação comum de nomes novos: inválido ou reservado sai com 2, em uso (qualquer tipo além de `none`) sai com 1. A Task 6 em diante reutiliza.
  - `ensure_data_dir` só em `add` e `adopt`.
  - `cmd_list` põe o `*` só quando `CONFIG_DEFAULT` existe e a conta existe (`main` conta). Rodapé: `* default account (<~config>)`. Padrão inexistente: sem marcador e rodapé `! account '<n>' from <config path> line <N> does not exist`. A Task 4 deve manter esse texto consistente com `RES_ERROR` e acrescentar o marcador `>` e o rodapé da origem.
  - Colunas: marcador de 2 caracteres, um espaço, cada coluna com a largura do maior valor mais 2 espaços; a última não tem padding.
  - Login ilegível detectado com `[ -r ]`; o teste usa `need_non_root`.
- **Assumptions:**
  - `add` imprime `Created account '<n>' at <dir com ~>`; `adopt` imprime `Adopted <dir canônico com ~> as account '<n>'`.
  - Sem `default` no config, nenhuma linha recebe `*`, mesmo com `main` como fallback; `use main` grava `default=main` e marca `main`.
  - `add --share` sai com 1 e `add --share: not implemented yet` antes de criar qualquer coisa; a Task 6 substitui.
  - `add` e `adopt` com número errado de argumentos ou opção desconhecida saem com 2 e a linha de uso; `list` com argumento extra também sai com 2; `__accounts` ignora argumentos extras.
  - `adopt` verifica o nome antes do diretório; nome em uso sai com 1, igual a diretório inexistente.
- **Approved scope:** nenhum.
- **Migrations / env vars:** nenhuma.
- **Docs pending:** README: uso de `add`, `adopt`, `list` e `__accounts`; layout da tabela e marcadores de login (`not logged in`, `unknown`, `unreadable`, `missing directory`); recusas do `adopt` (diretório inexistente, `~/.claude`, dentro do diretório de dados, já adotado).
- **Notes:** o `disable=SC2034` no topo do `bin/claude-pm` continua. `< <(...)` e arrays com `+=` valem no bash 3.2, mas só o job de CI confirma.

### Task 4 - Resolução: pin, `unpin`, `which` e marcador `>` (done)

- **Files:** `bin/claude-pm` (seção 7: `find_pin`, `res_source_text`, `res_check`, `resolve_account`, `resolve_named`; `cmd_pin`, `cmd_unpin`, `cmd_which`; `cmd_list` com `>` e rodapé "used here"), `test/cases/resolve.sh` (novo, 39 casos `test_resolve_*`), `test/cases/accounts.sh` (3 testes do `list` atualizados, escopo aprovado)
- **Decisions:**
  - Globais: `RES_NAME`, `RES_SOURCE` (`pin|env|config|fallback|argument`), `RES_ORIGIN`, `RES_ERROR`; e `PIN_FILE`, `PIN_VALUE`, `PIN_VALID`, definidas por `find_pin <dir inicial>` (silenciosa, o `unpin` reutiliza a partir do diretório pai).
  - Texto de `RES_ERROR`: `account '<n>' from <pin <path> | CLAUDE_PM_ACCOUNT | config <path> line <n>> does not exist`, com caminhos completos; é o mesmo texto do `default_err` do `list` (Task 3), e o `list` o imprime uma vez quando coincidem.
  - `res_source_text <tilde|plain>` descreve a origem para o `which` (plain) e o rodapé do `list` (tilde).
  - `res_check` só define `RES_ERROR` para `none` ou `other`. Adotada quebrada não é erro na resolução: a Task 5 deve sair com 1 e `adopted directory for <n> is missing: <target>` em `prepare_launch`.
  - `resolve_named <n>` chama `require_account` (inválido = 2, inexistente = 1) e define `RES_SOURCE=argument`.
  - Coluna de marcadores com 2 caracteres: col0 `*` (padrão), col1 `>` (usada aqui), `*>` quando as duas valem. Legenda do rodapé numa linha, separada por 3 espaços; depois as linhas `!` (sem repetição) e `No accounts yet`.
  - `resolve_account` só chama `config_load` quando o pin e a variável de ambiente não decidem.
- **Assumptions:**
  - `unpin` sem arquivo: `claude-pm: error: no .claude-account in <PWD>` e uma segunda linha sem prefixo `the account here comes from <path>`, exit 1.
  - `which` com conta inexistente imprime só `account: <n> (does not exist)` e `source:` e sai com 0; adotada quebrada mostra `login: (missing directory)` e `directory: <alvo> (missing)`.
  - `pin` grava `<PWD>/.claude-account` com redirecionamento simples; falha sai com 1 e `cannot write <path>`. Pin inválido, vazio ou ilegível avisa; um `.claude-account` que é diretório é ignorado e a busca continua subindo.
  - A linha de diretório do `which` usa caminho completo, com til só para `main`.
- **Approved scope:** `test/cases/accounts.sh` (editar os 3 testes do `list` da Task 3 que esperavam a saída sem `>`), aprovado pelo usuário em 2026-12-15.
- **Migrations / env vars:** nenhuma.
- **Docs pending:** README: `pin` e `unpin` (formato do arquivo, busca subindo a partir do `PWD` lógico, pin inválido avisa e cai para a regra seguinte), bloco do `which`/`current` e valores de origem, marcadores `*` e `>` do `list` e rodapé, precedência pin > `CLAUDE_PM_ACCOUNT` > default > `main`.

### Task 5 - Execução: `run`, atalho, `login`, `logout`, `status` e `exec` (done)

- **Files:** `bin/claude-pm` (seção 8: `parse_account_args`, `warn_credentials`, `prepare_launch`, `launch_claude`, `resolve_for_launch`; `cmd_run`, `auth_cmd`, `cmd_exec`; atalho de conta e de `main` no dispatch), `test/lib.sh` (correção do `assert_claude_args`, que lia uma "última linha" vazia no EOF), `test/cases/launch.sh` (novo, 35 casos `test_launch_*`), `test/cases/cli.sh` (5 casos pendentes da Task 1)
- **Decisions:**
  - Globais `ARG_NAME`, `PASS` e `LAUNCH_ACCOUNT`. `launch_claude` recebe os argumentos do `claude` como parâmetros; quem chama passa `${PASS[@]+"${PASS[@]}"}`. O banner usa `LAUNCH_ACCOUNT`.
  - `resolve_for_launch <nome>` é o passo comum: nome explícito vai por `resolve_named`, senão `resolve_account`; `RES_ERROR` não vazio sai com 1.
  - `prepare_launch` sai com 1 e `adopted directory for '<n>' is missing: <alvo>` para adotada quebrada, antes de qualquer aviso.
  - Ordem: avisos do `prepare_launch`, depois `launch_claude` procura o `claude` (ausente: `claude not found in PATH`, exit 1). O banner sai logo antes do `exec`, só num TTY.
  - Dispatch: `main` é atalho explícito; outros nomes vão para `run` quando válidos, não reservados e com `account_kind` diferente de `none`/`other`.
  - `exec`: erro de uso (2) primeiro, depois a conta (`resolve_named`), depois o comando (`type -P`, ou `-f` e `-x` quando tem barra; ausente sai com 1 e `command not found: <cmd>`), depois `prepare_launch` e `exec`. O comando do `exec` recebe os avisos das regras 27 e 49, sem banner.
  - Os testes de `launch.sh` usam `sh -c` no `exec`, porque o sandbox não tem `env`.
- **Assumptions:**
  - A regra 27 avisa quando `CLAUDE_CONFIG_DIR` está definida e `CLAUDE_PM_ACCOUNT` está vazia, também quando a conta resolvida é `main`; o valor sai sem caracteres de controle.
  - Um primeiro argumento que começa com `-` nunca é nome de conta, então `status --json` pega a conta pela resolução.
- **Approved scope:** nenhum.
- **Migrations / env vars:** nenhuma.
- **Docs pending:** README: `run`, atalho de conta, `login`/`logout`/`status` (`auth ... --text`) e `exec` com os códigos de saída; avisos das regras 27 e 49 (valor nunca mostrado) e banner só com stderr num TTY; uma função `claude` exportada com `export -f` é ignorada (`type -P`).
- **Manual checks (CI bash 3.2):** `PASS=("$@")` com `"$@"` vazio e `${PASS[@]+...}` sob `set -u`; `export -f claude` não afeta o launch.

### Task 6 - `share` e `add --share` (done)

- **Files:** `bin/claude-pm` (constante `SHARE_ITEMS`, `share_links`, `cmd_share`; `add --share` usa `share_links`), `test/cases/share.sh` (novo, 15 casos `test_share_*`)
- **Decisions:**
  - `share_links <dir>` é a função comum: linka cada item de `SHARE_ITEMS` que existe em `$HOME/.claude` quando o destino não é um caminho existente nem um symlink; imprime `Linked <item>` por item ou `Nothing to share`. A origem é sempre `$HOME/.claude`.
  - Ordem de verificação do `cmd_share`: uso (2), `main` (2), `require_account` (inválido 2, inexistente 1), tipo diferente de `dir` (adotada ou quebrada) sai com 1. Tudo antes de criar qualquer link.
  - `add --share` sem itens na origem imprime `Nothing to share` entre `Created` e `Next`.
  - `SHARE_ITEMS` é uma string simples separada por espaço (sem arrays).
- **Assumptions:**
  - Mensagens: `usage: claude-pm share <name>`, `the 'main' account is ~/.claude itself; there is nothing to share` (2) e `account '<n>' is adopted; claude-pm does not change adopted directories` (1, também para adotada quebrada).
  - A flag `--share` pode vir antes ou depois do nome no `add`.
- **Approved scope:** nenhum.
- **Migrations / env vars:** nenhuma.
- **Docs pending:** README: `share <nome>` (lista fixa de itens, `plugins` nunca é compartilhado, origem sempre `~/.claude`, destinos existentes mantidos, `main` = 2, adotada = 1) e a saída do `add --share`.
- **Notes:** `not_implemented` ainda é usado pelos stubs de `env` e `remove`; o `disable=SC2034` do topo continua necessário.

### Task 7 - `remove` (done)

- **Files:** `bin/claude-pm` (`cmd_remove`, regra 39; helper `logout_account`), `test/cases/remove.sh` (novo, 21 casos `test_remove_*`)
- **Decisions:**
  - `logout_account <nome>` roda `claude auth logout` num subshell com `CLAUDE_CONFIG_DIR=<dir>` e `CLAUDE_PM_ACCOUNT=<n>`, stdin de `/dev/null` e stdout descartado. Falha avisa `logout failed for '<n>'`; `claude` ausente (`type -P`) avisa `claude not found; skipped logout for '<n>'`. Nos dois casos segue. A Task 11 (`uninstall`) reutiliza.
  - Ordem no `remove`: uso (2), `main` (2), `require_account` (inválido 2, inexistente 1), `config_load`.
  - Mensagens: `usage: claude-pm remove <name> [-y|--yes]`; `the 'main' account is ~/.claude itself; claude-pm does not remove it`; pergunta `Delete account '<n>' and <dir com ~>? [y/N] ` no stderr; `Cancelled` no stdout; `Removed account '<n>' and <dir com ~>`; `Removed account '<n>'; kept the adopted directory <alvo>`.
  - A `default` é limpa (`config_unset_default` + aviso) também para adotadas e quebradas; não é limpa ao cancelar.
  - Depois de `rm -rf -- "${ACCOUNTS_DIR:?}/<n>"` a conta tem que ter sumido, senão sai com 1 e `cannot remove <path>`. Links dentro da conta (do `share`) são removidos, não seguidos; um teste verifica os alvos.
- **Assumptions:**
  - O stdout do logout é descartado (a spec só diz que o `remove` imprime o que apagou ou manteve); o stderr passa.
  - `read -r` tira espaços do início, então ` y` confirma.
  - Opção desconhecida ou segundo nome dá erro de uso (2).
- **Approved scope:** nenhum.
- **Migrations / env vars:** nenhuma.
- **Docs pending:** README: uso de `remove`/`rm` (`-y`/`--yes` antes ou depois do nome), pergunta `[y/N]` (só `y`/`Y` confirma, EOF cancela com 0), logout como processo filho e seus avisos, caso da adotada (só o link, sem pergunta), `default` limpa com aviso, códigos de saída.
- **Manual checks:** pergunta interativa num TTY real (Enter ou `n` cancela com 0, `y` apaga); confirmar que o `claude auth logout` real respeita `CLAUDE_CONFIG_DIR` e não imprime nada necessário no stdout.

### Task 8 - `env` (done)

- **Files:** `bin/claude-pm` (`cmd_env`, regras 43 e 44; helpers `sh_quote`, `fish_quote`, `detect_shell`), `test/cases/env.sh` (novo, 33 casos `test_env_*`; helpers `env_fake_ps`, `env_awkward_dir`, `env_probe_sh`/`env_probe_fish`)
- **Decisions:**
  - `sh_quote` e `fish_quote` usam laços simples (`case` e `${s:0:1}`), não `${s//x/y}`, porque o escape na substituição difere entre o bash 3.2 e o 5.x.
  - `env <nome>` de conta adotada imprime o diretório canônico (`account_dir`).
  - Detecção: `ps -o comm= -p "$PPID"`, texto depois da última `/`, sem `-` inicial; só `fish` dá saída fish, o resto (ou falha do `ps`) dá `sh`.
  - Dica no stderr só com stdout num TTY: `Use: eval "$(claude-pm env <n>)"` (sh) e `Use: claude-pm env <n> | source` (fish); no `--reset`, `<n>` vira `--reset`.
  - Adotada quebrada sai com 1 com a mesma mensagem do `prepare_launch`.
  - O mock de `ps` e os helpers do `env` ficam em `env.sh`, não no `lib.sh`.
- **Assumptions:**
  - Linha de uso: `usage: claude-pm env <name> [--shell sh|fish] | env --reset [--shell sh|fish]`.
  - `--shell=<valor>` também é aceito; `--shell` sem valor é erro de uso (2).
  - As linhas `set -e` do fish não têm o sufixo `2>/dev/null; or true`: a spec o condiciona a ruído, e o fish não pôde ser testado localmente.
- **Approved scope:** `test/cases/launch.sh` (o `quality-fixer` trocou para `assert_code 0` a asserção de `env work` em `test_launch_claude_absent_is_1_but_other_commands_work`, escrita na Task 5 quando o `env` era stub; pelo plano o `env` funciona sem o `claude`), aprovado pelo usuário em 2026-12-15.
- **Migrations / env vars:** nenhuma.
- **Docs pending:** README: `env <nome>` e `env --reset` (`eval "$(claude-pm env work)"` no bash/zsh, `claude-pm env work | source` no fish); `--shell sh|fish` e detecção pelo `ps` do processo pai com fallback `sh`; dica só num TTY; `env main` remove `CLAUDE_CONFIG_DIR` e exporta `CLAUDE_PM_ACCOUNT=main`.
- **Manual checks:** em bash, zsh e fish, carregar `env work` e conferir `$CLAUDE_CONFIG_DIR` e `$CLAUDE_PM_ACCOUNT`, depois `env --reset`; no fish, conferir que `env main | source` e `env --reset` não mostram erro com `CLAUDE_CONFIG_DIR` já ausente (se mostrarem, acrescentar `2>/dev/null; or true`).
- **Notes:** o fish não está instalado localmente; os 3 casos de fish pulam, e a execução com `CLAUDE_PM_TEST_STRICT=1` fica para o CI. O sandbox de testes não tem `rmdir`.

### Task 9 - `init`: autocompletar e função `claude` (done)

- **Files:** `bin/claude-pm` (`cmd_init` e os geradores `init_bash`, `init_zsh`, `init_fish`, numa seção nova antes do `main`), `test/cases/init.sh` (novo, 30 casos `test_init_*`)
- **Decisions:**
  - Os geradores recebem a flag do wrapper em `$1` (0 ou 1) e imprimem a partir de heredocs com aspas. `cmd_init` aceita o shell e `--wrapper` em qualquer ordem; shell ausente, inválido ou repetido, ou opção desconhecida, sai com 2 e `usage: claude-pm init <bash|zsh|fish> [--wrapper]`.
  - bash: `_claude_pm` registrado com `complete -o filenames -F _claude_pm claude-pm`, seguro sob `set -u`; diretórios via `compgen -d`.
  - zsh: `_claude-pm` com `_describe` e `_files -/`, registrado só quando `functions[compdef]` existe (sem `compinit` não registra nada e não dá erro).
  - fish: helpers `__claude_pm_at <count> <cmds...>` e `__claude_pm_after_shell` limitam as sugestões à posição certa; `__fish_use_subcommand` cobre a primeira posição; diretórios do `adopt` vêm de `__fish_complete_directories`.
  - O autocompletar não sugere nada para `list`, `add`, `unpin` e afins; contas só na 2ª posição; candidatos de `env --shell` só depois de `--shell`.
  - Dica no stderr num TTY: `Add to ~/.bashrc: eval "$(claude-pm init bash [--wrapper])"` (zsh: `~/.zshrc`; fish: `Add to ~/.config/fish/config.fish: claude-pm init fish [--wrapper] | source`), mais uma linha sugerindo `--wrapper` quando ele não foi passado.
  - O código gerado só chama `command claude-pm __accounts`.
- **Assumptions:**
  - O texto da dica é do agente; a spec só fixa a linha do rc.
  - O autocompletar do zsh é testado com `_describe`/`_files` simulados e uma verificação real do registro com `compinit`; o comportamento interativo do Tab fica nos checks manuais.
- **Approved scope:** `test/cases/portability.sh` (aprovado pelo usuário em 2026-12-15): duas verificações acusavam linhas dentro dos heredocs do `init` (o `$t[-1]` do fish e o `complete` do bash, que são código emitido). O `quality-fixer` criou o helper `strip_heredocs <file>` (bash puro; o sandbox não tem `awk`), usado por `code_lines` e pela verificação de código fora de funções, mais um auto-teste. Decisão: as verificações de portabilidade ignoram corpos de heredoc; código emitido para outros shells fica sempre em heredoc com aspas.
- **Migrations / env vars:** nenhuma.
- **Docs pending:** README: `init <bash|zsh|fish> [--wrapper]`, a linha do rc de cada shell (no zsh depois do `compinit`, protegida por `command -v claude-pm`), o que é completado, e que a função `claude` sempre vira `claude-pm run -- args` (`command claude` a ignora, sem recursão).
- **Manual checks:** carregar a integração num bash, zsh e fish novos (no zsh depois do `compinit`) e conferir o Tab: subcomandos e contas depois de `claude-pm `, contas depois de `use `, diretórios como 3ª palavra de `adopt x `, `bash/zsh/fish` depois de `init `, `sh/fish` depois de `env work --shell `; `claude --version` passa pelo `claude-pm run` e `command claude` não; no bash, um diretório com espaço completa escapado.
- **Notes:** o código fish gerado nunca rodou (fish ausente localmente; os 3 casos de fish pulam). Se o CI falhar, os pontos prováveis são o teste `test "$t[-1]" = --shell` e o argumento `(commandline -ct)` no autocompletar do `adopt`.

### Task 10 - `doctor` (done)

- **Files:** `bin/claude-pm` (`cmd_doctor` e helpers `doc_line`, `doc_warns`, `doc_claude_version`, `doc_data`, `doc_accounts`, `doc_old_data`, `doc_adopt_name`; `warn()` com modo de coleta; `warn_env` extraída de `prepare_launch`), `test/cases/doctor.sh` (novo, 30 casos `test_doctor_*`)
- **Decisions:**
  - `warn()` respeita `WARN_COLLECT=1` e acrescenta a mensagem (sem caracteres de controle) a `WARN_LINES` em vez de imprimir no stderr. O `doctor` usa isso para transformar avisos de `config_load` e `resolve_account` em linhas `[warn]`; o stderr do `doctor` fica vazio.
  - `warn_env <conta>` (regras 27 e 49) foi extraída de `prepare_launch` e é compartilhada com o `doctor`; o comportamento e as mensagens do launch não mudaram.
  - Formato: `[ok]`/`[warn]`/`[FAIL]` com o texto começando na coluna 8, colorido no stdout só num TTY. Linhas de continuação (sugestões `claude-pm adopt` dos dados antigos) com 8 espaços.
  - Ordem: versão, `claude`, aviso do WSL, config (+ avisos), conta padrão, dados, ambiente (regras 27/49 da conta resolvida, ou uma linha ok), contas (`main`, cada conta, entradas ignoradas), conta usada aqui (+ avisos do pin ou da variável), dados antigos. A resolução roda antes da linha de dados, para os avisos usarem o nome resolvido.
  - Item 8: conta e origem como `[ok]`, ou `[warn]` com `RES_ERROR`; conta resolvida inexistente é warn, nunca FAIL.
  - Item 5 é FAIL quando o caminho de dados existe e não é diretório, não é legível/pesquisável ou não é gravável; ausente é ok com `(not created yet)`.
  - Aviso do WSL: caminho do `claude` (`type -P`) começa com `/mnt/` e `WSL_DISTRO_NAME` está definida ou `/proc/version` contém `icrosoft`.
  - `doctor` com argumentos extras sai com 2 e `usage: claude-pm doctor`.
  - Os testes simulam um `claude` em `/mnt/` com `PATH=/mnt/..$MOCK_BIN:$SANDBOX_BIN` (funciona porque `/mnt` existe); nada é criado fora do sandbox.
- **Assumptions:**
  - O texto do relatório é do agente; a spec fixa só as marcas, a ordem e a mensagem do WSL.
  - Adotadas aparecem como `account <n>: adopted, <alvo>`; as normais com o caminho com til.
  - Entradas ocultas em `accounts/` (por exemplo `.hidden`) aparecem como ignoradas.
  - Só subdiretórios de `~/.claude-pm/accounts` recebem linha de `adopt`; arquivos comuns são pulados.
- **Approved scope:** nenhum.
- **Migrations / env vars:** nenhuma.
- **Docs pending:** README: `doctor` (verificações e marcas, exit 1 só com FAIL, nada é criado ou alterado), aviso do `claude` do Windows no WSL, dica de migração de `~/.claude-pm/accounts` com as linhas de `adopt`, avisos 27/49 sem valores.
- **Manual checks:** no WSL real, com o Claude Code instalado dentro do WSL, nenhum aviso; com o `claude` do Windows (`/mnt/c/...`) primeiro no `PATH`, `[warn] this is the Windows claude; install Claude Code inside WSL`. Num TTY, `[ok]` verde, `[warn]` amarelo, `[FAIL]` vermelho, e `NO_COLOR=1` remove as cores.
- **Notes:** o agente rodou uma vez `claude-pm doctor` fora do harness, com um HOME temporário, e isso executou o `claude --version` real (só leitura), contra a instrução de usar só o mock.

### Task 11 - `update` e `uninstall` (done)

- **Files:** `bin/claude-pm` (`cmd_update`, `cmd_uninstall`, `download`, `release_version`, `upd_cleanup`, `purge_path`, `uninstall_self`; `not_implemented` removido por não ter mais uso), `test/lib.sh` (`sha256sum` em `SANDBOX_TOOLS`, `head` nas ferramentas do harness, mock único de `curl`/`wget` diferenciado por `$0`, `FIXTURES` por teste, `make_release`, `make_latest`, `cli_copy_in`), `test/cases/update.sh` (novo, 19 casos), `test/cases/uninstall.sh` (novo, 16 casos)
- **Decisions:**
  - `download <url> <out>` usa a global `DL_TOOL`; devolve 4 para "não encontrado" (curl 22, wget 8) e 1 para outras falhas, com o stderr da ferramenta silenciado.
  - `update` valida `--version` (`--version X` e `--version=X`) como `^v?X.Y.Z$`; valor ruim ou argumento desconhecido sai com 2. `.sha256` malformado (não 64 hex) sai com 1 e `invalid checksum file ...; nothing was changed`. Temporários removidos por trap EXIT.
  - Ordem no `update`, tudo antes da rede: symlink, permissão de escrita, `curl`/`wget`, `sha256sum`.
  - `uninstall` imprime `Removed <path>` para cada item apagado e `Kept <~path>` para `CONFIG_DIR` e `DATA_DIR` sem `--purge`; depois o lembrete do rc no stdout.
  - `uninstall --purge` conta as contas do tipo `dir` (não as adotadas) e faz logout de cada uma com `logout_account`. Apaga o `<XDG_DATA_HOME>/claude-pm` lógico e o `CONFIG_DIR` por `purge_path`, que recusa caminhos que não terminam em `/claude-pm`, `$HOME` ou `/claude-pm`. Symlink é removido sozinho (`Removed symlink X; kept its target T`).
  - Os mocks de `curl`/`wget` precisam de `T_FIND` e `T_HEAD`, exportadas pelo `lib.sh`; o `head` é resolvido por caminho absoluto e nunca entra no `PATH` do sandbox.
- **Assumptions:**
  - A pergunta do purge diz `1 account` para N=1 e `N accounts` nos outros casos.
  - Versão não encontrada: `version vX.Y.Z not found`, com o `v`, também quando `--version` veio sem ele.
  - Sem permissão de escrita: `cannot write to <dir>`.
  - `update` e `uninstall` verificam se o diretório do `SELF` é gravável.
- **Approved scope:** nenhum.
- **Migrations / env vars:** nenhuma.
- **Docs pending:** README: `update [--version X|vX]` (regras 53-60, URLs, só `sha256sum`, recusa de symlink, `already up to date`, temporário na pasta do executável); `uninstall [--purge] [-y|--yes]` (o que é mantido, pergunta do `--purge` e logout das contas não adotadas, symlinks mantêm o alvo, `~/.claude`, `~/.claude.json` e diretórios adotados nunca são tocados, lembrete do rc); o `update` precisa de `curl` ou `wget` e de `sha256sum`.
- **Manual checks:** numa instalação real, `claude-pm update` contra uma release de verdade e a pergunta interativa `Log out of N accounts and delete ... [y/N]` num TTY; no CI bash 3.2, as regex em variável e `BASH_REMATCH` do `cmd_update`.

### Task 12 - `install.sh` (done)

- **Files:** `install.sh` (novo, 755), `test/cases/install.sh` (novo, 33 casos: instalação, dicas, truncamento, regra 68 pelo arquivo e por `bash -c "$(cat ...)"`), `test/cases/portability.sh` (o `install.sh` é sempre verificado; o teste de igualdade do `check_platform` falha se o `install.sh` não existir)
- **Decisions:**
  - `check_platform` é a primeira instrução do `main` e tem o corpo idêntico byte a byte ao do CLI; `download` e `release_version` com a mesma lógica do CLI; fora do `main`, só constantes e funções; `main "$@"` na última linha.
  - Erros: `CLAUDE_PM_BIN_DIR` relativo sai com 2 e `CLAUDE_PM_BIN_DIR must be an absolute path`; ferramentas ausentes dão `install needs curl or wget` e `install needs sha256sum`, antes do `mkdir`; checksum errado dá `checksum mismatch; nothing was installed`.
  - Instalação sobre symlink: `Installed claude-pm X to <path> (replaced the symlink to <alvo>; the target was not changed)`.
  - Dica de `PATH` (stdout): `<dir> is not in your PATH.`, `Add this line to ~/.bashrc:` (ou `~/.zshrc`) e a linha `export`; no fish, `fish_add_path`; outros shells, `your shell's startup file`. Diretório dentro do HOME aparece como `$HOME/...`.
  - Dica de `init` (stdout): `eval "$(claude-pm init <shell>)"` (fish: `claude-pm init fish | source`) e uma linha sobre `--wrapper`.
  - Mesma versão (`already installed`) retorna antes das dicas.
- **Assumptions:**
  - As dicas vão para o stdout (a spec diz "mostra", sem fluxo).
  - O `install.sh` não confere se a versão baixada é a pedida.
  - Um script cortado de forma que só `main` sobre na última linha ainda rodaria o `main` sem argumentos; o teste de truncamento corta em 10%, 25%, 50%, 75% e logo antes da última linha.
- **Approved scope:** nenhum.
- **Migrations / env vars:** `CLAUDE_PM_BIN_DIR` (absoluto, padrão `~/.local/bin`), `CLAUDE_PM_VERSION` (`X.Y.Z` ou `vX.Y.Z`).
- **Docs pending:** README: instalação com `curl | bash` pela URL raw da tag e forma de baixar e ler o `install.sh` antes; `CLAUDE_PM_BIN_DIR` e `CLAUDE_PM_VERSION`; requisitos (`curl` ou `wget`, `sha256sum`, Linux ou WSL); dicas de `PATH` e de `init`.
- **Manual checks:** `curl -fsSL <url raw> | bash` real depois da primeira tag.

### Task 13 - Workflow de CI, imagem `bash:3.2` e release (partial)

- **Files:** `.github/workflows/ci.yml` (novo: gatilhos, permissões, jobs `lint`, `test`, `test-bash-3.2` e `release`), `test/docker/bash-3.2.Dockerfile` (novo, base fixada por digest)
- **Decisions:**
  - Valores fixados em 2026-12-15:
    - `bash:3.2`: índice `sha256:c96e207d53f6a1cd1758e53319fb534940b0715547f0db50b498e36db743015a` (OCI image index);
    - shellcheck `v0.12.0`: o asset é `.tar.xz`; sha256 de `shellcheck-v0.12.0.linux.x86_64.tar.xz` = `28827970d4166f58329182a0593f506ea54b40e34f18414ff43392baff9dc754`; extraído com `tar -xJf` em `RUNNER_TEMP`, que entra no `GITHUB_PATH`;
    - `actions/checkout` `v7.0.1`: commit `3d3c42e5aac5ba805825da76410c181273ba90b1` (tag leve).
  - O job `release` define `permissions: contents: write` no próprio job, substituindo o `read` do topo.
  - Limpeza do rascunho: trap EXIT no passo de verificação e publicação; qualquer falha depois da criação apaga o rascunho, e a tag nunca é tocada.
  - A versão lida pelo `sed` e a saída de `bash bin/claude-pm --version` são comparadas com a tag.
- **Assumptions:**
  - `on.push.branches: ['**']` junto com `tags: ['v*']`.
  - `gh release download --dir verify` equivale ao download para `verify/` da spec.
- **Approved scope:** consultas de leitura com `curl` ao registry do Docker Hub (`auth.docker.io`, `registry-1.docker.io`), ao `api.github.com` e às releases do `github.com` (tarball baixado no scratchpad para o `sha256sum`), aprovadas pelo usuário em 2026-12-15 porque o `docker` e o `gh` não estão instalados. O `docker build` não rodou: o Docker não está instalado e não será.
- **Migrations / env vars:** `SHELLCHECK_VERSION` e `SHELLCHECK_SHA256` no `env` do workflow.
- **Docs pending:** o `README.md` precisa existir antes da primeira tag `v*` e conter `raw.githubusercontent.com/pedrohrb7/claude-pm/<tag>/install.sh` (regra 54), senão o job `release` falha de propósito antes de criar algo; README: processo de CI e release e os comandos locais da imagem do bash 3.2.
- **Pendente (por isso partial):** o `docker build` da imagem, o parse do YAML e o `actionlint` não rodaram localmente (ferramentas ausentes); os jobs verdes num PR dependem de um push. Os 5 blocos `run` extraídos passaram em `bash -n` e `shellcheck -S style`.
- **Notes:** na primeira tentativa, antes da aprovação, o agente fez 2 consultas de leitura ao `api.github.com`, que o hook registrou como desvio; ele parou e pediu escopo.

### Revisão (code-reviewer + security-reviewer)

- **Achados corrigidos:**
  - S1 (segurança, média): um `.claude-account` que é symlink nunca é lido (aviso `ignoring .claude-account at <path>: symlinks are not allowed`) e cai para a próxima regra; o conteúdo de um pin inválido nunca é impresso (`invalid account name in <path>`), também no `doctor`.
  - S2 (segurança, média): `pin` recusa um `.claude-account` que é symlink (exit 1, nada é escrito) e grava via `mktemp` no `$PWD` + `mv -f`.
  - P1 (decisão do usuário): `adopt` recusa o `$HOME` e qualquer diretório que contenha o `~/.claude` (exit 1), comparando caminhos canônicos.
  - C1: o rodapé do `list` e o `RES_ERROR` usam o mesmo texto (`from config <file> line N`); o erro de `default` inexistente sai uma vez só.
  - C2: pin ilegível é verificado com `[ -r ]` e avisa `cannot read <path>`.
  - C3: `install.sh` usa `${HOME:-}` na dica de `PATH` (não quebra sem `HOME` com `CLAUDE_PM_BIN_DIR`).
  - C4: o job `release` cria, verifica e publica num passo só, sob o mesmo trap de limpeza do rascunho.
  - C5: `reset_env` remove `BASH_ENV`, `ENV`, `CDPATH`, `ZDOTDIR`; `env_probe_sh` roda o zsh com `-f`.
  - C6: removido o `disable=SC2034` global do `bin/claude-pm`.
- **Mantido (decisão do usuário):** um pin válido num repositório clonado continua escolhendo a conta (spec, seção 14); vai para as Limitations do README; um passo de "trust" fica para uma versão futura.
- **Approved scope:** `test/cases/doctor.sh` (asserção do aviso de pin inválido) e `test/cases/install.sh` (teste de regressão do C3), aprovados pelo usuário em 2026-12-15.
- **Questões abertas para o primeiro push:** confirmar o SHA do `actions/checkout`; `gh release download` de um rascunho depende do fallback do `gh`; `${PATH/"$old"/"$dir"}` em `sandbox_without` depende da remoção de aspas na substituição no bash 3.2 (o job 3.2 mostra).
- **Docs pending:** README/help: `adopt` também recusa `$HOME` e diretórios que contêm `~/.claude`; `pin` recusa `.claude-account` em symlink; `.claude-account` em symlink é ignorado com aviso.

## Run 2026-12-16

### Task 13 - Workflow de CI, imagem `bash:3.2` e release (partial)

- **Files:** `.github/workflows/ci.yml`
- **Decisions:** o primeiro push falhou na validação do GitHub (`The identifier 'test-bash-3.2' is invalid`: IDs de job não aceitam ponto). O ID do job passou a ser `test-bash-3_2`, com `name: test-bash-3.2`, então o nome do check no GitHub continua `test-bash-3.2` (é esse nome que uma proteção de branch exige). `release.needs` passou a `[lint, test, test-bash-3_2]`. Nenhum outro identificador inválido no workflow, numa leitura manual.
- **Assumptions:** nenhuma.
- **Approved scope:** nenhum.
- **Migrations / env vars:** nenhuma.
- **Docs pending:** a spec (seção 13, linha do job `release`) ainda mostra `needs: [lint, test, test-bash-3.2]`; o ID real é `test-bash-3_2`.
- **Pendente:** um novo push precisa confirmar que o workflow é aceito e que os jobs passam.

### Task 13 - Workflow de CI, imagem `bash:3.2` e release (done)

- **Verificação:** o usuário confirmou em 2026-12-16 que o workflow rodou com sucesso depois da correção do ID do job. Como os jobs `test` e `test-bash-3.2` rodam com `CLAUDE_PM_TEST_STRICT=1` (um teste pulado vira falha) e o `test-bash-3.2` com `CLAUDE_PM_TEST_REQUIRE_BASH=3` (aborta fora do bash 3), o verde cobre o `0 skipped`, o bash 3.2 e o `docker build` da imagem. O job `release` só roda em tags `v*` e ainda não rodou.

### Fechamento (2026-12-16)

- Branch `feat/claude-pm-v1` mergeada no `main` (PR #1), com o CI verde.
- Spec: seção 13 corrigida para o ID real do job (`test-bash-3_2`, nome exibido `test-bash-3.2`).
- Plano: as menções ao `SPEC.md` da raiz passaram para o passado (removido em 2026-12-15, regra 67 cumprida).
- `test/lib.sh` e `test/cases/launch.sh`: diretivas locais `# shellcheck disable=` com o motivo, para as notas de nível info que são propositais (SC2016 em `test/lib.sh:21` e em 3 linhas `sh -c` de `launch.sh`; SC2329 na função `claude()`). Nenhuma mudança de comportamento; isso substitui o refactor que ia para o backlog.

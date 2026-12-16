# claude-pm v1 - especificação técnica

- **Date:** 2026-12-15
- **Status:** Implemented
- **Plan:** [plan.md](plan.md)
- **Implementation log:** [log.md](log.md)
- **Revisão:** 2026-12-15 - atualizada a partir do plano revisado: a v1 é só Linux e WSL. Saíram o runner macOS, as ferramentas BSD, o fallback `shasum`, a sintaxe BSD do `script`, o `~/.bash_profile` no Darwin e o aviso do Keychain. Entraram o job do CI com a imagem `bash:3.2` e a recusa de plataforma da regra 68.

## Summary

O repositório ainda não tem código. Esta spec cobre todas as entregas da v1, que roda só no Linux e no WSL:

- o CLI `bin/claude-pm`, um único script bash compatível com o bash 3.2, que usa as ferramentas GNU/coreutils e prefere a forma POSIX quando ela é simples (regra 64), e que recusa rodar fora do Linux (regra 68);
- a suíte de testes em bash puro (`test/run.sh`, `test/lib.sh`, `test/cases/*.sh`), que roda o CLI num `PATH` isolado;
- o instalador `install.sh`, com a mesma recusa de plataforma;
- o workflow `.github/workflows/ci.yml` e a imagem de teste `test/docker/bash-3.2.Dockerfile`: `shellcheck`, a suíte com o bash do runner Linux e a mesma suíte com o bash 3.2 da imagem oficial `bash:3.2`, e, num push de tag, a release com verificação antes de publicar.

O `README.md` e o `LICENSE` são escritos pelo `docs-writer` no fim do `/implement`, a partir da seção [Documentação](#documentação). O `SPEC.md` antigo foi removido da raiz em 2026-12-15, com a aprovação desta spec e o sim do usuário (regra 67); o histórico do git o preserva.

Todas as tasks usam `Stack: shell`, o agente de stack para bash e para o código zsh e fish que o script emite.

## Background

- **Regras.** Esta spec implementa o [plano](plan.md), regras 1 a 68. Os números entre parênteses (por exemplo, "regra 25") se referem a ele. O `SPEC.md` antigo (já removido, disponível no histórico do git) era histórico: onde conflitava com o plano, valia o plano. Dele, esta spec reaproveita só a leitura dos argumentos, os casos de teste, os detalhes de `share`, `adopt` e `remove` e as armadilhas do `set -e`.
- **Decisões de 2026-12-15, depois do plano:**
  - Layout: `bin/claude-pm`, `install.sh` na raiz, `test/run.sh`, `test/lib.sh`, `test/cases/<área>.sh`, `test/docker/bash-3.2.Dockerfile`, `.github/workflows/ci.yml`, `README.md` e `LICENSE`.
  - bash 3.2 garantido por um job próprio no CI, que roda a suíte dentro de uma imagem construída sobre a `bash:3.2` oficial, com as ferramentas GNU instaladas, como usuário comum e sem rede. Dentro dela, o sandbox de `PATH` aponta o `bash` para `/usr/local/bin/bash`, e `CLAUDE_PM_TEST_REQUIRE_BASH=3` confere a versão.
  - CI só em runner Linux (`ubuntu-24.04`): jobs `lint`, `test` e `test-bash-3.2`, mais `release` nas tags. zsh e fish nos dois jobs de teste, com `CLAUDE_PM_TEST_STRICT=1` (nenhum teste pode ser pulado). `shellcheck` numa versão fixa, baixado com sha256 conferido.
  - `Stack: shell` em todas as tasks.
  - O `CLAUDE.md` da raiz declara as suítes `cli` (`bash test/run.sh`) e `lint` (`shellcheck -S warning ...`), as duas com gate `task`, e declara que não há runtime local.
  - Primeira release: `1.0.0` (decisão do usuário em 2026-12-15).
  - Nenhuma suíte do bash 3.2 no `CLAUDE.md` da raiz (decisão do usuário em 2026-12-15): o job `test-bash-3.2` do CI é o gate, e o comando local fica só no README.
- **Fatos do Claude Code que a implementação assume** (do `SPEC.md` antigo, conferidos com o Claude Code 2.1.345 no Linux, e da documentação oficial citada no plano):
  - Com `CLAUDE_CONFIG_DIR`, o `.claude.json` fica dentro do diretório. Sem a variável, fica em `~/.claude.json`.
  - No Linux, o login fica em `.credentials.json` (modo 0600) dentro do `CLAUDE_CONFIG_DIR`, e os dados da conta em `.claude.json` -> `oauthAccount.emailAddress` e `oauthAccount.organizationName`.
  - Existem `claude auth login`, `claude auth logout` e `claude auth status --text`. Este último sai com 1 quando não há login.
- **Ambientes do CI** (consultados em 2026-12-15):
  - Runner `ubuntu-24.04`: Bash 5.2.21, `shellcheck` 0.9.0 e Docker, sem zsh e sem fish. Fonte: [Ubuntu 24.04 Readme](https://raw.githubusercontent.com/actions/runner-images/main/images/ubuntu/Ubuntu2404-Readme.md).
  - Imagem oficial `bash:3.2`: Alpine 3.25, bash 3.2.57 compilado em `/usr/local/bin/bash`, sem `/bin/bash`. As outras ferramentas são as do BusyBox, e o `ENTRYPOINT` é um `docker-entrypoint.sh` que repassa o comando. Fontes: [Docker Hub - bash](https://hub.docker.com/_/bash) e [Dockerfile da 3.2](https://github.com/tianon/docker-bash/blob/master/3.2/Dockerfile).
  - Pacotes do Alpine usados na imagem de teste: `coreutils`, `findutils`, `grep`, `sed`, `procps-ng` (traz `/bin/ps`), `util-linux-misc` (traz `/usr/bin/script`), `zsh` e `fish`. Fonte: [Alpine packages](https://pkgs.alpinelinux.org/contents).

## Design

### 1. Arquivos do repositório

| Caminho | Conteúdo | Task |
|---|---|---|
| `bin/claude-pm` | O CLI. Modo 755, shebang `#!/usr/bin/env bash`. | 1 a 11 |
| `install.sh` | Instalador, servido pela URL raw da tag. | 12 |
| `test/run.sh` | Runner: descobre e roda os casos e imprime `N passed, M failed, K skipped`. | 1 |
| `test/lib.sh` | Sandbox de `PATH`, `claude`/`curl`/`wget`/`uname` falsos, asserts e helpers. | 1, ampliado depois |
| `test/cases/<área>.sh` | Um arquivo por área: `cli`, `platform`, `portability`, `config`, `accounts`, `resolve`, `launch`, `share`, `remove`, `env`, `init`, `doctor`, `update`, `uninstall`, `install`. | a task da área |
| `test/docker/bash-3.2.Dockerfile` | Imagem do job `test-bash-3.2` (seção 13). | 13 |
| `.github/workflows/ci.yml` | Lint, testes e release. | 13 |
| `README.md`, `LICENSE` | Escritos pelo `docs-writer` (seção [Documentação](#documentação)). | fora das tasks |

### 2. Estrutura do `bin/claude-pm`

- **Cabeçalho:** `set -euo pipefail` e uma linha de versão no formato exato `readonly VERSION="X.Y.Z"`. O `update`, o `install.sh`, os testes e o CI leem a versão com `sed -n 's/^readonly VERSION="\([0-9][0-9.]*\)"$/\1/p'`, sem executar o arquivo. A primeira versão é `1.0.0`, decidida pelo usuário em 2026-12-15.
- **Funções e `main`:** todo o código fica em funções, e a última linha do arquivo é `main "$@"`. Fora das funções, só há `set -euo pipefail` e atribuições `readonly` de constantes, sem substituição de comando. Assim o bash lê o arquivo inteiro antes de executar, nada roda antes da checagem de plataforma, e um `update` ou `uninstall` que troca ou apaga o arquivo em uso não corrompe a execução.
- **Seções, nesta ordem:**
  1. constantes: `VERSION`, `RELEASES_URL="https://github.com/pedrohrb7/claude-pm/releases"`, a regex de nome, as listas de nomes reservados, de itens do `share` e de variáveis de credencial;
  2. plataforma: `check_platform` (abaixo);
  3. saída: `setup_colors`, `err`, `warn`, `info`, `die <código> <msg>`;
  4. caminhos: `xdg_base`, `canon_path`, `tilde`, `init_paths`;
  5. `config`: `config_load`, `config_set_default`, `config_unset_default`, `resolve_link_target`;
  6. nomes e contas: `is_valid_name`, `is_reserved`, `account_kind`, `account_dir`, `list_account_names`, `read_login`;
  7. resolução: `find_pin`, `resolve_account`, `resolve_named`;
  8. execução: `prepare_launch`, `warn_credentials`, `launch_claude`;
  9. um `cmd_<nome>` por comando;
  10. geradores do `init`: `init_bash`, `init_zsh`, `init_fish`;
  11. `main`, o dispatch.
- **Estado global:** variáveis em maiúsculas (`CONFIG_DIR`, `CONFIG_FILE`, `DATA_DIR`, `ACCOUNTS_DIR`, `SELF`, `RES_*`, `PASS`), definidas uma vez por `init_paths` e pelas funções de resolução. Sem arrays associativos. Funções que precisam devolver mais de um valor gravam em variáveis globais com prefixo; o bash 3.2 não tem `declare -n`.
- **`SELF`:** é o caminho do executável em uso. Vem de `$0`, calculado no início de `main`, logo depois de `check_platform` e antes de qualquer `cd`. Sem `/`, vem de `type -P`. Relativo, ganha o prefixo `$PWD`. Nunca é canonicalizado, porque o `update` e o `uninstall` precisam saber se `SELF` é um symlink.

**Plataforma (regra 68).**

- **Onde:** `check_platform` é a primeira instrução de `main`, antes de `SELF`, da checagem de `HOME`, de `setup_colors`, de `init_paths` e da leitura dos argumentos. Por isso vale para todo comando, inclusive `help`, `--version`, `update`, `uninstall`, `__accounts` e um comando desconhecido (que sai com 1, não com 2). O `install.sh` tem a mesma função, com o mesmo corpo, como primeira instrução do seu `main` (seção 10).
- **Detecção:** `uname -s`, procurado no `PATH`. Esse é o ponto que os testes simulam com o `uname` falso (seção 12). O CLI não lê nenhuma variável de teste.
- **Código** (o corpo é o contrato; `portability.sh` confere que é igual nos dois scripts):

  ```bash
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
  ```

- **Mensagens exatas** (stderr, sem cor, porque roda antes de `setup_colors`; stdout vazio):

  | `uname -s` | stderr | Saída |
  |---|---|---|
  | `Linux` (inclusive no WSL) | nada; o comando segue | a do comando |
  | `Darwin` | `claude-pm: error: macOS not supported yet; claude-pm runs on Linux and WSL only` | 1 |
  | qualquer outro, por exemplo `FreeBSD`, `MINGW64_NT-10.0`, `CYGWIN_NT-10.0` | `claude-pm: error: unsupported operating system '<nome>'; claude-pm runs on Linux and WSL only` | 1 |
  | vazio, `uname` com falha ou ausente | a mesma mensagem genérica, com `'unknown'` | 1 |

- **Efeitos:** nenhum. Antes da checagem não há `mkdir`, `mktemp`, leitura de `config`, chamada ao `claude` nem download. O nome devolvido pelo `uname` é impresso sem caracteres de controle.

**Regras de portabilidade.** `test/cases/portability.sh` confere as proibidas de forma estática.

| Proibido | Usar |
|---|---|
| bash 4 ou mais novo: `declare -A`, `mapfile`, `readarray`, `declare -n`/`local -n`, `${v,,}`, `${v^^}`, `${v@Q}`, `[[ -v v ]]`, `${a[-1]}`, `;&`, `;;&`, `\|&`, `&>>`, `coproc`, `globstar`, `lastpipe`, `wait -n`, `compopt` | variáveis com prefixo, `while IFS= read -r`, `${v+x}`, `${a[${#a[@]}-1]}`, `2>&1 \|`, `>>f 2>&1` |
| extensão GNU com forma POSIX simples (regra 64): `realpath`, `readlink -f`/`-e`/`-m`, `sed -i`, `stat`, `grep -P`, `date +%N`, `xargs -r`, `find -printf`, `sort -V`, `mktemp` sem template | `cd -P`/`pwd -P`, arquivo temporário + `mv`, `ls -ld` (só nos testes), `grep -E`, `mktemp "<dir>/.nome.XXXXXX"` |

A regra vale para `bin/claude-pm` e `install.sh`. O harness de testes também roda com o bash 3.2, então a primeira linha da tabela vale para ele; a segunda, não, porque o harness pode usar as ferramentas GNU do Linux.

**Armadilhas com `set -euo pipefail`**, obrigatórias no código e nos testes:

- **Array vazio:** `"${a[@]}"` com `set -u` derruba o bash antes do 4.4. Sempre `${a[@]+"${a[@]}"}`.
- **Fim de função:** não termine uma função com `[ cond ] && cmd`. Use `if` ou `return 0`.
- **`local` com atribuição:** `local x=$(cmd)` esconde o código de saída. Declare e atribua em linhas separadas quando o código importa.
- **Aritmética:** `((i++))` retorna 1 quando `i` é 0. Use `i=$((i + 1))`.
- **`grep` sem resultado num pipe:** derruba o script. Use `|| true`.
- **Regex:** sempre numa variável (`[[ $n =~ $NAME_RE ]]`). A partir do 3.2, a regex entre aspas é comparada como texto literal.
- **Variável não exportada** ou sem argumento: `${VAR:-}`, `${1:-}`.

**Ferramentas externas permitidas no CLI.** É a lista que monta o sandbox dos testes. Um acréscimo precisa estar no coreutils (ou ser `grep`, `sed`, `ps`) e ser usado só com opções POSIX, salvo justificativa nesta spec (regra 64):

- sempre: `cat`, `chmod`, `grep`, `ln`, `mkdir`, `mktemp`, `mv`, `ps`, `readlink` (sem flags), `rm`, `sed`, `tr`, `uname`;
- só no `update` e no `install.sh`: `curl` ou `wget`, e `sha256sum`;
- em tempo de execução, o `claude`.

O resto é feito com recursos do bash: `${v%/*}` no lugar de `dirname`, `${v##*/}` no lugar de `basename`, `read` para ler arquivos.

**Saída e cores (regra 48):**

- **Prefixos** (os mesmos no CLI e no `install.sh`):

  | Tipo | Formato |
  |---|---|
  | Erro | `claude-pm: error: <msg>` |
  | Aviso | `claude-pm: warning: <msg>` |
  | Banner | `[claude-pm] account: <nome>` |

- **Destino:** erros e avisos vão para o stderr.
- **Cores:** `setup_colors` decide por fd (1 e 2). Há cor só quando o fd é TTY (`[ -t N ]`), `NO_COLOR` está vazia e `TERM` é diferente de `dumb`. Erro e `FAIL` em vermelho, aviso e `warn` em amarelo, `ok` em verde.
- **Dados lidos de arquivos:** e-mail e organização vindos do `.claude.json` são impressos sem caracteres de controle (`${v//[[:cntrl:]]/}`).

### 3. Caminhos e armazenamento (regras 1 a 7)

| Item | Valor | Como |
|---|---|---|
| Base de config | `$XDG_CONFIG_HOME`, ou `$HOME/.config` se a variável estiver vazia ou não começar com `/` | `xdg_base XDG_CONFIG_HOME .config` |
| Base de dados | `$XDG_DATA_HOME`, ou `$HOME/.local/share`, com a mesma regra | `xdg_base XDG_DATA_HOME .local/share` |
| `CONFIG_DIR` / `CONFIG_FILE` | `<base config>/claude-pm` / `.../config` | caminho lógico, sem canonicalizar |
| `DATA_DIR` | `canon_path "<base dados>/claude-pm"` | canônico, calculado uma vez em `init_paths` (regra 3) |
| `ACCOUNTS_DIR` | `$DATA_DIR/accounts` | |
| Conta normal | `ACCOUNTS_DIR/<nome>/`, diretório real, modo 700 | `add` |
| Conta adotada | `ACCOUNTS_DIR/<nome>`, symlink para o caminho canônico do diretório | `adopt` |
| Pin | `.claude-account` com `<nome>\n` | `pin` |
| `main` | `$HOME/.claude`, sem `CLAUDE_CONFIG_DIR` | nunca criado nem alterado |

- **`HOME`:** vazia ou ausente, todo comando sai com 1 (`HOME is not set`), depois da checagem de plataforma.
- **`canon_path <p>`:** sobe de `p` até o primeiro ancestral que existe, roda `cd -P -- "$ancestral" && pwd -P` num subshell e acrescenta o resto do caminho. Funciona para um diretório que ainda não existe, que é o equivalente POSIX de `realpath -m`.
- **`account_dir <nome>`:** devolve `(cd -P -- "$ACCOUNTS_DIR/$nome" && pwd -P)`. Isso dá o alvo real tanto da conta normal quanto da adotada (regras 3 e 5) e falha quando o alvo de uma adotada sumiu.
- **`account_kind <nome>`:** devolve `none`, `dir` (diretório e não symlink), `adopted` (symlink para diretório), `broken` (symlink sem alvo) ou `other` (arquivo comum, por exemplo). `other` é tratado como inexistente e o `doctor` avisa.
- **`list_account_names`:** percorre `"$ACCOUNTS_DIR"/*` (o glob já sai ordenado), mantém só nomes válidos e não reservados, de qualquer tipo menos `none` e `other`, e ignora o resto em silêncio. Quem avisa sobre entradas ignoradas é o `doctor`.
- **Criação** (`ensure_data_dir`, só em `add` e `adopt`):
  - `mkdir -p` da base de dados;
  - `mkdir -m 700` de `DATA_DIR` e de `ACCOUNTS_DIR`, quando faltam;
  - em cada conta nova, `mkdir -m 700 -- "$ACCOUNTS_DIR/$nome"`.

  Pelo POSIX, o `-m` vale só para o último componente, por isso cada nível é criado separadamente. Nenhum comando de leitura (`run`, `list`, `which`, `doctor`) cria nada.
- **`tilde <p>`:** mostra `~/...` quando `p` começa com `$HOME/` ou com o `HOME` canônico.
- **Variáveis reconhecidas (regra 6):** `XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `CLAUDE_PM_ACCOUNT`, `NO_COLOR` e `TERM` no CLI; `CLAUDE_PM_BIN_DIR` e `CLAUDE_PM_VERSION` no `install.sh`. O `CLAUDE_PM_HOME` é ignorado. Os testes usam variáveis `CLAUDE_PM_TEST_*` e `FAKE_*` só no harness e nos mocks, e o CLI nunca as lê.
- **Tokens (regra 7):** o CLI nunca abre `.credentials.json` nem chama `security`. O teste estático de `portability.sh` confere isso.

### 4. Arquivo `config` (regras 8 a 13)

**Leitura (`config_load`):**

- Roda uma vez por execução e só quando a resolução chega à regra 3 ou quando o comando mostra a conta padrão (`list`, `which`, `doctor`, `use`, `remove`).
- Lê com `while IFS= read -r line || [ -n "$line" ]`, que aceita uma última linha sem `\n`, e conta as linhas.
- Remove das pontas os caracteres de `[[:space:]]`, que incluem `\r`, só com expansões do bash.
- Ignora linhas vazias e linhas que começam com `#` depois do trim.
- Divide no primeiro `=` e faz o trim da chave e do valor.
- Uma linha sem `=` gera `warning: <config>:<n>: ignoring line without '='`. Uma chave diferente de `default` gera `warning: <config>:<n>: unknown key '<k>'`.
- `default` repetida: vale a última ocorrência, guardada em `CONFIG_DEFAULT` e `CONFIG_DEFAULT_LINE` (regra 10).
- Um valor fora da regex gera `warning: <config>:<n>: invalid account name '<v>', ignoring` e é descartado (regra 24).
- O arquivo nunca é executado (sem `source` nem `eval`).

**Escrita (`config_set_default <nome>` e `config_unset_default`):**

1. `resolve_link_target "$CONFIG_FILE"` segue a cadeia de symlinks com `readlink` sem flags, até 40 saltos. Um alvo relativo é resolvido contra a pasta do link. Mais de 40 saltos é erro 1. O resultado é o arquivo real a editar (regra 12).
2. Cria a pasta do alvo com `mkdir -p` quando falta (regra 11).
3. Gera o conteúdo novo num `mktemp "<pasta do alvo>/.config.XXXXXX"`, linha a linha:
   - `set`: a primeira linha cuja chave (com trim) é `default` vira `default=<nome>`, as outras linhas `default` são descartadas, e as demais ficam iguais, na mesma ordem. Sem nenhuma `default`, acrescenta `default=<nome>` no fim, garantindo antes o `\n` final da última linha.
   - `unset`: descarta todas as linhas `default`.
4. `chmod` do temporário para `0666 & ~umask` (o modo de um arquivo criado normalmente) e `mv -f` por cima do alvo. O symlink fica intacto.
5. Um erro de escrita sai com 1, mostra o caminho e apaga o temporário (`trap` local).

Nenhum comando escreve outra chave (regra 13).

### 5. Nomes de conta (regras 14 a 16)

- `NAME_RE='^[abcdefghijklmnopqrstuvwxyz0123456789][abcdefghijklmnopqrstuvwxyz0123456789_-]{0,39}$'`. As letras vêm enumeradas de propósito: `[a-z]` pode casar maiúsculas em locales UTF-8, e o script não muda `LC_ALL`, porque a variável vazaria para o `claude`.
- `is_reserved` usa um `case` com `main`, `run`, `add`, `adopt`, `login`, `logout`, `status`, `list`, `ls`, `use`, `pin`, `unpin`, `which`, `current`, `env`, `exec`, `share`, `remove`, `rm`, `doctor`, `init`, `update`, `uninstall`, `help` e `__accounts`.
- Um nome novo (`add`, `adopt`) inválido ou reservado sai com 2. Um nome que já existe (qualquer tipo menos `none`) sai com 1.
- Um nome explícito em comando que usa uma conta existente (`run`, `use`, `pin`, `env`, `exec`, `share`, `remove`, `which`, `login`...) sai com 2 se for inválido. Válido e inexistente, sai com 1 (`account 'x' does not exist (see: claude-pm list)`). `main` é aceito onde o plano permite.

### 6. Dispatch e leitura de argumentos (regras 17 a 21)

`main`, depois de `check_platform`, de `SELF`, da checagem de `HOME` e de `init_paths`:

| Primeiro argumento | Ação |
|---|---|
| nenhum | `cmd_run` sem argumentos |
| `-h`, `--help`, `help` | `cmd_help`, saída 0 |
| `--version` | imprime `claude-pm <VERSION>`, saída 0 |
| outro que começa com `-` | `cmd_run "$@"` (regra 19) |
| subcomando ou alias | `cmd_<subcomando> "${@:2}"` |
| `__accounts` | `cmd_accounts` |
| nome válido com `account_kind` diferente de `none` e de `other` | `cmd_run "$@"` (atalho, regra 20) |
| qualquer outro | `die 2 "unknown command or account: '<arg>' (see: claude-pm help, claude-pm list)"`, sem chamar o `claude` (regra 21) |

`parse_account_args` é usado por `run`, `login`, `logout` e `status`. Ele grava `ARG_NAME`, que pode ficar vazio, e o array global `PASS`:

1. Se `$1` existe e não começa com `-`, ele é `ARG_NAME`, e o `shift` acontece.
2. Se o próximo argumento é `--`, ele é removido uma vez.
3. Todo o resto vai para `PASS`, sem interpretação.

Exemplos:

| Comando | `ARG_NAME` | `PASS` |
|---|---|---|
| `run work --continue` | `work` | `--continue` |
| `run work -- --continue` | `work` | `--continue` |
| `run -- -p "a b"` | vazio | `-p`, `a b` |
| `run --continue` | vazio | `--continue` |

Os outros comandos aceitam só as opções listadas na seção 8. Uma opção desconhecida ou um argumento a mais sai com 2 e mostra a linha de uso do comando.

### 7. Resolução da conta (regras 22 a 27)

`resolve_account` (sem nome explícito) grava:

| Variável | Valores |
|---|---|
| `RES_NAME` | o nome resolvido |
| `RES_SOURCE` | `pin`, `env`, `config` ou `fallback` |
| `RES_ORIGIN` | o caminho do `.claude-account`, `CLAUDE_PM_ACCOUNT` ou `<config>:<linha>` |
| `RES_ERROR` | vazia, ou a mensagem de conta inexistente |

1. **Pin:** `find_pin` parte de `$PWD` (o caminho lógico, o que o usuário vê) e sobe com `${d%/*}` até `/`, sem processos externos. No primeiro `.claude-account` que é arquivo comum, lê a primeira linha com `read` e faz o trim.
   - Vazio ou fora da regex: `warning: <caminho>: invalid account name '<v>', ignoring` e a busca segue para a próxima regra, sem subir mais pastas.
   - Válido: a resolução termina.
2. **Variável:** `CLAUDE_PM_ACCOUNT` não vazia, com trim. Inválida, gera aviso e é ignorada.
3. **Config:** `config_load` e `CONFIG_DEFAULT`.
4. **Fallback:** `main`.

- **Conta inexistente:** um nome válido diferente de `main` com `account_kind` igual a `none` ou `other` grava em `RES_ERROR` `account '<n>' from <origem> does not exist`. A origem é, por exemplo, `pin /p/.claude-account`, `CLAUDE_PM_ACCOUNT` ou `<config> line 3`.
  - `run`, `login`, `logout`, `status`, `env` e `exec` saem com 1 (regra 25).
  - `list`, `which` e `doctor` mostram o problema e não saem por isso.
- **Conta adotada sem alvo** (`broken`): os comandos que iniciam processos saem com 1 com `adopted directory for '<n>' is missing: <alvo>`.
- **`resolve_named <nome>`:** valida o nome explícito pelas regras da seção 5 e grava `RES_SOURCE=argument`.

**`prepare_launch <nome>`.** É usado por `run`, `login`, `logout`, `status` e `exec`.

1. **Regra 27:** se `CLAUDE_CONFIG_DIR` não está vazia e `CLAUDE_PM_ACCOUNT` está vazia, avisa sempre, mesmo fora de TTY: `warning: ignoring CLAUDE_CONFIG_DIR=<valor> set outside claude-pm; using account '<n>'`.
2. **Regra 49:** `warn_credentials` avisa uma vez por variável definida e não vazia: `CLAUDE_CODE_OAUTH_TOKEN`, `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_API_KEY`, `ANTHROPIC_PROFILE`, `CLAUDE_CODE_USE_BEDROCK`, `CLAUDE_CODE_USE_VERTEX` e `CLAUDE_CODE_USE_FOUNDRY`. A mensagem é `warning: <VAR> is set and takes precedence over the login of account '<n>'` e nunca mostra o valor. O `exec` também avisa, porque o processo filho herda as variáveis.
3. `export CLAUDE_PM_ACCOUNT=<n>`.
4. Para `main`, `unset CLAUDE_CONFIG_DIR`. Para as outras contas, `export CLAUDE_CONFIG_DIR="$(account_dir <n>)"` (regras 4 e 26).

**`launch_claude <args...>`:**

- Acha o `claude` com `type -P claude`. Isso procura só no `PATH` e ignora funções e aliases, inclusive um `claude` exportado com `export -f`.
- Se não achar, sai com 1 (`claude not found in PATH`).
- Se o stderr é TTY, mostra o banner.
- Termina com `exec "$claude" ${PASS[@]+"${PASS[@]}"}`. O builtin `exec` nunca executa funções, por isso a função `claude` do `init --wrapper` não entra em recursão (regra 46).

### 8. Comandos

Contrato de cada comando. "TTY" quer dizer que o aviso só aparece quando o fd é TTY. Fora do Linux, todos saem com 1 antes de qualquer outra coisa (regra 68, seção 2); a tabela descreve o comportamento no Linux.

| Comando | Argumentos | stdout | stderr | Saída |
|---|---|---|---|---|
| `run` | `[nome] [--] [args]` | o do `claude` | banner (TTY), avisos 27/49 | a do `claude`; 1 conta inexistente, adotada quebrada ou `claude` ausente; 2 nome inválido |
| atalho | `<conta> [args]` | igual a `run` | igual a `run` | igual a `run` |
| `add` | `<nome> [--share]` | `Created account '<n>' at <dir>`, os links (se `--share`) e `Next: claude-pm login <n>` | - | 0; 2 nome inválido ou reservado; 1 já existe ou sem escrita |
| `adopt` | `<nome> <dir>` | `Adopted <dir> as account '<n>'` e `Next: claude-pm login <n>` | - | 0; 2 nome; 1 diretório inexistente, `~/.claude`, dentro de `DATA_DIR`, já adotado (diz por qual conta), nome usado ou sem escrita |
| `login`, `logout`, `status` | `[nome] [--] [args]` | o do `claude` | como `run` | `exec claude auth login\|logout\|status --text` + args |
| `list`, `ls` | - | tabela (abaixo) | avisos de leitura | 0 sempre |
| `use` | `<nome>` | `Default account: <n> (<config>)` | - | 0; 2 sem nome ou inválido; 1 inexistente ou sem escrita |
| `pin` | `<nome>` | `Pinned <n> in <PWD>/.claude-account` | - | 0; 2; 1 inexistente ou sem escrita |
| `unpin` | - | `Removed <PWD>/.claude-account` | sem arquivo: `no .claude-account in <PWD>`, mais `the account here comes from <caminho>` se houver pin acima | 0; 1 sem arquivo |
| `which`, `current` | `[nome]` | bloco (abaixo) | - | 0, mesmo com o erro da regra 25; 1 nome explícito inexistente; 2 inválido |
| `env` | `<nome> \| --reset`, `[--shell sh\|fish]` | código de shell | dica de uso (TTY) | 0; 2 uso; 1 inexistente ou quebrada |
| `exec` | `<nome> [--] <cmd> [args]` | o do `cmd` | avisos 27/49 | a do `cmd`; 2 sem nome ou sem `cmd`; 1 inexistente ou `cmd` fora do `PATH` |
| `share` | `<nome>` | `Linked <item>` por item, ou `Nothing to share` | - | 0; 2 `main` ou inválido; 1 inexistente ou adotada |
| `remove`, `rm` | `<nome> [-y\|--yes]` | o que foi apagado ou mantido | pergunta `[y/N]`, avisos | 0, também ao cancelar; 2 `main` ou inválido; 1 inexistente ou sem escrita |
| `doctor` | - | relatório (abaixo) | - | 0; 1 se houver `FAIL` |
| `init` | `<bash\|zsh\|fish> [--wrapper]` | código de shell | dica de uso (TTY) | 0; 2 shell inválido ou opção desconhecida |
| `update` | `[--version X]` | versões | erros | 0; 1 rede, checksum, `sha256sum` ausente, versão inexistente, symlink ou sem escrita; 2 versão mal formada |
| `uninstall` | `[--purge] [-y\|--yes]` | o que foi removido e mantido | pergunta `[y/N]` (`--purge`), avisos | 0, também ao cancelar; 1 sem escrita; 2 `-y` sem `--purge` ou opção desconhecida |
| `help`, `-h`, `--help` | - | ajuda | - | 0 |
| `--version` | - | `claude-pm X.Y.Z` | - | 0 |
| `__accounts` | - | `main` e os nomes, um por linha | - | 0 |

**`add`:** depois de criar o diretório, chama a mesma função do `share` quando recebe `--share`.

**`adopt`:**

1. Valida o nome.
2. Exige `-d <dir>` e calcula `canon=$(cd -P -- <dir> && pwd -P)`.
3. Compara `canon` com `canon_path "$HOME/.claude"`, com `DATA_DIR` (igual a ele ou começando com `DATA_DIR/`) e com o `account_dir` de cada conta adotada.
4. `ensure_data_dir` e `ln -s -- "$canon" "$ACCOUNTS_DIR/<n>"`.

**`list`:** a coluna de marcadores tem 2 caracteres (`*` = padrão, `>` = usada aqui), e as larguras são calculadas em bash.

```
   ACCOUNT  LOGIN                    DIRECTORY
*  main     me@example.com (Acme)    ~/.claude
 > work     w@corp.com (Corp)        ~/.local/share/claude-pm/accounts/work
   client   (missing directory)      ~/dev/client-claude (adopted)

* default account (~/.config/claude-pm/config)   > used here: work (pin ~/repo/.claude-account)
```

- **LOGIN:** `read_login <arquivo>` usa `grep -o '"emailAddress"[[:space:]]*:[[:space:]]*"[^"]*"' || true` e `sed`, e faz o mesmo com `organizationName`.

  | Situação | LOGIN |
  |---|---|
  | Sem arquivo ou sem `"oauthAccount"` | `(not logged in)` |
  | Com `oauthAccount` e sem e-mail legível | `(unknown)` |
  | Arquivo ilegível | `(unreadable)` |
  | Adotada quebrada | `(missing directory)` |
  | Organização vazia | só o e-mail |

- **Rodapé:**
  - Só com `main`, o rodapé acrescenta `No accounts yet. Create one with: claude-pm add <name>`.
  - Com o erro da regra 25, o `>` não aparece em nenhuma linha, e o rodapé mostra `! <RES_ERROR>`.
  - Com uma `default` inexistente, o `*` não aparece, e o rodapé mostra o erro.

**`which`:**

```
account:   work
login:     w@corp.com (Corp)
source:    pin /home/u/repo/.claude-account
directory: /home/u/.local/share/claude-pm/accounts/work
```

- `source` pode ser `argument`, `pin <caminho>`, `CLAUDE_PM_ACCOUNT`, `config <arquivo> line <n>` ou `fallback`.
- Para `main`, a linha `directory` é `~/.claude (no CLAUDE_CONFIG_DIR)`.
- Com o erro da regra 25, mostra `account: <n> (does not exist)` e a origem, e sai com 0.

**`share` (regra 38):**

- Recusa `main` (2) e contas adotadas ou quebradas (1), antes de criar qualquer link.
- Para cada item da lista fixa (`CLAUDE.md`, `settings.json`, `keybindings.json`, `agents`, `commands`, `skills`, `output-styles`, `hooks`, `templates`), quando `-e "$HOME/.claude/<item>"` e o destino não existe (`! -e && ! -L`), roda `ln -s -- "$HOME/.claude/<item>" "<dir>/<item>"`.
- A origem é sempre `$HOME/.claude`, independente de `CLAUDE_CONFIG_DIR`. `plugins` nunca é compartilhado.

**`remove` (regra 39):**

- Aceita `-y`/`--yes` antes ou depois do nome.
- **Conta adotada ou quebrada:** `rm -f -- "$ACCOUNTS_DIR/<n>"`, que remove só o link, e `Removed account '<n>'; kept the adopted directory <alvo>`. Não pede confirmação.
- **Conta normal:**
  1. Sem `-y`, mostra `Delete account '<n>' and <dir>? [y/N] ` no stderr e lê uma linha do stdin (`read -r ans || ans=`). Só `y` ou `Y` confirma. Qualquer outra resposta, ou EOF, imprime `Cancelled` e sai com 0.
  2. Roda `( export CLAUDE_CONFIG_DIR=<dir> CLAUDE_PM_ACCOUNT=<n>; "$claude" auth logout )` como processo filho.
     - Uma falha gera `warning: logout failed for '<n>'`.
     - Sem `claude`, gera `warning: claude not found; skipped logout for '<n>'`.
  3. `rm -rf -- "${ACCOUNTS_DIR:?}/<n>"`. O `.credentials.json` da conta sai junto com o diretório.
- **Conta padrão:** se `CONFIG_DEFAULT` era essa conta, roda `config_unset_default` e avisa `'<n>' was the default account; the default is now main`.

**`doctor` (regras 50 a 52).** Uma linha por item, com `[ok]`, `[warn]` ou `[FAIL]`, nesta ordem:

1. `claude-pm <VERSION> (<SELF>)`.
2. **`claude`:** `ok` com o caminho e a saída de `claude --version`, ou `FAIL` quando falta.
3. **WSL:** quando `/proc/version` contém `icrosoft` ou `WSL_DISTRO_NAME` não está vazia, e o caminho do `claude` começa com `/mnt/`, dá `warn`: `this is the Windows claude; install Claude Code inside WSL`.
4. **`config`:** caminho e se existe, os avisos do `config_load` e a `default` (inválida ou inexistente dá `warn`).
5. **Dados:** `DATA_DIR` com `(not created yet)` quando falta. Ilegível ou sem escrita dá `FAIL`.
6. **Variáveis:** os avisos das regras 27 e 49, com as mesmas mensagens.
7. **Contas:**
   - `main` sempre `ok`;
   - cada conta `ok`, ou `FAIL` quando a adotada está quebrada;
   - entradas `other`, com nome inválido ou reservado, dão `warn`: `ignored entry in accounts/: <nome>`.
8. **Conta usada aqui:** com a origem, e `warn` com `RES_ERROR` quando houver.
9. **Dados antigos:** se `$HOME/.claude-pm/accounts` existir, um `warn` e uma linha `claude-pm adopt <sub> ~/.claude-pm/accounts/<sub>` por subpasta (regra 51). Se o nome da subpasta for inválido ou reservado, a linha usa `<name>`.

Sai com 1 se algum `FAIL` foi impresso.

### 9. Integração com o shell (regras 43 a 47)

**`env`:**

- **Parse:** `env <nome> [--shell X]` ou `env --reset [--shell X]`, com as opções em qualquer ordem. São erro de uso (2): sem nome e sem `--reset`, os dois juntos, ou `--shell` fora de `sh|fish`.
- **Detecção, sem `--shell`:** roda `ps -o comm= -p "$PPID"` (`|| true`), pega o nome depois da última `/` e tira um `-` inicial. `fish` vira `fish`; qualquer outro valor, ou falha do `ps`, vira `sh`. Dentro de `eval "$(...)"`, o pai é o subshell do próprio bash ou zsh, e em `| source` o pai é o fish.
- **Escape:**

  | Saída | Aspas | Escape |
  |---|---|---|
  | `sh` | `'...'` | `'` vira `'\''` |
  | `fish` | `'...'` | `\` vira `\\` e `'` vira `\'` |

- **Conteúdo:**

  | Caso | `sh` | `fish` |
  |---|---|---|
  | conta | `export CLAUDE_CONFIG_DIR='<dir>'` e `export CLAUDE_PM_ACCOUNT='<n>'` | `set -gx CLAUDE_CONFIG_DIR '<dir>'` e `set -gx CLAUDE_PM_ACCOUNT '<n>'` |
  | `main` | `unset CLAUDE_CONFIG_DIR` e `export CLAUDE_PM_ACCOUNT='main'` | `set -e CLAUDE_CONFIG_DIR` e `set -gx CLAUDE_PM_ACCOUNT 'main'` |
  | `--reset` | `unset CLAUDE_CONFIG_DIR CLAUDE_PM_ACCOUNT` | `set -e CLAUDE_CONFIG_DIR` e `set -e CLAUDE_PM_ACCOUNT` |

  No fish, cada `set -e` leva `2>/dev/null; or true`, se o teste mostrar que sem isso aparece ruído com a variável já ausente.
- **Dica:** com o stdout em TTY, imprime no stderr `Use: eval "$(claude-pm env <n>)"` (ou `claude-pm env <n> | source` para o fish).

**`init`:**

- Imprime o código do shell, gerado com heredocs de delimitador entre aspas (`<<'EOF'`), para que nada seja expandido na geração.
- Com o stdout em TTY, imprime no stderr a linha para o rc:

  | Shell | Arquivo | Linha |
  |---|---|---|
  | bash | `~/.bashrc` | `eval "$(claude-pm init bash)"` |
  | zsh | `~/.zshrc` | `eval "$(claude-pm init zsh)"` |
  | fish | `~/.config/fish/config.fish` | `claude-pm init fish \| source` |

  Com `--wrapper`, a dica também o inclui.
- **Autocompletar**, igual nos três shells:

  | Posição | Completa |
  |---|---|
  | 1ª | subcomandos e aliases públicos, sem `__accounts`, mais as contas |
  | 2ª, depois de `run`, `login`, `logout`, `status`, `use`, `pin`, `which`, `current`, `env`, `exec`, `share`, `remove`, `rm` | contas |
  | 3ª, depois de `adopt <nome>` | diretórios |
  | 2ª, depois de `init` | `bash`, `zsh`, `fish` |
  | depois de `env ... --shell` | `sh`, `fish` |

  As contas vêm de `command claude-pm __accounts 2>/dev/null`.
- **Por shell:**
  - **bash:** função `_claude_pm` com `COMP_WORDS`/`COMP_CWORD`, `compgen -W` e `compgen -d`, registrada com `complete -o filenames -F _claude_pm claude-pm`. O `-o filenames` vem do bash 3.2 e cuida do escape de diretórios com espaço.
  - **zsh:** função `_claude-pm` com `_describe` e `_files -/`, registrada só com `(( $+functions[compdef] )) && compdef _claude-pm claude-pm`. Sem `compinit`, nada é registrado e não aparece erro.
  - **fish:** `complete -c claude-pm -f` com condições `__fish_use_subcommand` e `__fish_seen_subcommand_from`. Os diretórios do `adopt` vêm de `__fish_complete_directories`.
- **`--wrapper`** (regra 46):

  | Shell | Função |
  |---|---|
  | bash, zsh | `function claude { command claude-pm run -- "$@"; }` |
  | fish | `function claude; command claude-pm run -- $argv; end` |

  A forma `function nome {` evita que um alias `claude` já definido seja expandido na definição. Esse alias continua valendo e chama a função, que é o caso de borda da regra 27.

### 10. Rede: `update` e `install.sh` (regras 53 a 60)

| Recurso | URL |
|---|---|
| executável mais recente | `$RELEASES_URL/latest/download/claude-pm` |
| checksum mais recente | `$RELEASES_URL/latest/download/claude-pm.sha256` |
| versão X | `$RELEASES_URL/download/vX/claude-pm` e `.../claude-pm.sha256` |
| instalador | `https://raw.githubusercontent.com/pedrohrb7/claude-pm/vX.Y.Z/install.sh` |

- **`claude-pm.sha256`:** a saída de `sha256sum claude-pm`, ou seja, `<64 hex>  claude-pm\n`. Só o primeiro campo é usado, e ele precisa ter 64 caracteres hexadecimais.
- **Download** (função `download <url> <saída>`, a mesma lógica nos dois scripts):

  | Ferramenta | Comando | Código de "não encontrado" |
  |---|---|---|
  | `curl`, quando existe | `curl -fsSL --proto '=https' --tlsv1.2 -o <saída> <url>` | 22 |
  | `wget`, senão | `wget -q -O <saída> <url>` | 8 |

  Sem nenhum dos dois, sai com 1 (`update needs curl or wget`).
- **Checksum:** só `sha256sum` (regra 64), comparando o primeiro campo da saída de `sha256sum <tmp>` com o do `.sha256`. Sem `sha256sum` no `PATH`, sai com 1 (`update needs sha256sum`), antes de baixar qualquer coisa.
- **Versão pedida:** `--version`, ou `CLAUDE_PM_VERSION` no `install.sh`, aceita `X.Y.Z` ou `vX.Y.Z`. Fora de `^v?[0-9]+\.[0-9]+\.[0-9]+$`, sai com 2.

**`update`, em ordem** (depois de `check_platform`, que já rodou em `main`):

1. Lê as opções.
2. Se `SELF` é symlink, sai com 1, sem baixar nada: `this claude-pm is a symlink to <alvo>; it was not installed by install.sh. Update it from its source.` (regra 57).
3. Sem escrita na pasta de `SELF`, sai com 1 e mostra a pasta.
4. Escolhe a ferramenta de download e confere o `sha256sum`. Falta de qualquer um sai com 1 sem acessar a rede.
5. Cria `tmp=$(mktemp "<pasta>/.claude-pm.update.XXXXXX")` e `$tmp.sha256`, com `trap` que apaga os dois em `EXIT`.
6. Baixa o checksum e depois o executável.
   - "Não encontrado" com `--version` dá 1 com `version vX not found`.
   - Outras falhas dão 1 com `could not download <url>`.
7. Confere o sha256. Se diferir, sai com 1 com `checksum mismatch; nothing was changed`.
8. Lê a versão do arquivo baixado. Sem versão, sai com 1: `downloaded file is not a claude-pm release`.
9. Versão igual à atual: imprime `claude-pm is already up to date (X)` e sai com 0 sem trocar nada (regra 58).
10. `chmod 755 "$tmp"`, `mv -f "$tmp" "$SELF"` e `claude-pm updated: <antiga> -> <nova>`.

Em qualquer falha, o executável fica intacto (regra 59).

**`install.sh`:**

- Exige o bash 3.2 ou mais novo e segue as mesmas regras de portabilidade, a mesma estrutura (só constantes e funções fora de `main`) e `main "$@"` na última linha. Com `curl | bash`, um download cortado no meio não executa nada.
- **Primeira instrução de `main`: `check_platform`**, com o mesmo corpo do CLI (seção 2). Fora do Linux, sai com 1 antes de ler `CLAUDE_PM_BIN_DIR` e `CLAUDE_PM_VERSION`, de criar a pasta de destino ou o temporário e de baixar qualquer coisa (regra 68).
- **Pasta de destino:** `CLAUDE_PM_BIN_DIR`, padrão `$HOME/.local/bin`. Um valor não absoluto sai com 2. Cria a pasta com `mkdir -p`.
- Confere `curl`/`wget` e `sha256sum` como no `update`, antes de criar a pasta. Baixa para `mktemp "<pasta>/.claude-pm.install.XXXXXX"`, confere e lê a versão como no `update`. Com `CLAUDE_PM_VERSION` inexistente, sai com 1: `version vX not found`.
- **Instalação existente:**
  - É um arquivo comum: lê a versão dele com `sed`. Versão igual, imprime `claude-pm X is already installed at <caminho>` e não troca. Versão diferente, troca e imprime `Updated claude-pm A -> B (<caminho>)`.
  - É um symlink: é substituído por um arquivo e a mensagem diz `replaced the symlink to <alvo>; the target was not changed`.
  - Não existe: `Installed claude-pm X to <caminho>`.
- **Depois de instalar (regra 55):**
  - Se a pasta não está em `:$PATH:`, mostra a linha para o shell do usuário (`${SHELL##*/}`):

    | Shell | Linha | Arquivo |
    |---|---|---|
    | fish | `fish_add_path <pasta>` | - |
    | zsh | `export PATH="<pasta>:$PATH"` | `~/.zshrc` |
    | bash | `export PATH="<pasta>:$PATH"` | `~/.bashrc` |
    | outros | `export PATH="<pasta>:$PATH"` | "your shell's startup file" |

    Uma pasta sob `$HOME` aparece como `$HOME/...`.
  - Por fim, mostra a linha de `init` do shell e menciona `--wrapper`.
- Nunca lê nem escreve o `config` ou as contas, e nunca edita arquivos do shell.

### 11. `uninstall` (regras 61 a 63)

- **Opções:** `-y`/`--yes` sem `--purge` sai com 2. Sem escrita na pasta de `SELF`, sai com 1 antes de qualquer remoção.
- **Sem `--purge`:**
  - remove `SELF` (`rm -f`). Se for symlink, remove só o link e diz `removed symlink <SELF>; kept its target <readlink SELF>`;
  - lista os caminhos mantidos (`CONFIG_DIR`, `DATA_DIR`), quando existem;
  - lembra: `Remove the 'claude-pm init' line and the PATH line from your shell startup file.`
- **Com `--purge`:**
  1. Sem `-y`, mostra `Log out of N accounts and delete <CONFIG_DIR> and <dados lógico>? [y/N] ` no stderr. EOF ou qualquer resposta diferente de `y`/`Y` imprime `Cancelled` e sai com 0 sem tocar em nada.
  2. Faz o logout de cada conta `dir` como em `remove`, com os mesmos avisos.
  3. Apaga com `rm -rf --` os caminhos **lógicos** `<base dados>/claude-pm` e `<base config>/claude-pm`, nunca o `DATA_DIR` canônico.
     - Cada caminho precisa terminar em `/claude-pm` e ser diferente de `$HOME`.
     - Se um deles for symlink, só o link sai, e o alvo é mantido (regra 63).
     - O `rm -rf` não segue os symlinks de dentro: contas adotadas e um `config` em symlink perdem só o link.
  4. Remove `SELF` como no caso sem `--purge`.
  5. Imprime a lista do que foi removido.

`~/.claude`, `~/.claude.json` e os diretórios adotados nunca entram em nenhum caminho de remoção. Os testes conferem isso com uma cópia antes e depois.

### 12. Testes: harness (`test/run.sh`, `test/lib.sh`)

**`run.sh`:**

- Roda com o bash 3.2 ou mais novo. É o mesmo comando no runner e no contêiner: `bash test/run.sh`.
- Aceita nomes de área como argumentos (`bash test/run.sh config resolve`) para checagens estreitas. Sem argumentos, roda todas.
- Carrega `lib.sh` e cada `test/cases/<área>.sh` em ordem alfabética, e descobre as funções `test_*` com `compgen -A function test_`.
- Roda cada teste num subshell com ambiente zerado (`reset_env`).
- Os códigos do subshell são 0 = passou, 3 = pulado, e qualquer outro = falhou.
- Imprime `ok`, `skip <teste>: <motivo>` ou `FAIL <teste>: <mensagem>` e termina com `N passed, M failed, K skipped`.
- Sai com 1 se houver falha.

**`lib.sh`:**

- **Bash sob teste** (o que o CLI e o `install.sh` usam):

  | Variável | Padrão | Efeito |
  |---|---|---|
  | `CLAUDE_PM_TEST_BASH` | `$BASH`, o bash que roda o `run.sh` | Caminho absoluto do bash sob teste. Não absoluto ou não executável: a suíte aborta com 1. É o `bash` do sandbox, que o `#!/usr/bin/env bash` dos scripts encontra. |
  | `CLAUDE_PM_TEST_REQUIRE_BASH` | vazia | Com `N`, a suíte aborta com 1 se o major do bash sob teste for diferente de `N`. O job `test-bash-3.2` usa `3`. |
  | `CLAUDE_PM_TEST_STRICT` | vazia | Com `1`, todo teste que seria pulado (zsh ou fish ausentes, `script` ausente, execução como root) falha. Os dois jobs de teste do CI usam `1`. |

  - A versão vem de `"$CLAUDE_PM_TEST_BASH" -c 'printf %s "$BASH_VERSION"'` e é impressa no início: `bash under test: <caminho> <versão>`.
  - O padrão `$BASH` dispensa `/bin/bash`, que não existe na imagem `bash:3.2`. Na imagem, o `Dockerfile` fixa `CLAUDE_PM_TEST_BASH=/usr/local/bin/bash`, e a asserção de versão pega um bash 5 que um pacote do Alpine tenha trazido por acaso.
- **Raiz temporária:** `TEST_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/claude pm test.XXXXXX")`, com espaço no nome, apagada por `trap` em `EXIT`.
- **Sandbox (`SANDBOX_BIN`):**
  - contém symlinks para as ferramentas permitidas da seção 2, procuradas só em `/usr/bin` e `/bin`, nunca no `PATH` do runner, para que o CLI não use nada fora da lista fechada (regra 64);
  - para cada ferramenta, vale o primeiro candidato que não é o BusyBox (`readlink -f` do candidato não termina em `/busybox`). Se só houver o BusyBox, a suíte aborta com 1: `only BusyBox <tool> found; install the GNU tools (rule 64)`. Isso garante que o job `test-bash-3.2` testa só a versão do bash;
  - inclui `bash`, que aponta para `CLAUDE_PM_TEST_BASH`, e `sh`, que pode ser o do BusyBox (é um `sh` POSIX, usado pelos mocks e pelo teste de `eval` do `env`);
  - não inclui `curl`, `wget` nem `claude` reais;
  - `sandbox_without <ferramenta...>` monta uma variante sem as ferramentas pedidas.
- **Ferramentas do próprio harness** (`find`, `ls`, `head`, `id`, `script`, `sha256sum` e o que mais os asserts usarem): resolvidas uma vez no load do `lib.sh` para caminhos absolutos, com a mesma recusa do BusyBox, e chamadas por esses caminhos. Elas nunca entram no `PATH` do sandbox.
- **Mocks (`MOCK_BIN`, `#!/bin/sh`):**
  - **`claude`:**
    - imprime `CONFIG=<CLAUDE_CONFIG_DIR ou <unset>> ACCOUNT=<CLAUDE_PM_ACCOUNT> ARGS=[a1][a2]...`;
    - responde `--version` com `9.9.9 (Claude Code)`;
    - grava cada chamada (config, conta, args) em `MOCK_LOG`;
    - sai com `FAKE_CLAUDE_EXIT`, padrão 0.
  - **`curl` e `wget`:**
    - leem a saída (`-o` ou `-O`) e a URL;
    - servem `$FIXTURES/releases/<resto da URL depois de .../releases/>`, e `raw.githubusercontent.com` vira `$FIXTURES/raw/...`;
    - arquivo ausente: o código de "não encontrado" da ferramenta;
    - `FAKE_NET=fail` dá 7 (curl) ou 4 (wget);
    - `FAKE_NET=partial` grava metade do arquivo e sai com 18 (curl) ou 4 (wget);
    - registram a URL em `NET_LOG`.
- **`fake_uname <valor>` e `fake_uname --fail`** (regra 68):
  - criam, só para o teste atual, a pasta `$TEST_ROOT/uname <n>` com um `uname` em `#!/bin/sh`, e põem essa pasta na frente do `PATH` do subshell do teste;
  - o mock responde `-s` com o valor de `FAKE_UNAME_S` (que `fake_uname` exporta) e repassa qualquer outro argumento ao `uname` real, por caminho absoluto;
  - `--fail` faz o mock sair com 1 sem imprimir nada;
  - o mock grava cada chamada em `UNAME_LOG`, para o teste provar que a checagem rodou.
- **`reset_env`:**
  - cria um `HOME` novo em `$TEST_ROOT/home <n>` e entra nele;
  - remove `CLAUDE_CONFIG_DIR`, `CLAUDE_PM_*` (menos `CLAUDE_PM_TEST_*`), `FAKE_*`, `XDG_CONFIG_HOME`, `XDG_DATA_HOME` e todas as variáveis da regra 49;
  - define `NO_COLOR=1`, `PATH="$MOCK_BIN:$SANDBOX_BIN"` e `SHELL=/bin/sh`;
  - cria vazios `MOCK_LOG`, `NET_LOG` e `UNAME_LOG`.
- **`cli <args...>`:** roda `"$REPO/bin/claude-pm"` e grava `OUT`, `ERR` e `CODE`. Também aceita stdin (`cli_in "<texto>" args`). `installer <args...>` faz o mesmo com `"$REPO/install.sh"` (a partir da Task 12).
- **`cli_copy <args...>`:** copia `bin/claude-pm` para `$HOME/.local/bin/claude-pm` (uma vez por teste) e roda essa cópia, como `cli`. Todo teste que roda `update` ou `uninstall`, inclusive os de `platform.sh`, usa a cópia, para que um erro nunca troque nem apague o `bin/claude-pm` do repositório (no contêiner, o repositório é só leitura).
- **`run_tty <cmd...>`:** usa o `script` do util-linux (`script -qec "<cmd>" /dev/null`). Sem `script`, ou com um `script` que não é o do util-linux (por exemplo o do BusyBox), o teste é pulado.
- **`need_non_root`:** pula o teste quando `id -u` é 0. Todo teste que depende de permissão negada (`sem escrita = 1`, `(unreadable)`, `FAIL` de dados ilegíveis) chama esse helper, porque o root ignora as permissões.
- **Asserts:**
  - `assert_code`, `assert_out_has`, `assert_err_has`, `assert_out_eq`, `assert_err_eq`, `assert_no_err`, `assert_out_empty`;
  - `assert_mode_700` (via `ls -ld`), `assert_link_to`, `assert_claude_not_called`, `assert_claude_args`, `assert_no_net` (`NET_LOG` vazio);
  - `assert_tree_unchanged <dir>`: listagem recursiva com tipos, modos, tamanhos e `sha256sum` dos conteúdos antes e depois, comparada como texto em bash (sem `diff`), mostrando as duas listagens na falha.
- **Shells:** `need_shell zsh|fish` pula quando o shell falta.
- **Releases falsas:** `make_release <versão>` copia `bin/claude-pm` com a linha `VERSION` trocada e gera o `.sha256` em `$FIXTURES/releases/download/v<versão>/`. `make_latest <versão>` faz o mesmo em `latest/download/`.

### 13. CI e release (`.github/workflows/ci.yml`, `test/docker/bash-3.2.Dockerfile`, regras 65 e 66)

**Disparo e permissões:**

- `on: push` (todos os branches e as tags `v*`) e `pull_request`.
- `permissions: contents: read` no topo, e `contents: write` só no job `release`.
- A única action de terceiros é `actions/checkout`, fixada pelo SHA do commit. O resto usa o `gh` e o Docker da imagem do runner.
- Todos os jobs rodam em `ubuntu-24.04`. Não há runner macOS na v1.

**Job `lint`:**

1. Checkout.
2. `shellcheck` fixo:
   - `SHELLCHECK_VERSION` e o sha256 do tarball `linux.x86_64` no `env` do workflow;
   - baixa o tarball de `https://github.com/koalaman/shellcheck/releases/download/v<versão>/`, confere com `sha256sum -c`, extrai em `$RUNNER_TEMP` e acrescenta ao `PATH`;
   - a versão é a última estável na data da implementação.
3. Suíte `lint`: `shellcheck -S warning bin/claude-pm install.sh test/run.sh test/lib.sh test/cases/*.sh`.

**Job `test`** (bash do runner):

1. Checkout.
2. `sudo apt-get update && sudo apt-get install -y zsh fish`. O `script` já vem no runner.
3. Suíte `cli`: `bash test/run.sh`, com `CLAUDE_PM_TEST_STRICT=1`.

**Job `test-bash-3.2`** (regra 65, segundo item). O GitHub não aceita ponto no ID de um job, então a chave YAML é `test-bash-3_2`, com `name: test-bash-3.2`; o check aparece no GitHub como `test-bash-3.2`, e é por esse nome que esta spec se refere ao job:

1. Checkout.
2. `docker build -t claude-pm-test:bash-3.2 -f test/docker/bash-3.2.Dockerfile test/docker`. O contexto é só `test/docker`, porque a imagem não copia o repositório.
3. `docker run --rm --network none -v "$GITHUB_WORKSPACE:/src:ro" claude-pm-test:bash-3.2`.
   - `--network none` prova, no nível do sistema, que a suíte não acessa a rede.
   - `:ro` prova que nenhum teste escreve no repositório; tudo vai para o `TMPDIR` do contêiner.

**`test/docker/bash-3.2.Dockerfile`:**

```dockerfile
FROM bash:3.2@sha256:<digest>
RUN apk add --no-cache coreutils findutils grep sed procps-ng util-linux-misc zsh fish \
 && adduser -D tester
USER tester
WORKDIR /src
ENV CLAUDE_PM_TEST_BASH=/usr/local/bin/bash \
    CLAUDE_PM_TEST_REQUIRE_BASH=3 \
    CLAUDE_PM_TEST_STRICT=1
CMD ["bash", "test/run.sh"]
```

- **Base:** a `bash:3.2` oficial, fixada pelo digest resolvido na data da implementação (`docker buildx imagetools inspect bash:3.2`). Trocar o digest é uma mudança revisada, não automática.
- **Ferramentas:** as GNU da regra 64 (`coreutils`, `findutils`, `grep`, `sed`), o `ps` do `procps-ng` (o do BusyBox não aceita `-o comm= -p`), o `script` do `util-linux-misc` (o do BusyBox não tem `-e`), e zsh e fish para os testes de `env` e `init`. O `sh` continua o do BusyBox. Nenhum pacote do bash do Alpine é instalado.
- **Usuário:** `tester`, não root, para que os testes de permissão negada valham (o `need_non_root` falharia em modo estrito).
- **Comando:** o `ENTRYPOINT` da imagem repassa o `CMD`, e `bash` resolve para `/usr/local/bin/bash`, então o próprio harness também roda no bash 3.2.
- O mesmo `docker build` e `docker run` reproduzem o job numa máquina Linux com Docker. Quem roda é o usuário; os agentes não executam contêineres.

**Job `release`:** `if: startsWith(github.ref, 'refs/tags/v')`, `needs: [lint, test, test-bash-3_2]`, `ubuntu-24.04`, com `GH_TOKEN: ${{ github.token }}`.

1. Valida a tag com `^v[0-9]+\.[0-9]+\.[0-9]+$`.
2. A versão lida pelo `sed` e a saída de `bash bin/claude-pm --version` batem com a tag. O `README.md` contém `raw.githubusercontent.com/pedrohrb7/claude-pm/<tag>/install.sh` (regra 54). Se algo não bater, falha antes de criar qualquer coisa.
3. `dist/`: copia `bin/claude-pm` com modo 755 e gera `cd dist && sha256sum claude-pm > claude-pm.sha256`.
4. `gh release create "$TAG" dist/claude-pm dist/claude-pm.sha256 --draft --verify-tag --title "$TAG" --generate-notes`.
5. Baixa os assets do rascunho para `verify/` com `gh release download "$TAG"` e confere `sha256sum -c claude-pm.sha256` e `bash claude-pm --version` = `claude-pm X.Y.Z`.
6. `gh release edit "$TAG" --draft=false --latest`.
7. Em falha depois do passo 4, `gh release delete "$TAG" --yes` apaga só o rascunho, nunca a tag.

O `/releases/latest/download/` só enxerga releases publicadas. Por isso, um rascunho que falha nunca chega aos usuários. Como o `release` depende dos três jobs, nenhuma release sai sem a suíte passar no bash 3.2 (regra 66).

### 14. Segurança e privacidade

- **Tokens:** o CLI nunca lê credenciais (regra 7). Os avisos da regra 49 nunca mostram valores.
- **Config:** o `config` é lido como texto e nunca executado. Nomes de conta passam pela regex antes de virar caminho, o que impede `..` e `/` em `ACCOUNTS_DIR/<nome>`.
- **Remoções:** todo `rm -rf` usa `--`, `${VAR:?}` e caminhos validados (seções 8 e 11), e nunca segue symlinks.
- **`env`:** a saída é segura contra injeção pelo escape da seção 9, testado com `'`, `\`, `$()`, espaços e `;` nos caminhos.
- **Plataforma:** fora do Linux, nada roda antes da recusa (regra 68). O nome vindo do `uname` é impresso sem caracteres de controle.
- **Instalação:**
  - só HTTPS (`--proto '=https'` no `curl`), sha256 conferido antes de instalar e troca atômica;
  - o sha256 garante integridade, não autoria, porque o checksum vem da mesma origem. O README mostra como baixar e ler o `install.sh` antes de rodar.
- **CI:**
  - permissões mínimas por job, action fixada por SHA, `shellcheck` com checksum e a imagem base do teste fixada por digest;
  - o job `test-bash-3.2` roda sem rede, como usuário comum e com o repositório só para leitura;
  - a release só sai do workflow e só depois da verificação.
- **Pins de repositórios de terceiros:** um repositório clonado pode trazer um `.claude-account`. Ele só escolhe entre contas que já existem, sem criar nem ler nada. Isso fica documentado no README.
- **Observabilidade:** não se aplica. Não há telemetria (fora de escopo), e o diagnóstico é o `doctor`.

### 15. Rollout

1. As tasks 1 a 13 entram no `main` por PRs, com o CI verde (`lint`, `test` e, a partir da Task 13, `test-bash-3.2`).
2. O `docs-writer` escreve o `README.md` e o `LICENSE` (MIT).
3. Verificação manual no Linux e no WSL (seção Verification).
4. Tag `v1.0.0` (com a versão já `1.0.0` no script e no README). O workflow publica a release.
5. **Reverter:**
   - uma release ruim é corrigida com uma release nova;
   - quem já atualizou volta com `claude-pm update --version <anterior>`;
   - se for preciso, `gh release delete <tag>` tira a release (a tag continua no git), e `latest` volta à anterior.
6. Não há feature flag. A integração com o shell já é opt-in, e a recusa de plataforma não tem configuração.

## Alternatives considered

| Decisão | Escolhida | Alternativas e por que não |
|---|---|---|
| Caminho canônico | `cd -P` + `pwd -P` e `canon_path` | `realpath -m/-e` e `readlink -f`: extensões GNU com forma POSIX simples, que a regra 64 manda evitar. `perl` ou `python`: dependência de execução. |
| Testes | harness próprio em bash puro | `bats`: dependência que o plano exclui. Um único `test/run.sh`: tasks paralelas brigariam pelo mesmo arquivo. |
| Garantia do bash 3.2 | job próprio com imagem construída sobre a `bash:3.2` oficial (Alpine), ferramentas GNU via `apk`, usuário comum, sem rede, mais sandbox de `PATH` com asserção de versão e recusa do BusyBox | `bash:3.2` pura: as ferramentas são as do BusyBox, e as falhas viriam da ferramenta, não do bash; instalar o GNU resolve isso, e a recusa do BusyBox no sandbox garante que nada escapa. `container:` do job no próprio workflow: roda como root (os testes de permissão negada perdem o sentido), instala pacotes a cada execução e não tem um comando local igual ao do CI. Compilar o bash 3.2 no runner Ubuntu: mais código de CI (patches, `CC='gcc -std=gnu89'` com GCC novo, cache), tudo que a imagem oficial já mantém. Runner macOS com `/bin/bash`: o macOS está fora da v1 e traz ferramentas BSD que não são requisito. Só o bash do runner: 5.2 não prova nada sobre o 3.2. |
| Detecção da plataforma (regra 68) | `uname -s` pelo `PATH`, simulado com um `uname` falso | `$OSTYPE`: dispensa um processo, mas o bash define a variável ao iniciar, então só daria para simulá-la com um gancho de teste no CLI. Variável `CLAUDE_PM_TEST_*` lida pelo CLI: o CLI nunca lê variáveis de teste, e o código de produção ganharia um desvio. |
| Onde fica a checagem de plataforma | primeira instrução de `main` nos dois scripts | No topo do arquivo, antes das funções: rodaria antes do arquivo inteiro ser lido, o que quebra a proteção do `main "$@"` contra um `curl \| bash` cortado. Dentro de cada comando: fácil de esquecer num comando novo, e `help`/`--version` passariam. |
| Testar `update` e `install.sh` | `curl`/`wget` falsos no `PATH` | Variável para trocar a URL base: viola a lista fechada da regra 6 e deixa a URL real sem teste. Servidor HTTP local: precisa de `python` e de portas. |
| Detecção do shell no `env` | `ps -o comm= -p $PPID` com fallback `sh` | `$SHELL`: é o shell de login, errado quando o usuário roda fish dentro do zsh. Exigir `--shell`: contraria a regra 43. |
| Edição do `config` | temporário na pasta do alvo + `mv` | `sed -i`: extensão GNU que, sem `--follow-symlinks`, troca o symlink por um arquivo comum (quebra a regra 12). `cat > alvo`: um corte no meio deixa o arquivo truncado. |
| Publicação | rascunho, verificação e publicação | Publicar e verificar depois: uma falha deixaria uma release quebrada em `latest`. Action de terceiros para release: mais superfície de ataque do que o `gh` da imagem. |
| Código comum entre `install.sh` e `update` | duplicado (`download` e `check_platform`), coberto pelos mesmos casos de teste e, no caso de `check_platform`, por um teste de igualdade | Um script chamar o outro: o `install.sh` roda por `curl \| bash`, sem o CLI no disco, e o CLI precisa ser um arquivo só. |
| Busca do pin | `$PWD` lógico | `pwd -P`: em pastas alcançadas por symlink, sobe por um caminho que o usuário não vê. |
| Regex de nome | letras enumeradas | `[a-z]`: depende do locale. `LC_ALL=C` no script: vazaria para o `claude`. |

## Trade-offs

- **Um arquivo de 1000+ linhas.** O plano exige um único script, o que dificulta a navegação. Em troca, a instalação é um `mv`, a atualização é atômica e não há resolução de módulos. As seções fixas da seção 2 compensam.
- **Lógica duplicada entre os scripts.** `download` e `check_platform` existem nos dois. Em troca, não há acoplamento entre o instalador e o CLI. Os casos de teste cobrem as mesmas falhas, e o `portability.sh` confere que o `check_platform` é igual.
- **Sandbox de ferramentas.** Acrescentar uma ferramenta exige mudar a lista e justificar. Em troca, os testes provam a regra 64 em vez de só supor que ela vale.
- **bash 3.2 testado no Linux, não no macOS.** O job `test-bash-3.2` prova a versão do bash com as ferramentas GNU, não o comportamento das ferramentas BSD. Isso basta para a v1 (regra 64), e a preferência pela forma POSIX reduz o trabalho da versão do macOS, que terá o seu próprio runner.
- **Imagem fixada por digest.** O digest e os pacotes do Alpine mudam devagar e exigem uma atualização manual. Em troca, o job é reproduzível e não muda sem revisão.
- **Recusa de plataforma em todo comando.** Até `--version` e `uninstall` saem com 1 fora do Linux; quem copiou o executável à mão para um Mac precisa apagá-lo com `rm`. Em troca, nada roda num sistema que não foi testado, e o custo é um `uname` por execução, bem abaixo do limite de 100 ms do critério 6.
- **`$PWD` lógico no pin.** Duas rotas para a mesma pasta física podem resolver contas diferentes quando o pin está numa pasta acima do symlink. É raro, e casa com o que o usuário vê.
- **Checagem do README na release.** Um README esquecido bloqueia a tag. Em troca, o one-liner publicado nunca aponta para outra versão.
- **`shellcheck` e imagem base baixados no CI.** São dependências de rede no CI (com checksum e digest). Em troca, o lint e o teste no bash 3.2 dão o mesmo resultado em toda execução.

## Testing

Suítes do `CLAUDE.md`: `cli` (`bash test/run.sh`) e `lint` (`shellcheck -S warning ...`). Cada caso abaixo é uma função `test_*` no arquivo da área. A suíte `cli` roda no CI duas vezes: com o bash do runner (job `test`) e com o bash 3.2 (job `test-bash-3.2`).

| Arquivo | Casos |
|---|---|
| `cli.sh` | `help`, `-h` e `--help` com a ordem de escolha e exemplos; `--version`; comando desconhecido = 2 sem chamar o `claude`; `claude-pm wrok` = 2 e `run wrok` = 1, sem chamar o `claude`; `claude-pm --continue` vira `run`; sem argumentos usa `main`; atalho com argumentos; `NO_COLOR` e saída sem TTY sem escapes ANSI; cor e banner em TTY (`run_tty`); mensagens em inglês com os prefixos da seção 2 |
| `platform.sh` | para cada valor simulado com `fake_uname`: `Darwin` dá a mensagem do macOS; `FreeBSD`, `MINGW64_NT-10.0` e `CYGWIN_NT-10.0` dão a mensagem genérica com o nome. Em cada um, um laço por sem argumentos, `help`, `--help`, `--version`, `__accounts`, `run`, `run work`, um atalho, `wrok` (1, não 2), `add work`, `adopt x ~/d`, `list`, `use`, `pin`, `unpin`, `which`, `env work`, `exec work -- env`, `share`, `remove work -y`, `doctor`, `init bash`, `update`, `uninstall`, `uninstall --purge -y` confere, rodando a cópia de `cli_copy`: código 1, stderr exato (`assert_err_eq`), stdout vazio, `assert_tree_unchanged` no `HOME` (com uma conta, uma adotada, `config` com `default`, pin e a própria cópia do executável, criados antes direto no disco pelo teste, sem o CLI), `assert_claude_not_called`, `assert_no_net` e uma chamada em `UNAME_LOG`. Também: `uname` vazio, `fake_uname --fail` e `sandbox_without uname` dão a mensagem genérica com `'unknown'`; nome com caracteres de controle sai sem eles; `Linux` segue normalmente (`--version` = 0); `HOME` vazio fora do Linux dá a mensagem de plataforma, não a de `HOME` |
| `portability.sh` | construções proibidas ausentes em `bin/claude-pm` e `install.sh` (grep da tabela da seção 2); `VERSION` no formato exato; `main "$@"` como última linha dos dois scripts; `check_platform` como primeira instrução de `main` nos dois scripts; corpo de `check_platform` igual nos dois; nada fora de funções além de `set -euo pipefail` e `readonly`; nenhuma leitura de `.credentials.json` nem chamada a `security`; bash sob teste reportado e, com `REQUIRE_BASH`, conferido; o CLI roda no sandbox mínimo; o sandbox não tem nenhum link para o BusyBox, exceto `sh` |
| `config.sh` | `XDG_CONFIG_HOME` vazio ou relativo vira `~/.config`; comentários, linhas vazias, `\r` e espaços; linha sem `=` e chave desconhecida avisam com arquivo e linha; `default` repetida vale a última; `default` inválida avisa e é ignorada; `use` cria pasta e arquivo; `use` substitui a primeira `default`, apaga as outras e mantém comentários e ordem; `use` acrescenta quando não há `default`; arquivo sem `\n` final; `use` em `config` symlink (relativo e absoluto) edita o alvo e mantém o link; `use main`; `use` inexistente = 1 e inválido = 2; `config` sem escrita = 1 com o caminho (`need_non_root`); só `default=` é escrita |
| `accounts.sh` | `add` com modo 700 em `claude-pm/`, `accounts/` e na conta; nomes inválidos (maiúscula, 41 caracteres, `-x`, `a/b`) e cada reservado = 2; duplicado = 1; `XDG_DATA_HOME` relativo vira `~/.local/share`; `XDG_DATA_HOME` por symlink dá `CLAUDE_CONFIG_DIR` canônico; `CLAUDE_PM_HOME` ignorado; `adopt` grava o alvo canônico, inclusive por um symlink; recusa diretório inexistente, `~/.claude`, caminho dentro dos dados, já adotado (2ª conta), nome usado; `list` com e-mail e org, sem org, sem login, `(unknown)`, `(unreadable)` (`need_non_root`), `~/...`, `(adopted)`, `(missing directory)`, `*`, rodapé só com `main`; `list` não chama o `claude`; entradas inválidas em `accounts/` ignoradas; `__accounts`; HOME com espaço, `'` e `\` |
| `resolve.sh` | pin na pasta e em subpasta; pin inválido avisa e segue; precedência pin > `CLAUDE_PM_ACCOUNT` > `default` > `main`; cada origem com conta inexistente = 1 com a origem na mensagem e sem chamar o `claude`; `which` mostra conta, login, origem e diretório, para `main` e com nome explícito; `which` com a regra 25 = 0; `list` com `>` e a origem no rodapé; `pin` cria o arquivo, `pin main`, `pin` inexistente = 1; `unpin` remove; `unpin` sem arquivo = 1, mostrando o pin acima sem apagá-lo |
| `launch.sh` | `run` exporta conta e diretório canônico; `main` sem `CLAUDE_CONFIG_DIR`; `run -- "prompt com espaço"`; `run work --continue` = `run work -- --continue`; `login`, `logout`, `status` viram `auth login\|logout\|status --text` + args; `exec work -- env` herda as variáveis; `exec` sem `cmd` = 2; `cmd` inexistente = 1; `claude` ausente = 1 em `run`/`login`/`status`, e `add`, `use`, `pin`, `list`, `env` e `init` funcionam; aviso da regra 27 sempre e com o valor ignorado; nenhum aviso quando `CLAUDE_PM_ACCOUNT` está definida; aviso de cada variável da regra 49 sem o valor; banner só em TTY; conta adotada quebrada = 1; `claude` exportado como função (`export -f`) é ignorado |
| `share.sh` | `--share` e `share` linkam só o que existe; repetir não muda nada; destino existente (arquivo ou link quebrado) é mantido; `plugins` nunca é linkado; origem `$HOME/.claude` mesmo com `CLAUDE_CONFIG_DIR`; `share main` = 2 e adotada = 1, sem links |
| `remove.sh` | `n` cancela com 0; EOF cancela com 0; `y` faz logout no diretório certo (log do mock) e apaga o diretório, inclusive um `.credentials.json` de teste; `-y` e `--yes` sem pergunta; falha do logout avisa e segue; sem `claude`, avisa `skipped logout` e segue; padrão removida limpa a linha `default` e avisa; adotada remove só o link e mantém o diretório; `remove main` = 2; inexistente = 1; `~/.claude` intacto |
| `env.sh` | saída `sh` e `fish` exata; `main` e `--reset`; `--shell` inválido, sem nome e nome com `--reset` = 2; inexistente = 1; detecção: `bash`, `zsh` e `fish` reais fazendo `eval`/`source` e o sandbox sem `ps` caindo para `sh`; `eval` real em `sh`, `bash`, `zsh` e `fish` com dados contendo espaço, `'`, `\`, `$(x)` e `;`, conferindo o valor exato depois; dica só em TTY |
| `init.sh` | `init bash`, `init zsh` e `init fish` passam em `bash -n`, `zsh -n` e `fish --no-execute`; shell inválido = 2; sem `--wrapper` não define `claude`; com `--wrapper`, nos três shells, `claude --version` e `claude auth status` chegam ao mock como `run -- ...`, e `command claude` vai direto; alias `claude` definido antes não quebra a definição (bash com `expand_aliases`, zsh); bash: a função de completar com `COMP_WORDS` devolve subcomandos+contas, contas depois de `use`, diretórios depois de `adopt x`, shells depois de `init`, `sh fish` depois de `env --shell`; zsh: sem `compinit` não registra e não dá erro, e com `compinit` registra `_comps[claude-pm]`; fish: `complete -C 'claude-pm '` e `complete -C 'claude-pm use '`; dica só em TTY |
| `doctor.sh` | tudo `ok` = 0; `claude` ausente = `FAIL` e 1; adotada quebrada = `FAIL` e 1; dados ilegíveis = `FAIL` (`need_non_root`); avisos da regra 49, da regra 27, de `config` com chave desconhecida e de `default` inexistente com 0; entrada inválida em `accounts/` = `warn`; `~/.claude-pm/accounts/work` gera o aviso e a linha `adopt`; WSL simulado (`WSL_DISTRO_NAME` + `claude` falso sob um caminho `/mnt/`, criado por symlink no sandbox) gera o aviso; mostra versão e caminho do `claude-pm` |
| `update.sh` | atualiza para a mais recente com troca atômica e mensagem `A -> B`; já atualizado = 0 sem trocar; `--version 1.0.0` e `--version v1.0.0` voltam a uma versão anterior; versão inexistente = 1; versão mal formada = 2; checksum diferente = 1 com o executável intacto; rede caindo e download parcial = 1, temporários apagados; só `wget` funciona; sem `curl` e `wget` = 1; sem `sha256sum` (`sandbox_without sha256sum`) = 1 com `update needs sha256sum`, `NET_LOG` vazio e executável intacto; pasta sem escrita = 1 com a pasta (`need_non_root`); `SELF` symlink = 1 sem nenhuma URL no `NET_LOG`; nenhum outro comando acessa a rede (o `NET_LOG` fica vazio na suíte inteira fora destes testes) |
| `uninstall.sh` | remove o executável e mantém config e dados, com o aviso das linhas do rc; symlink: remove o link e mantém o alvo; `--purge` com `n` ou EOF = 0 sem apagar; `--purge -y` faz logout das contas não adotadas e apaga dados e config; `config` symlink e diretório adotado mantidos; `~/.claude` e `~/.claude.json` intactos; `-y` sem `--purge` = 2; sem escrita = 1 (`need_non_root`) |
| `install.sh` | instalação limpa com modo 755 e versão; `CLAUDE_PM_BIN_DIR`, relativo = 2; `CLAUDE_PM_VERSION` com e sem `v`; versão inexistente = 1 sem instalar; checksum diferente = 1 sem instalar; sem `sha256sum` = 1 sem baixar nem criar a pasta; reinstalar com outra versão mostra `A -> B`; mesma versão não troca; sobre symlink, troca o link e mantém o alvo; aviso de `PATH` com a linha certa para `bash` (`~/.bashrc`), `zsh` e `fish`; sem aviso quando a pasta já está no `PATH`; termina com a linha de `init`; não cria nada no config nem nos dados; download parcial não executa nada (script cortado via `bash -c "$(head -c N install.sh)"`); **regra 68:** com `Darwin`, `FreeBSD`, `MINGW64_NT-10.0` e `CYGWIN_NT-10.0`, rodando o arquivo e também via `bash -c "$(cat install.sh)"` (como no `curl \| bash`), e com `CLAUDE_PM_BIN_DIR` e `CLAUDE_PM_VERSION` definidos: código 1, stderr exato, stdout vazio, a pasta de destino não é criada, `assert_tree_unchanged` no `HOME` e `assert_no_net` |

**Regras do plano -> testes:**

| Regras | Arquivo |
|---|---|
| 1, 8 a 13, 33 | `config.sh` |
| 2, 3, 5, 6, 14 a 16, 29, 30, 32, 40 | `accounts.sh` |
| 4 | `launch.sh`, `remove.sh`, `uninstall.sh` (`assert_tree_unchanged` em `~/.claude` e `~/.claude.json`) |
| 7 | `portability.sh` |
| 17 a 21, 41, 48 | `cli.sh` (17 e 18 também em `launch.sh`) |
| 42 | `cli.sh` (0 e 2), os arquivos de cada comando (1) e `platform.sh` (1 do sistema não suportado) |
| 22 a 25, 34 a 36 | `resolve.sh` |
| 26 a 28, 31, 37, 49 | `launch.sh` |
| 38 | `share.sh` |
| 39 | `remove.sh` |
| 43, 44 | `env.sh` |
| 45 a 47 | `init.sh` |
| 50 a 52 | `doctor.sh` |
| 53 a 56 | `install.sh` (53 e 66 também no job `release`) |
| 57 a 60 | `update.sh` |
| 61 a 63 | `uninstall.sh` |
| 64 | `portability.sh` (sandbox, recusa do BusyBox, construções proibidas), `update.sh` e `install.sh` (só `sha256sum`) e o job `test-bash-3.2` |
| 65, 66 | o próprio workflow (Verification) |
| 67 | cumprida: o `SPEC.md` foi removido em 2026-12-15, com a aprovação desta spec |
| 68 | `platform.sh` (CLI), `install.sh` (instalador) e `portability.sh` (posição e igualdade do `check_platform`) |

## Implementation order

### Task 1 - Esqueleto do CLI, recusa de plataforma e harness de testes

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/run.sh`, `test/lib.sh`, `test/cases/cli.sh`, `test/cases/platform.sh`, `test/cases/portability.sh`
- **Depends on:** -
- **Done when:**
  - `bin/claude-pm` tem modo 755 e as seções da seção 2, com `check_platform` como primeira instrução de `main`, saída, cores, `help` completo, `--version` e o dispatch da seção 6 (subcomandos ainda não implementados saem com 1 e `not implemented yet`; comando desconhecido sai com 2);
  - o harness da seção 12 está completo, inclusive `fake_uname`, `need_non_root`, `CLAUDE_PM_TEST_STRICT` e a recusa do BusyBox, sem os mocks de rede (o `NET_LOG` já existe e fica vazio);
  - `bash test/run.sh cli platform portability` passa com o bash do sistema, e a suíte `lint` passa;
  - `CLAUDE_PM_TEST_REQUIRE_BASH=3` aborta com 1 num bash 5, e `CLAUDE_PM_TEST_BASH=relativo` aborta com 1.
- **Status:** done

### Task 2 - Caminhos, config, nomes e `use`

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/config.sh`
- **Depends on:** Task 1
- **Done when:**
  - seções 3, 4 e 5 implementadas: `xdg_base`, `canon_path`, `config_load`, `config_set_default` e `config_unset_default` com symlink, nomes e `account_kind`;
  - `use` funciona (regras 11 e 33);
  - `bash test/run.sh config platform` e `lint` passam.
- **Status:** done

### Task 3 - Contas: `add`, `adopt`, `list` e `__accounts`

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/accounts.sh`
- **Depends on:** Task 2
- **Done when:**
  - `add` (sem `--share`), `adopt`, `list` (com o marcador `*`, sem `>`), `read_login` e `__accounts` funcionam;
  - `bash test/run.sh accounts platform` e `lint` passam.
- **Status:** done

### Task 4 - Resolução: pin, `unpin`, `which` e marcador `>`

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/resolve.sh`
- **Depends on:** Task 3
- **Done when:**
  - seção 7 (resolução) implementada, sem `prepare_launch`;
  - `pin`, `unpin` e `which`/`current` funcionam;
  - `list` mostra `>` e a origem no rodapé;
  - `bash test/run.sh resolve accounts platform` e `lint` passam.
- **Status:** done

### Task 5 - Execução: `run`, atalho, `login`, `logout`, `status` e `exec`

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/launch.sh`, `test/cases/cli.sh`
- **Depends on:** Task 4
- **Done when:**
  - `prepare_launch`, `warn_credentials` e `launch_claude` implementados, com as regras 26, 27, 28, 31, 37 e 49;
  - `claude-pm wrok` = 2 e `run wrok` = 1 sem chamar o mock;
  - `bash test/run.sh launch cli platform` e `lint` passam.
- **Status:** done

### Task 6 - `share` e `add --share`

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/share.sh`
- **Depends on:** Task 3
- **Done when:**
  - regra 38 implementada e `add --share` funciona;
  - `bash test/run.sh share platform` e `lint` passam.
- **Status:** done

### Task 7 - `remove`

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/remove.sh`
- **Depends on:** Task 5
- **Done when:**
  - regra 39 implementada, com confirmação, logout como processo filho e limpeza da `default`;
  - `bash test/run.sh remove platform` e `lint` passam.
- **Status:** done

### Task 8 - `env`

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/env.sh`
- **Depends on:** Task 4
- **Done when:**
  - regras 43 e 44 implementadas, com a detecção por `ps`;
  - `bash test/run.sh env platform` passa com `CLAUDE_PM_TEST_STRICT=1` numa máquina com zsh e fish, e `lint` passa.
- **Status:** done

### Task 9 - `init`: autocompletar e função `claude`

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/init.sh`
- **Depends on:** Task 5
- **Done when:**
  - regras 45 a 47 implementadas nos três shells;
  - `bash test/run.sh init platform` passa com `CLAUDE_PM_TEST_STRICT=1` numa máquina com zsh e fish, e `lint` passa.
- **Status:** done

### Task 10 - `doctor`

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/doctor.sh`
- **Depends on:** Task 5
- **Done when:**
  - regras 50 a 52 implementadas, com a ordem e as marcas da seção 8;
  - `bash test/run.sh doctor platform` e `lint` passam.
- **Status:** done

### Task 11 - `update` e `uninstall`

- **Stack:** shell
- **Files:** `bin/claude-pm`, `test/lib.sh`, `test/cases/update.sh`, `test/cases/uninstall.sh`
- **Depends on:** Task 7
- **Done when:**
  - seções 10 (`update`) e 11 implementadas, só com `sha256sum`, com os mocks `curl`/`wget` e `make_release` no `lib.sh`;
  - `bash test/run.sh update uninstall platform` e `lint` passam;
  - `NET_LOG` vazio em todas as outras áreas, inclusive em `platform` com `update` fora do Linux.
- **Status:** done

### Task 12 - `install.sh`

- **Stack:** shell
- **Files:** `install.sh`, `test/lib.sh`, `test/cases/install.sh`, `test/cases/portability.sh`
- **Depends on:** Task 11
- **Done when:**
  - seção 10 (`install.sh`) implementada, com `check_platform` como primeira instrução de `main`, igual ao do CLI;
  - os casos da regra 68 do `install.sh` passam, e o `portability.sh` confere a posição e a igualdade do `check_platform` nos dois scripts;
  - `bash test/run.sh install portability` e `lint` passam;
  - a suíte `cli` inteira passa com o bash do sistema.
- **Status:** done

### Task 13 - Workflow de CI, imagem `bash:3.2` e release

- **Stack:** shell
- **Files:** `.github/workflows/ci.yml`, `test/docker/bash-3.2.Dockerfile`
- **Depends on:** Task 12
- **Done when:**
  - o workflow e o `Dockerfile` da seção 13 existem, com a base `bash:3.2` fixada por digest e o `shellcheck` fixado por versão e sha256;
  - `docker build -t claude-pm-test:bash-3.2 -f test/docker/bash-3.2.Dockerfile test/docker` termina sem erro (a task muda o `Dockerfile`, então o build é permitido; rodar o contêiner fica com o CI e com o usuário);
  - num PR, os jobs `lint`, `test` e `test-bash-3.2` ficam verdes; o log do `test-bash-3.2` mostra `bash under test: /usr/local/bin/bash 3.2.57(1)-release` e `0 skipped`, e o do `test` também mostra `0 skipped`;
  - o job `release` é pulado fora de tags e depende dos três jobs;
  - `shellcheck` e `actionlint` (se disponível localmente) não acusam nada no YAML.
- **Status:** done

## Verification

**Suítes**, rodadas pelo `test-runner`:

- `cli` (`bash test/run.sh`), com o bash do sistema;
- `lint`;
- não há suíte `on-demand`. O bash 3.2 é provado pelo job `test-bash-3.2` do CI, que é o gate dessa versão; o `CLAUDE.md` da raiz não declara uma suíte local para ela (decisão de 2026-12-15).

**CI:** os jobs `lint`, `test` e `test-bash-3.2` verdes no PR final, sem nenhum teste pulado. Antes da `v1.0.0`, o usuário pode conferir a falha por versão diferente com uma tag de teste (por exemplo, `v9.9.9` com o script em `1.0.0`): o job `release` falha no passo 2 e nada é criado. Depois, ele apaga a tag. Esse push precisa da autorização do usuário.

**Opcional, pelo usuário, numa máquina Linux com Docker:** o mesmo `docker build` e `docker run --rm --network none -v "$PWD:/src:ro" claude-pm-test:bash-3.2` do job `test-bash-3.2`, para reproduzir uma falha do bash 3.2 sem esperar o CI.

**Manual, no Linux, pelo usuário, antes da primeira release:**

1. Instalação pelo one-liner do README (depois da `v1.0.0`) e `claude-pm --version`, sem nenhum arquivo do shell alterado.
2. `claude-pm add work --share` e `claude-pm login work`, com login real no navegador. Num segundo terminal, `claude-pm` (conta `main`) ao mesmo tempo. `claude-pm list` mostra os dois e-mails.
3. Cada conta tem o seu login: `ls -l ~/.local/share/claude-pm/accounts/work/.credentials.json` mostra o arquivo com `-rw-------`, e o de `main` continua em `~/.claude/.credentials.json`.
4. `~/.claude` e `~/.claude.json` iguais ao antes: compare uma listagem com `sha256sum` antes e depois.
5. `eval "$(claude-pm init zsh --wrapper)"` (ou o do seu shell) num terminal novo: a tecla Tab completa subcomandos e contas, e `claude` respeita o pin.
6. Tempo: `time (for i in $(seq 20); do claude-pm run -- --version >/dev/null; done)` comparado ao mesmo laço com `claude --version`. A diferença por chamada fica abaixo de 100 ms.
7. `claude-pm remove work` faz o logout e apaga `~/.local/share/claude-pm/accounts/work`, e `~/.claude` continua intacto.
8. `claude-pm update` mostra `already up to date`. `claude-pm uninstall` mantém os dados e lembra das linhas do rc.

**Manual, no WSL, pelo usuário, antes da primeira release:**

1. Instalação pelo one-liner e `claude-pm --version`.
2. Duas contas logadas ao mesmo tempo, em terminais diferentes, com `claude-pm list` mostrando os dois e-mails.
3. Com o Claude Code instalado dentro do WSL, `claude-pm doctor` não mostra o aviso do `claude` do Windows; com o do Windows primeiro no `PATH` (`/mnt/c/...`), mostra.

## Documentação

Escrita pelo `docs-writer` no fim do `/implement`, não por tasks:

- **`README.md`**, em inglês:
  - o que é;
  - plataformas: Linux e WSL; macOS planejado para uma versão futura; Windows nativo não suportado (regra 68);
  - instalação com o one-liner da tag atual e como ler o script antes;
  - `PATH`;
  - início rápido (`add`, `login`, `list`, rodar);
  - tabela de comandos;
  - "Which account is used" (regra 22);
  - pin, `env`, `exec`, `share` e `adopt`;
  - integração com o shell (`init` e `--wrapper`, depois do `compinit`, protegida com `command -v claude-pm`);
  - `update` e `uninstall`;
  - "How it works", com os links oficiais;
  - "Limitations":
    - variáveis de credencial e provedores passam na frente;
    - Console keyless e perfis `ant` não são separados;
    - só Linux e WSL na v1;
    - `.claude-account` de repositórios clonados;
    - use apenas contas suas;
  - migração da versão antiga (`doctor` + `adopt`);
  - desenvolvimento (`bash test/run.sh`, `shellcheck`, e o `docker build`/`docker run` do job `test-bash-3.2` para testar no bash 3.2).
- **`LICENSE`:** MIT, ano 2026, com o nome do autor que o usuário informar.

## Open questions

Nenhuma no momento. As duas perguntas desta spec foram respondidas pelo usuário em 2026-12-15: a primeira release é `1.0.0`, e não há suíte local do bash 3.2 no `CLAUDE.md` da raiz (o job `test-bash-3.2` do CI é o gate, e o comando local fica só no README).

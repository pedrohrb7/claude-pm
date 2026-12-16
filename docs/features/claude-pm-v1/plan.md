# claude-pm v1

- **Date:** 2026-12-15
- **Status:** Implemented
- **Spec:** [spec.md](spec.md)
- **Revisão:** 2026-12-15 - o macOS saiu da v1 e fica para uma versão futura (ver Context e Scope). O plano estava `Approved` e voltou para `Draft` porque o escopo mudou. Regras alteradas: 42, 64, 65 e 66. Regra nova: 68, que aceita só `Linux` e recusa o macOS e qualquer outro sistema.
- **Fechamento:** 2026-12-16 - correção factual, sem mudar escopo nem regras: o Context, o Scope e a regra 67 passam a registrar que o `SPEC.md` da raiz foi removido em 2026-12-15.
- **Nota 2026-12-16:** a feature [editor-integration](../editor-integration/plan.md) altera as regras 21, 22, 25, 32, 34, 35, 36, 37, 41, 43, 44, 45, 47, 50, 55, 61 e 62 deste plano; vale o que está lá.

## Goal

Quem usa o Claude Code com mais de uma conta (pessoal, trabalho, clientes) instala o `claude-pm` com um comando no Linux ou no WSL e passa a rodar cada conta isolada, inclusive ao mesmo tempo em terminais diferentes, sem nunca cair na conta errada por engano e sem que o `claude-pm` toque em tokens.

**Critérios de sucesso:**

1. Uma instalação limpa pelo one-liner, no Linux e no WSL, deixa `claude-pm --version` funcionando, com o sha256 conferido e sem editar nenhum arquivo de configuração do shell.
2. Duas contas logadas ao mesmo tempo, em terminais diferentes, no Linux (verificação manual antes da release, repetida no WSL): `claude-pm list` mostra os dois e-mails, cada conta tem o seu próprio `.credentials.json`, e `~/.claude` e `~/.claude.json` ficam idênticos ao estado de antes.
3. A suíte de testes passa no CI do Linux duas vezes: com o bash do runner e com o bash 3.2 da imagem Docker oficial `bash:3.2`. O `shellcheck -S warning` passa no CLI, no `install.sh` e nos testes.
4. Nenhum caminho testado inicia o `claude` numa conta diferente da pedida: todo nome de conta inexistente (atalho, `run`, pin, `CLAUDE_PM_ACCOUNT`, conta padrão) sai com erro sem executar o `claude`.
5. Com `curl` e `wget` fora do `PATH`, todos os comandos funcionam, exceto `update`.
6. `claude-pm run` adiciona menos de 100 ms antes de executar o `claude`, medido na verificação manual. Com a função `claude` ligada, toda chamada passa por ele.
7. Fora do Linux, o CLI (qualquer comando) e o `install.sh` saem com erro sem criar, baixar ou executar nada: no macOS, com a mensagem de que o macOS ainda não é suportado; em qualquer outro sistema, com a mensagem genérica de sistema não suportado (regra 68).

## Context

- O `claude-pm` nasceu como ferramenta pessoal dentro de um repositório de dotfiles (o `SPEC.md` na raiz deste repositório, só para Linux, com dados em `~/.claude-pm` e sem publicação). Ele já foi removido de lá, e agora vira um projeto próprio e público em `github.com/pedrohrb7/claude-pm`. O `SPEC.md` era histórico: onde ele conflitava com o `PRD.md` ou com este plano, valiam o `PRD.md` e este plano. Ele foi removido da raiz em 2026-12-15, depois da aprovação da `spec.md` da v1 (regra 67), e continua no histórico do git.
- Ter um diretório de configuração por conta, via `CLAUDE_CONFIG_DIR`, é o jeito documentado de manter várias contas logadas ([Authentication - Log in with multiple accounts](https://code.claude.com/docs/en/authentication#log-in-with-multiple-accounts)).
- No Linux (e no WSL, que se comporta como Linux), o Claude Code guarda o login em `.credentials.json`, com modo 0600, dentro do `CLAUDE_CONFIG_DIR` quando ele está definido. Por isso cada conta tem as suas credenciais dentro do próprio diretório, sem que o `claude-pm` toque nelas ([Authentication - Credential management](https://code.claude.com/docs/en/authentication#credential-management)).
- Em 2026-12-15, o usuário decidiu tirar o macOS da v1. Ele vem numa versão futura (ver a nota no Scope). A v1 continua compatível com o bash 3.2, testado no CI do Linux com a imagem `bash:3.2`, e evita extensões GNU quando há alternativa POSIX simples, para facilitar essa versão.
- Este plano segue as decisões de produto do `PRD.md` e as respostas da sessão de 2026-12-15:
  - formato do `config`;
  - nome do pin;
  - função `claude`;
  - `init`;
  - releases no GitHub;
  - CLI em inglês;
  - licença MIT;
  - nenhuma migração do `~/.claude-pm`;
  - lista fixa do `share`;
  - e, depois do primeiro rascunho deste plano: `CLAUDE_CONFIG_DIR` externo substituído com aviso, provedores de nuvem e `ANTHROPIC_PROFILE` no aviso de credencial, executável em symlink, releases por GitHub Actions, `--purge -y`, aviso do `claude` do Windows no WSL e a remoção do `SPEC.md` antigo;
  - e, depois da aprovação, a retirada do macOS da v1 (regras 42, 64, 65, 66 e 68).

## Scope

**In scope:**

- O CLI `claude-pm`: um único script bash, compatível com o bash 3.2, para Linux e WSL, que recusa rodar em qualquer outro sistema, inclusive o macOS (regra 68). Comandos:
  - `run` e o atalho `claude-pm <conta>`;
  - `add`, `adopt`, `login`, `logout`, `status`;
  - `list`/`ls`, `use`, `pin`/`unpin`, `which`/`current`;
  - `env`, `exec`, `share`, `remove`/`rm`, `doctor`;
  - `init`, `update`, `uninstall`;
  - `help` e `--version`.
- Configuração em `${XDG_CONFIG_HOME:-~/.config}/claude-pm/config` e contas em `${XDG_DATA_HOME:-~/.local/share}/claude-pm/accounts/`.
- Integração opt-in com bash, zsh e fish: autocompletar e a função `claude`, as duas via `claude-pm init <shell>`.
- O `install.sh`, as releases com tag no GitHub (o executável e o seu `.sha256`) e o `update` com troca atômica.
- O workflow de CI no GitHub Actions: roda os testes no Linux, com o bash do runner e com a imagem `bash:3.2`, e, num push de tag, publica a release.
- A remoção do `SPEC.md` antigo da raiz, depois da aprovação da `spec.md` da v1 (feita em 2026-12-15).
- O README público em inglês, a licença MIT e a ajuda do CLI em inglês.
- Testes automatizados no Linux. Verificação manual no Linux e no WSL antes da primeira release.

**Out of scope:**

- Seletor interativo (`claude-pm pick`).
- macOS: fora da v1, previsto para uma versão futura. Na v1, o CLI e o `install.sh` só recusam rodar nele (regra 68).
- Windows nativo (MSYS/Git Bash, Cygwin). O CLI e o `install.sh` recusam rodar nele (regra 68). O WSL é suportado e se comporta como Linux.
- Distribuição por npm, Homebrew ou qualquer outro gerenciador de pacotes.
- Verificação automática de atualização ou qualquer acesso à rede fora do `update` e do `install.sh`.
- Migração de dados: nem do `~/.claude`, nem das contas da versão antiga em `~/.claude-pm`. O `doctor` só sugere `adopt`.
- Edição de arquivos de configuração do shell (`.bashrc`, `.zshrc`, `config.fish`) por qualquer comando.
- Separar por conta os logins "keyless" do Claude Console e os perfis Anthropic (`~/.config/anthropic`): eles ficam fora do diretório de configuração. Isso será documentado como limitação.
- Lista configurável do `share`, chaves de `config` além de `default` e a variável `CLAUDE_PM_HOME`.
- Telemetria de qualquer tipo.

**Nota para a versão futura do macOS (não é regra da v1):**

- No macOS, o Claude Code guarda o login no Keychain e associa o item ao `CLAUDE_CONFIG_DIR`, então outra conta lê outro item. Quando o Keychain recusa a gravação (por exemplo, bloqueado numa sessão SSH), o `.credentials.json` de fallback vai para dentro desse diretório. Isso torna o suporte ao Mac viável sem que o `claude-pm` toque no Keychain ([Authentication - Credential management](https://code.claude.com/docs/en/authentication#credential-management)).
- O que essa versão vai precisar, a partir do rascunho aprovado antes desta revisão:
  - o bash 3.2 do sistema e as ferramentas BSD, com `shasum -a 256` no lugar do `sha256sum`;
  - um runner macOS no CI, rodando a suíte com o `/bin/bash` do sistema;
  - verificação manual num Mac real: duas contas logadas ao mesmo tempo, com itens distintos no Keychain, e o `remove` apagando o item da conta;
  - o aviso de que o item do Keychain pode ficar quando `remove` ou `uninstall --purge` rodam sem o `claude`;
  - o caso do Keychain bloqueado (sessão SSH): o login segue e o fallback fica no diretório da conta;
  - no aviso de `PATH` do `install.sh` (regra 55), o rc do bash no Mac é o `~/.bash_profile`;
  - aceitar também `Darwin` na regra 68, retirando a recusa do macOS.

## Business rules

### Armazenamento e caminhos

1. O arquivo de configuração é `$XDG_CONFIG_HOME/claude-pm/config`. Se `XDG_CONFIG_HOME` estiver vazia ou não for um caminho absoluto, ela é ignorada e vale `~/.config`.
2. As contas ficam em `$XDG_DATA_HOME/claude-pm/accounts/<nome>/`, com a mesma regra de fallback (`~/.local/share`). Tanto `claude-pm/` quanto cada `accounts/<nome>/` são criados com modo 700.
3. O `CLAUDE_CONFIG_DIR` repassado ao `claude` é sempre o caminho canônico (com os symlinks resolvidos) e é idêntico em toda execução, mesmo quando `XDG_DATA_HOME` ou o diretório adotado é alcançado por um symlink.
4. A conta `main` é o `~/.claude` original e sempre existe. É executada sem `CLAUDE_CONFIG_DIR` (a variável é removida do ambiente) e é o último fallback. O `claude-pm` nunca cria, altera ou apaga nada em `~/.claude` ou em `~/.claude.json`.
5. Uma conta adotada é um symlink `accounts/<nome>` que aponta para o caminho canônico do diretório adotado. O `CLAUDE_CONFIG_DIR` recebe esse alvo real, nunca o caminho do link.
6. Variáveis de ambiente que o `claude-pm` reconhece:
   - `XDG_CONFIG_HOME` e `XDG_DATA_HOME`;
   - `CLAUDE_PM_ACCOUNT`;
   - `CLAUDE_PM_BIN_DIR` (`install.sh`);
   - `CLAUDE_PM_VERSION` (`install.sh`);
   - `NO_COLOR`.

   O `CLAUDE_PM_HOME` não existe na v1.
7. O `claude-pm` nunca lê, copia ou move tokens nem credenciais. Ele só define variáveis de ambiente e chama o próprio `claude`.

### Arquivo `config`

8. Formato: uma entrada `chave=valor` por linha.
   - Linhas vazias e linhas que começam com `#` são ignoradas.
   - Espaços e `\r` nas pontas da chave e do valor são removidos.
   - O arquivo é lido como texto e nunca é executado.
9. A única chave da v1 é `default`, com o nome da conta padrão. Uma chave desconhecida, ou uma linha sem `=`, gera um aviso no stderr com o arquivo e o número da linha, e a linha é ignorada.
10. Se `default` aparecer mais de uma vez, vale a última ocorrência.
11. `use <nome>` grava a conta padrão:
    - Se já houver uma linha `default=`, a primeira é substituída e as outras são removidas. Se não houver, uma linha é acrescentada no fim.
    - Comentários, outras linhas e a ordem ficam intactos.
    - Cria a pasta e o arquivo se faltarem.
12. Se o `config` for um symlink (por exemplo, versionado num dotfiles), `use` e `remove` editam o alvo e mantêm o link.
13. Nenhum comando grava segredos no `config`.

### Nomes de conta

14. Um nome válido segue `^[a-z0-9][a-z0-9_-]{0,39}$`.
15. Nomes reservados:
    - `main`;
    - todos os subcomandos e aliases: `run`, `add`, `adopt`, `login`, `logout`, `status`, `list`, `ls`, `use`, `pin`, `unpin`, `which`, `current`, `env`, `exec`, `share`, `remove`, `rm`, `doctor`, `init`, `update`, `uninstall`, `help`;
    - o comando oculto `__accounts`.
16. Um nome inválido ou reservado onde se espera um nome novo (`add`, `adopt`) é erro de uso (código 2). Um nome válido que já existe é erro de execução (código 1).

### Leitura dos argumentos (atalho, `run`, `login`, `logout`, `status`)

17. O primeiro argumento é o nome da conta, a menos que comece com `-`. Nesse caso não há nome: a conta é resolvida pelas regras 22 a 25 e todos os argumentos são repassados.
18. Um `--` logo depois do nome, ou na primeira posição, é removido, e tudo o que vem depois é repassado sem interpretação. `run work --continue` e `run work -- --continue` são iguais.
19. No nível de cima, `-h`, `--help` e `--version` são do `claude-pm`. Qualquer outro primeiro argumento que comece com `-` (por exemplo `claude-pm --continue`) vira `run` sem nome e é repassado ao `claude`.
20. `claude-pm` sem argumentos é igual a `run` sem nome. `claude-pm <conta> [args...]` é igual a `run <conta> [args...]` e só vale se a conta existir.
21. **Segurança contra erro de digitação:** `claude-pm wrok`, em que `wrok` não é subcomando nem conta, é comando desconhecido. Sai com código 2 sem chamar o `claude`. `run wrok` sai com código 1 sem chamar o `claude`.

### Escolha da conta

22. Sem nome explícito, vale a primeira regra que bater:
    1. `.claude-account` na pasta atual ou em qualquer pasta acima, até `/`;
    2. `CLAUDE_PM_ACCOUNT`;
    3. `default` do `config`;
    4. `main`.
23. O arquivo `.claude-account` tem o nome da conta numa linha. Espaços e `\r` nas pontas são removidos.
24. Quando uma origem tem conteúdo em formato inválido (fora da regex), ela gera um aviso com a sua localização e é ignorada, e a escolha segue para a próxima regra.
25. **Uma conta inexistente nunca cai para a próxima regra.**
    - Quando uma origem tem um nome válido de uma conta que não existe, o comando sai com código 1 e diz de onde veio o nome (o caminho do `.claude-account`, a variável ou o `config` com a linha), sem chamar o `claude`.
    - `list`, `which` e `doctor` não saem por isso: mostram o problema na linha da origem.
26. Todo processo iniciado pelo `claude-pm` recebe `CLAUDE_PM_ACCOUNT=<nome>` e `CLAUDE_CONFIG_DIR=<dir canônico>`, ou fica sem `CLAUDE_CONFIG_DIR` no caso de `main`.
27. Se `CLAUDE_CONFIG_DIR` estiver definido fora do `claude-pm` (com `CLAUDE_PM_ACCOUNT` vazio), os comandos que iniciam o `claude` substituem o valor pela conta resolvida e mostram um aviso no stderr, sempre, mesmo fora de TTY. O aviso diz o valor ignorado e a conta usada.

### Comandos

28. `run [nome] [-- args...]`:
    - avisa sobre variáveis de credencial (regra 49);
    - mostra `[claude-pm] account: <nome>` no stderr, só se o stderr for TTY;
    - executa o `claude` com os argumentos, substituindo o próprio processo.
29. `add <nome> [--share]` cria `accounts/<nome>` com modo 700. Com `--share`, faz o mesmo que `share`. Termina sugerindo `claude-pm login <nome>`.
30. `adopt <nome> <dir>` registra um diretório existente como conta. Recusa:
    - diretório inexistente;
    - `~/.claude`;
    - qualquer caminho dentro do diretório de dados do `claude-pm`;
    - diretório já adotado por outra conta, comparando caminhos canônicos;
    - nome reservado, inválido ou já usado.
31. `login`, `logout` e `status [nome] [args]` executam, com a conta, `claude auth login`, `claude auth logout` e `claude auth status --text`, mais os argumentos.
32. `list` / `ls`:
    - Mostra a tabela `ACCOUNT / LOGIN / DIRECTORY`, com `main` sempre presente.
    - LOGIN mostra `email (org)`, lido do `.claude.json` da conta (`~/.claude.json` para `main`), ou `(not logged in)`. Não chama o `claude`.
    - Caminhos sob `$HOME` aparecem como `~/...`, e contas adotadas recebem ` (adopted)`.
    - Marcadores: `*` para a conta padrão e `>` para a conta que seria usada na pasta atual. Um rodapé explica os marcadores e a origem da escolha.
33. `use <nome>` grava a conta padrão (regra 11). A conta precisa existir (senão, código 1). `use main` é válido.
34. `pin <nome>`:
    - Cria ou sobrescreve `.claude-account` na pasta atual. A conta precisa existir (senão, código 1).
    - `pin main` é válido.
35. `unpin`:
    - Remove `.claude-account` da pasta atual.
    - Sem o arquivo ali, sai com código 1 e, se houver um pin numa pasta acima, mostra o caminho dele sem apagá-lo.
36. `which` / `current [nome]` mostram a conta resolvida (ou a pedida), o login, a origem da escolha e o diretório.
37. `exec <nome> [--] <cmd...>` exporta o ambiente da conta e executa `cmd`. O nome é obrigatório.
38. `share <nome>`:
    - Cria, na conta, symlinks para `$HOME/.claude/<item>`. A origem é sempre `$HOME/.claude`, mesmo com `CLAUDE_CONFIG_DIR` definido.
    - Só cria o link quando o item existe na origem e ainda não existe no destino. Repetir o comando não muda nada.
    - Lista fixa da v1: `CLAUDE.md`, `settings.json`, `keybindings.json`, `agents`, `commands`, `skills`, `output-styles`, `hooks`, `templates`. `plugins` nunca é compartilhado.
    - Recusa `main` (código 2) e contas adotadas (código 1).
39. `remove` / `rm <nome> [-y|--yes]`:
    - Recusa `main` (código 2).
    - Conta adotada: remove só o symlink e avisa que o diretório foi mantido.
    - Conta normal:
      1. pede confirmação `[y/N]`, salvo com `-y` (só `y` ou `Y` confirma, e EOF conta como não);
      2. roda `claude auth logout` com a conta (uma falha gera aviso e não interrompe);
      3. apaga o diretório.
    - Se era a conta padrão, remove a linha `default` do `config` e avisa.
40. `__accounts`: comando oculto que imprime `main` e as contas, uma por linha. É usado pelo autocompletar.
41. `help`, `-h`, `--help`: ajuda completa em inglês, com exemplos e a ordem de escolha da conta. `--version` imprime `claude-pm <versão>`.
42. Códigos de saída:
    - 0 = ok;
    - 1 = erro de execução (conta inexistente, `claude` ausente, falha de rede ou de checksum, sem permissão de escrita, sistema não suportado da regra 68);
    - 2 = erro de uso (argumento inválido, comando desconhecido, nome reservado ou inválido).

### Integração com o shell (opt-in)

43. `env <nome> [--shell sh|fish]` imprime código que troca a conta do terminal atual, exportando `CLAUDE_CONFIG_DIR` e `CLAUDE_PM_ACCOUNT`. Para `main`, remove `CLAUDE_CONFIG_DIR` e exporta `CLAUDE_PM_ACCOUNT=main`.
    - Sem `--shell`, detecta o shell atual. Se não conseguir detectar, usa `sh`.
    - A saída `sh` serve para o bash e o zsh: `export` e `unset`, com valores entre aspas simples, em que `'` vira `'\''` (nunca `$'...'`).
    - A saída `fish` usa `set -gx` e `set -e`, com valores entre aspas simples, em que `\` e `'` são escapados.
    - Qualquer caminho (com espaço, aspas simples ou barra invertida) chega intacto depois do `eval` em todos os três shells.
    - Se o stdout for TTY, avisa no stderr como usar: `eval "$(claude-pm env work)"`, ou `claude-pm env work | source` no fish.
44. `env --reset [--shell sh|fish]` imprime o código que desfaz o `env`: remove `CLAUDE_CONFIG_DIR` e `CLAUDE_PM_ACCOUNT`.
45. `init <bash|zsh|fish> [--wrapper]`:
    - Imprime no stdout o código de integração do shell: sempre o autocompletar do `claude-pm`, e a função `claude` só com `--wrapper`.
    - Um shell fora da lista é erro de uso (código 2).
    - Se o stdout for TTY, avisa no stderr qual linha pôr no rc: `eval "$(claude-pm init zsh)"`, ou `claude-pm init fish | source`.
    - O antigo `completion <shell>` não existe mais.
46. A função `claude` (`--wrapper`):
    - Transforma `claude args` em `claude-pm run -- args`, sempre, inclusive em `claude auth ...` e `claude --version`.
    - `command claude` ignora a função.
    - O `claude-pm` executa o binário `claude` do `PATH`, nunca a função, então não há recursão.
47. O autocompletar, nos três shells, completa:
    - subcomandos e contas na 1ª posição;
    - contas depois dos subcomandos que recebem conta;
    - diretórios no 2º argumento de `adopt`;
    - `bash`, `zsh` e `fish` depois de `init`, e `sh` e `fish` depois de `env --shell`.

    As contas vêm de `claude-pm __accounts`.

### Avisos, saída e idioma

48. Todas as mensagens, a ajuda e o README são em inglês. Erros e avisos vão para o stderr. Cores só aparecem quando o fd é TTY, `NO_COLOR` está vazia e `TERM` é diferente de `dumb`.
49. Comandos que iniciam o `claude` avisam no stderr, nomeando cada variável, quando qualquer uma destas estiver definida e não vazia, porque elas passam na frente do login da conta ([Authentication precedence](https://code.claude.com/docs/en/authentication#authentication-precedence)):
    - `CLAUDE_CODE_OAUTH_TOKEN`, `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_API_KEY`;
    - `ANTHROPIC_PROFILE`;
    - `CLAUDE_CODE_USE_BEDROCK`, `CLAUDE_CODE_USE_VERTEX`, `CLAUDE_CODE_USE_FOUNDRY`.

    O aviso nunca mostra o valor da variável e não impede a execução.

### `doctor`

50. `doctor` lista:
    - a versão e o caminho do `claude-pm`;
    - o `claude` no `PATH`, com o caminho e `claude --version`;
    - o `config` (existe ou não, chaves desconhecidas, `default` inválida ou inexistente);
    - o diretório de dados;
    - os avisos das regras 27 e 49;
    - cada conta com `ok`, ou `FAIL` quando o diretório adotado sumiu;
    - a conta resolvida na pasta atual, com a origem;
    - no WSL, um aviso quando o `claude` do `PATH` está sob `/mnt/` (o `claude` do Windows, que não entende o caminho Linux do `CLAUDE_CONFIG_DIR`), sugerindo instalar o Claude Code dentro do WSL.
51. Se `~/.claude-pm/accounts` existir (dados da versão antiga), o `doctor` mostra um aviso, não uma falha, e sugere `claude-pm adopt <name> <dir>` para cada subpasta.
52. `doctor` sai com código 1 se houver algum `FAIL`. Avisos não mudam o código.

### Instalação, atualização e desinstalação

53. As releases ficam no GitHub Releases de `github.com/pedrohrb7/claude-pm`, com tags `vX.Y.Z`. Cada release tem dois assets: `claude-pm` e `claude-pm.sha256`. Elas são publicadas só pelo workflow de CI (regras 65 e 66), nunca à mão.
54. O `install.sh` é servido pela URL raw da tag, e o README mostra o one-liner da tag atual (`curl -fsSL <url-raw-da-tag>/install.sh | bash`). Ele:
    - baixa a release mais recente (`/releases/latest/download/`) ou a tag em `CLAUDE_PM_VERSION`, aceita com ou sem `v`;
    - confere o sha256 e nunca instala um arquivo não conferido;
    - grava em `${CLAUDE_PM_BIN_DIR:-~/.local/bin}/claude-pm` com modo 755, criando a pasta se faltar.
55. Depois de instalar, o `install.sh`:
    - avisa quando a pasta de destino não está no `PATH` e imprime a linha para acrescentar, no formato do shell do usuário (`$SHELL`), sem editar nenhum arquivo;
    - termina mostrando a versão instalada e a linha de `init` para o rc.
56. O `install.sh` sobre uma instalação existente substitui o executável (como um `update`) e mostra a versão anterior e a nova. Nunca toca no `config` nem nas contas.
57. `update [--version X]`:
    - Baixa a release mais recente, ou a `X`, com `curl` ou `wget`, o que existir, e confere o sha256.
    - Substitui o executável de forma atômica: baixa para um arquivo temporário na mesma pasta e depois o move por cima.
    - Mostra a versão anterior e a nova. `--version` permite voltar a uma versão anterior.
    - Se o executável em uso for um symlink (por exemplo, para um checkout de desenvolvimento), recusa com código 1, sem baixar nada. Explica que essa instalação não veio do `install.sh` e que deve ser atualizada pela origem do link.
58. Se a versão baixada for igual à instalada, o `update` diz que já está atualizado, não substitui nada e sai com 0.
59. Falha de rede, checksum diferente, falta de `curl` e de `wget`, ou falta de permissão de escrita: o `update` sai com código 1, o executável instalado fica intacto e o temporário é apagado.
60. `update` e `install.sh` são os únicos pontos que acessam a rede. Nenhum comando verifica atualizações sozinho.
61. `uninstall`:
    - Remove só o executável, sem pedir confirmação. Se o executável em uso for um symlink, remove só o link e mantém o alvo, dizendo isso na saída.
    - Mantém o `config` e as contas e imprime os caminhos mantidos.
    - Lembra o usuário de remover as linhas de `init` e de `PATH` do rc.
62. `uninstall --purge [-y|--yes]`:
    1. pede confirmação `[y/N]`, salvo com `-y`/`--yes` (só `y` ou `Y` confirma, e EOF conta como não, cancelando com saída 0);
    2. roda `claude auth logout` em cada conta não adotada (uma falha gera aviso e não interrompe);
    3. apaga o diretório de dados (`claude-pm/` sob `XDG_DATA_HOME`) e o de configuração (`claude-pm/` sob `XDG_CONFIG_HOME`);
    4. apaga o executável (ou só o link, como na regra 61).

    Ao fim, imprime o que foi removido.
63. Nenhuma forma de `uninstall` toca em `~/.claude`, `~/.claude.json` ou nos diretórios adotados. No `--purge`, as contas adotadas perdem só o symlink, e um `config` que é symlink perde só o link: o alvo é mantido.

### Portabilidade

64. O CLI e o `install.sh` rodam no Linux e no WSL, com o bash 3.2 ou mais novo e as ferramentas GNU/coreutils desses sistemas. As ferramentas BSD não são requisito da v1.
    - Em tempo de execução, o CLI depende só do `claude`.
    - O `update` e o `install.sh` dependem também de `curl` ou `wget` e do `sha256sum`.
    - Quando uma extensão GNU tem uma alternativa POSIX simples, o CLI e o `install.sh` usam a forma POSIX, para facilitar a versão futura do macOS.

### CI e publicação

65. Todo push e pull request roda, no GitHub Actions, num runner Linux:
    - a suíte de testes com o bash do runner;
    - a mesma suíte com o bash 3.2 da imagem Docker oficial `bash:3.2`, com as ferramentas da regra 64 disponíveis;
    - o `shellcheck`.

    Não há runner macOS na v1.
66. Um push de tag `vX.Y.Z`:
    - roda o mesmo conjunto de verificações da regra 65, inclusive a suíte com o bash 3.2;
    - só publica a release se todas passarem;
    - publica a release com `claude-pm` e `claude-pm.sha256`;
    - garante que `claude-pm --version` do asset publicado imprime a versão da tag.

    Uma tag cuja versão não bate com a do script falha sem publicar nada.
67. Quando a `spec.md` da v1 for aprovada, o `SPEC.md` antigo é removido da raiz do repositório (o histórico do git o preserva). Cumprida em 2026-12-15: o `SPEC.md` foi removido com o sim do usuário, depois da aprovação da `spec.md`.

### Plataforma não suportada

68. O CLI e o `install.sh` só rodam quando `uname -s` é `Linux` (o WSL também responde `Linux`). Em qualquer outro sistema, recusam rodar:
    - a checagem vem antes de qualquer outra ação, em todo comando do CLI, inclusive `help`, `--version`, `update` e `uninstall`;
    - saem com código 1 e uma mensagem em inglês no stderr:
      - no macOS (`Darwin`), a mensagem diz que o macOS ainda não é suportado;
      - em qualquer outro sistema (por exemplo FreeBSD, ou MSYS/Git Bash e Cygwin no Windows nativo), uma mensagem genérica de sistema não suportado, com o nome que o `uname -s` devolveu;
    - não criam, alteram nem apagam nenhum arquivo ou pasta, não acessam a rede e não chamam o `claude`.

## Edge cases

| Situação | Comportamento esperado |
|---|---|
| `claude` ausente do `PATH` | `run`, `login`, `logout`, `status` e `exec` (quando o comando é o `claude`) saem com 1 e uma mensagem clara. `add`, `use`, `pin`, `list`, `env` e `init` funcionam. `doctor` marca `FAIL`. |
| `remove` ou `uninstall --purge` sem `claude` | Avisa que o logout não foi feito e segue depois da confirmação. O `.credentials.json` da conta some junto com o diretório. |
| CLI ou `install.sh` rodando no macOS (`uname -s` = `Darwin`), inclusive um executável copiado à mão | Código 1 com a mensagem de que o macOS ainda não é suportado. Nada é criado, baixado ou executado (regra 68). Para tirar um executável copiado à mão, basta apagar o arquivo. |
| CLI ou `install.sh` rodando em outro sistema que não Linux (FreeBSD, MSYS/Git Bash ou Cygwin no Windows nativo) | Código 1 com a mensagem genérica de sistema não suportado, com o nome do sistema. Nada é criado, baixado ou executado (regra 68). |
| Pin, `CLAUDE_PM_ACCOUNT` ou `default` apontando para conta removida | Código 1 com a origem, sem chamar o `claude` (regra 25). |
| Nome de conta com formato inválido no pin, na variável ou no `config` | Aviso com a localização, a origem é ignorada e a escolha segue para a próxima regra. |
| Diretório adotado apagado depois | `list` mostra o problema, `doctor` dá `FAIL` (código 1), `run` com essa conta sai com 1 e `remove` apaga só o symlink. |
| Pasta em `accounts/` com nome inválido ou reservado (criada à mão) | É ignorada por `list` e pelo autocompletar, e o `doctor` mostra um aviso. |
| `CLAUDE_CONFIG_DIR` definido à mão ou por alias antigo, com a função `claude` ligada | O `run` usa a conta resolvida e avisa no stderr (regra 27). |
| `HOME`, `XDG_*` ou o diretório adotado com espaço, aspas simples ou barra invertida | Funciona em todos os comandos. O `env` produz código válido nos três shells. |
| `XDG_DATA_HOME` relativo | É ignorado e vale `~/.local/share` (o mesmo para `XDG_CONFIG_HOME`). |
| `config` versionado e com symlink | `use` e `remove` editam o alvo. `uninstall --purge` remove só o link. |
| `config` com `\r` (editado no Windows), comentários ou chave desconhecida | `\r` é removido, comentários são ignorados e a chave desconhecida gera um aviso. |
| `claude-pm --version` com intenção de ver a versão do `claude` | Mostra a versão do `claude-pm`. A do `claude` sai por `claude-pm run -- --version` ou pela função `claude`. |
| zsh sem `compinit` carregado quando o `init zsh` roda | O autocompletar não é registrado e não aparece erro. A função `claude` funciona. O README orienta a pôr a linha depois do `compinit`. |
| Linha de `init` ainda no rc depois do `uninstall` | O shell mostra "command not found" ao abrir. O `uninstall` já lembra de remover a linha, e o README sugere protegê-la com `command -v claude-pm`. |
| `update` sem permissão de escrita na pasta do executável | Código 1, nada é alterado, e a mensagem mostra a pasta. |
| `update` com rede caindo no meio do download | Código 1, o temporário é apagado e o executável fica intacto. |
| `update` com o executável instalado por symlink (checkout de desenvolvimento) | Código 1, sem baixar nada, com a explicação (regra 57). `uninstall` remove só o link e mantém o alvo (regra 61). |
| `uninstall --purge` num script sem TTY e sem `-y` | EOF conta como não: nada é apagado e a saída é 0. |
| Tag publicada com versão diferente da do script | O workflow falha e não publica a release (regra 66). |
| `CLAUDE_PM_VERSION` com uma tag que não existe | O `install.sh` sai com erro dizendo que a versão não foi encontrada e não instala nada. |
| Pasta do `CLAUDE_PM_BIN_DIR` fora do `PATH` | O `install.sh` avisa e imprime a linha certa para o shell do usuário (`export PATH=...` ou `fish_add_path ...`). |
| Duas contas rodando ao mesmo tempo | Cada processo tem o seu `CLAUDE_CONFIG_DIR`. O `claude-pm` não guarda estado de execução. |
| Logins "keyless" do Console ou perfis `ant` | Não são separados por conta. Fica documentado como limitação no README, e o `doctor` não tenta resolver. |
| WSL com o `claude` do Windows no `PATH` (`/mnt/c/...`) | O `run` segue normalmente. O `doctor` avisa e sugere instalar o Claude Code dentro do WSL (regra 50). |
| `ANTHROPIC_PROFILE` ou `CLAUDE_CODE_USE_BEDROCK` definida | O `run` avisa que ela passa na frente do login da conta e segue (regra 49). |

## Approach

### Fluxos principais

| Fluxo | Passos do usuário | Resultado |
|---|---|---|
| Primeira instalação | Roda o one-liner do README. | Executável em `~/.local/bin`, sha256 conferido, aviso de `PATH` se necessário e a linha de `init` sugerida. |
| Ligar a integração | Acrescenta `eval "$(claude-pm init zsh --wrapper)"` no rc (ou o equivalente em bash ou fish) e abre um novo terminal. | Autocompletar ativo, e `claude` passa a respeitar o pin, o `env` e a conta padrão. |
| Nova conta | `claude-pm add work --share`, depois `claude-pm login work`. | A conta é criada com as configurações compartilhadas, e o login acontece no navegador. |
| Conta antiga do dotfiles | `claude-pm doctor` sugere a adoção, e o usuário roda `claude-pm adopt work ~/.claude-pm/accounts/work`. | A conta fica disponível sem copiar nada. |
| Uso diário por pasta | `claude-pm pin work` no repositório, depois `claude` (com a função) ou `claude-pm`. | Abre a conta `work` em qualquer subpasta. |
| Trocar o terminal inteiro | `eval "$(claude-pm env personal)"`, ou `claude-pm env personal \| source` no fish. | Os comandos seguintes usam `personal` até `env --reset`. |
| Outra ferramenta com a conta | `claude-pm exec work -- code .` | O editor herda o `CLAUDE_CONFIG_DIR` da conta. |
| Atualizar | `claude-pm update` | Mostra a versão anterior e a nova, ou "already up to date". |
| Desinstalar | `claude-pm uninstall` (ou `--purge`). | Remove o executável, lista o que foi mantido e lembra das linhas do rc. |

### Estados por comando

| Comando | Sucesso | Vazio | Erro | Sem permissão | Offline |
|---|---|---|---|---|---|
| `run` / atalho | Executa o `claude`, com banner só em TTY. | Sem contas: usa `main`. | Conta inexistente: 1. Comando desconhecido: 2. | n/a | Não depende da rede. |
| `list` | Tabela com marcadores e rodapé. | Só a linha `main`, e o rodapé sugere `add`. | Problemas na linha da origem, saída 0. | Diretório ilegível: aviso na linha. | Não depende da rede. |
| `add` / `adopt` | Mensagem e próximo passo (`login`). | n/a | Nome inválido ou reservado: 2. Já existe ou diretório inválido: 1. | Sem escrita no diretório de dados: 1, com o caminho. | Não depende da rede. |
| `use` / `pin` / `unpin` | Confirma o que foi gravado ou removido, com o caminho. | `unpin` sem arquivo: 1, com o pin acima, se houver. | Conta inexistente: 1. | Sem escrita no `config` ou na pasta: 1, com o caminho. | Não depende da rede. |
| `env` / `init` | Código no stdout, mais a dica no stderr se for TTY. | n/a | Shell ou argumento inválido: 2. Conta inexistente: 1. | n/a | Não depende da rede. |
| `remove` | Confirmação, logout e remoção, com o aviso de conta padrão se for o caso. | n/a | `main`: 2. Inexistente: 1. EOF ou `n`: cancela, com saída 0. | 1, com o caminho. | O logout pode falhar: aviso, e segue. |
| `doctor` | Relatório com `ok` ou `FAIL` e avisos. | Sem contas: só `main`. | Algum `FAIL`: 1. | Mostrado como `FAIL`. | Não depende da rede. |
| `update` | Versão anterior e nova. | Já atualizado: 0. | Checksum ou versão inexistente: 1. | 1, com a pasta. | 1, com "could not download". |
| `uninstall` | Lista do que foi removido e do que foi mantido. | n/a | n/a | 1, com o caminho. | `--purge`: o logout pode falhar com aviso, e segue. |

### Testes e verificação (nível de produto)

- Suíte sem dependências, com um `claude` falso que registra o ambiente e os argumentos. Roda com `HOME` que tem espaço no nome e nunca chama o `claude` real nem a rede.
- No CI, a suíte roda no Linux com o bash do runner e, de novo, com o bash 3.2 da imagem `bash:3.2` (regra 65).
- Cobertura:
  - cada regra numerada acima, inclusive a recusa da regra 68, simulando no Linux outros valores de `uname -s`: `Darwin` (mensagem do macOS) e, por exemplo, `FreeBSD`, `MINGW64_NT-10.0` e `CYGWIN_NT-10.0` (mensagem genérica), sempre sem nada criado, sem rede e sem chamar o `claude`;
  - o `env` avaliado de verdade com `sh`, `bash`, `zsh` e `fish` (quando presentes);
  - o `init` de cada shell passando na checagem de sintaxe do próprio shell.
- O `update` e o `install.sh` são testados contra uma origem local de releases (sem internet): sucesso, checksum diferente, versão inexistente e "já atualizado".
- Verificação manual no Linux antes da primeira release:
  - instalação pelo one-liner;
  - duas contas logadas ao mesmo tempo, em terminais diferentes, cada uma com o seu `.credentials.json` dentro do próprio diretório;
  - `list` com os dois e-mails;
  - `~/.claude` e `~/.claude.json` intactos;
  - `remove` fazendo logout e apagando o diretório da conta;
  - o tempo do `run`.
- Verificação manual no WSL antes da primeira release:
  - instalação pelo one-liner;
  - duas contas logadas ao mesmo tempo, com `list` mostrando os dois e-mails;
  - `doctor` sem o aviso do `claude` do Windows quando o Claude Code está instalado dentro do WSL.

## Risks & mitigations

| Risco | Mitigação |
|---|---|
| Uma versão futura do Claude Code muda a forma de associar as credenciais ao `CLAUDE_CONFIG_DIR`. | O comportamento vem da documentação oficial (citada no Context). A verificação manual no Linux entra em cada release, e o README aponta a fonte. |
| O formato do `.claude.json` (`oauthAccount`) muda e o `list` deixa de mostrar o e-mail. | A leitura é tolerante: um campo ausente mostra `(not logged in)` ou `(unknown)`, sem quebrar. O `status` continua usando o `claude auth status`. |
| A função `claude` muda o comportamento de quem tinha um alias com `CLAUDE_CONFIG_DIR`. | É opt-in (`--wrapper`), há o aviso da regra 27, e `command claude` ignora a função. |
| A compatibilidade com o bash 3.2 regride sem ninguém perceber. | O CI roda a suíte com a imagem `bash:3.2` em todo push e PR, e nenhuma release sai sem ela passar (regras 65 e 66). |
| A imagem `bash:3.2` é baseada no Alpine: traz só o bash (em `/usr/local/bin/bash`), e as outras ferramentas são as do BusyBox, não as GNU da regra 64 ([Docker Hub - bash](https://hub.docker.com/_/bash)). A suíte pode falhar por diferença de ferramenta, e não de bash. | O job instala no contêiner as ferramentas GNU que o CLI e a suíte usam, para que ele teste só a versão do bash. O detalhe fica na spec. |
| O código passa a depender de extensões GNU e a versão do macOS fica cara. | A regra 64 manda usar a forma POSIX quando ela é simples. A revisão de código confere isso, e a nota do Scope lista o que a versão do Mac vai precisar. |
| Quem usa macOS instala a v1 e não entende por que nada funciona. | A recusa é imediata, com mensagem clara (regra 68), e o README diz que a v1 é só para Linux e WSL e que o macOS vem depois. |
| O one-liner `curl \| bash` executa código remoto. | URL fixa da tag, HTTPS, sha256 conferido antes de instalar, e o README mostra como baixar e ler o script antes de rodar. |
| O `--purge` apaga dados por engano. | Confirmação `[y/N]`, que só é pulada com `-y`/`--yes` explícito. EOF conta como não, e o comando nunca toca em `~/.claude` nem nos alvos de symlink. |
| O usuário apaga a conta sem fazer logout antes. | `remove` e `--purge` sempre tentam o `claude auth logout` antes e avisam quando não conseguem. |

## Open questions

Nenhuma no momento. As sete perguntas do rascunho anterior foram respondidas em 2026-12-15 e viraram as regras 27, 49, 50, 57, 61, 62, 65, 66 e 67. A pergunta deixada pela retirada do macOS (outros sistemas além do macOS) foi respondida em 2026-12-15 e ampliou a regra 68: só `Linux` é aceito.

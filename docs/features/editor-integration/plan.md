# Integração com editores (Neovim e VS Code)

- **Date:** 2026-12-16
- **Status:** Implemented
- **Spec:** [spec.md](spec.md)
- **Versão alvo:** 1.1.0 (adições compatíveis com a v1; a única mudança de comportamento é a escolha por nome explícito valer para os processos filhos, regras 39 a 49)
- **Revisão:** 2026-12-16 - respostas do usuário às duas perguntas do primeiro rascunho: a dica de correção vale para todo comando que inicia processos (regras 50 e 51), e uma conta escolhida por nome explícito ganha do pin nos processos filhos (regras 39 a 49, interpretação a confirmar na revisão do usuário). Ajustadas as regras 1, 2, 10 e 14, os edge cases, os riscos e os testes.

## Goal

Quem usa o `claude-pm` abre o Claude Code dentro do editor já na conta certa para a pasta, sem passar o nome da conta: no Neovim por `claude-pm exec -- nvim`, e no painel de chat da extensão do VS Code apontando `claudeCode.claudeProcessWrapper` para o próprio `claude-pm`. Quando o usuário escolhe a conta pelo nome (`claude-pm exec work -- nvim`, `claude-pm exec work -- code .`), essa conta vale para tudo o que o programa iniciar, mesmo em pastas com pin. A escolha segue as mesmas garantias da v1, e o `claude-pm` continua sem editar arquivos de outras ferramentas.

**Critérios de sucesso:**

1. Com o wrapper ligado, abrir o painel do VS Code numa pasta com pin faz todas as chamadas da extensão (sessão principal e auxiliares, como `auth status --json`) rodarem com a conta do pin. Coberto na suíte com um binário falso e confirmado na verificação manual no Linux desktop e no WSL.
2. Nenhum caminho testado do modo wrapper ou do `exec` sem nome executa o programa numa conta diferente da resolvida: conta inexistente sai com código 1, sem executar nada (regra 25 da v1).
3. No modo wrapper, o `claude-pm` não escreve nada no stdout antes de executar o binário, e adiciona menos de 100 ms por chamada (mesma meta do critério 6 da v1), medido na verificação manual.
4. `init vscode`, `doctor`, `uninstall` e `install.sh` deixam todos os `settings.json` do VS Code idênticos, byte a byte, ao estado de antes (verificado na suíte).
5. `claude-pm exec -- nvim` numa pasta com pin abre o Neovim com o ambiente dessa conta, e `claude-pm exec <conta> -- nvim` força a conta pedida mesmo com pin.
6. Dentro de `claude-pm exec work -- nvim`, um `claude-pm` ou a função `claude` no `:terminal`, numa pasta com pin para outra conta, usa `work`; dentro de `claude-pm exec -- nvim` (sem nome), usa o pin da pasta. Uma instância nova do VS Code aberta por `claude-pm exec work -- code .` numa pasta com pin para outra conta abre o painel com `work`. Coberto na suíte e confirmado na verificação manual.
7. Toda saída por conta inexistente em comando que inicia processos traz a dica de correção da origem (regra 50), com os mesmos códigos de saída da v1.
8. A suíte inteira da v1 continua passando sem mudança de expectativa (fora das regras alteradas aqui), com o bash do runner e com o bash 3.2, e o `shellcheck -S warning` passa (regras 65 e 66 da v1).

## Context

- A v1 ([plano](../claude-pm-v1/plan.md), `Implemented`) já tem `exec <nome>`, a ordem de escolha pin > `CLAUDE_PM_ACCOUNT` > `default` > `main` (regra 22 da v1) e a garantia de nunca cair sem aviso em outra conta (regra 25 da v1). Faltava abrir os editores sem repetir o nome da conta e ligar o painel do VS Code, que inicia o Claude Code por conta própria e ignora a função `claude` do shell.
- O `PRD.md` já registra as decisões de produto: o mesmo executável serve o terminal, o Neovim e o VS Code (como `claudeCode.claudeProcessWrapper`), e o `claude-pm` nunca edita arquivos de configuração de outras ferramentas: imprime o trecho, o usuário aplica, e `doctor` e `uninstall` só informam.
- A doc oficial da extensão descreve o `claudeProcessWrapper` como o executável usado para iniciar o processo do Claude, que recebe o caminho do binário embutido como primeiro argumento quando ele existe. Ligar o wrapper muda outros comportamentos: a conversa pode começar em outro modo de permissão, o acesso a terminais e abas fica indisponível, e, quando o wrapper é o próprio `claude`, ele precisa ser v2.1.339 ou mais novo. A extensão não expande `~` ([VS Code extension settings - Startup settings](https://code.claude.com/docs/en/vs-code-settings.md)).
- Teste manual (spike) em 2026-12-16, VS Code 1.151.0, extensão `anthropic.claude-code` 2.1.348, com um script wrapper:
  - a extensão inicia o wrapper com a pasta do workspace como pasta de trabalho, e o primeiro argumento é o binário embutido (`.../resources/native-binary/claude`);
  - várias chamadas passam pelo wrapper: a sessão principal (`--output-format stream-json ...`) e auxiliares (`auth status --json`, `--setting-sources user workspace-trust --json`);
  - `CLAUDE_CONFIG_DIR` chega vazio, e o painel abriu com a conta do pin;
  - no código da extensão, com o wrapper ligado, a ferramenta que lê comandos recentes dos terminais integrados não é registrada, o recurso de terminal fica desligado e o ajuste automático do modo de permissão padrão é pulado (coerente com a doc acima);
  - terminal integrado: o VS Code (aberto sem `CLAUDE_CONFIG_DIR`) grava o lock em `~/.claude/ide` e injeta `CLAUDE_CODE_SSE_PORT` no terminal; o `claude` da conta pinada, com outra pasta de configuração, conectou ao VS Code via `/ide` e recebeu a seleção de linhas. Nenhum lock file precisa ser tocado.
- O Settings Sync do VS Code sincroniza as configurações de usuário, exceto as de escopo `machine`/`machine-overridable` e as listadas em `settingsSync.ignoredSettings` ([VS Code - Settings Sync](https://code.visualstudio.com/docs/configure/settings-sync)). A doc da extensão não diz o escopo do `claudeProcessWrapper`.
- Discovery concluído com o usuário em 2026-12-16. Nas respostas ao primeiro rascunho, o usuário decidiu que "ao explicitamente passar uma conta, ela é usada no lugar da conta pinada", inclusive no painel do VS Code aberto por `claude-pm exec work -- code .`. Hoje todo lançamento exporta `CLAUDE_PM_ACCOUNT`, inclusive quando a conta veio do pin, e a regra 22 da v1 põe o pin acima dessa variável; por isso o processo filho não sabe se a conta foi escolhida por nome. As regras 39 a 49 criam a "escolha explícita herdada" para isso; o mecanismo fica para a spec.
- Este plano altera as regras 21, 22, 25, 32, 34, 35, 36, 37, 41, 43, 44, 45, 47, 50, 55, 61 e 62 da v1; onde houver conflito, valem as regras daqui. Todas as outras regras da v1 continuam valendo como estão.

## Scope

**In scope:**

- `exec` com o nome da conta opcional (`claude-pm exec -- <cmd>`), resolvendo a conta pela pasta atual.
- Modo wrapper: `claude-pm <caminho absoluto de um executável> [args...]`, para o `claudeCode.claudeProcessWrapper`.
- Escolha explícita herdada: a conta escolhida por nome vale para os processos filhos e ganha do pin quando eles resolvem a conta sem nome.
- Dica de correção em todo erro de conta inexistente dos comandos que iniciam processos.
- `claude-pm init vscode`: imprime a linha do `settings.json` com o caminho absoluto do `claude-pm` e os passos para ligar.
- `install.sh`: no fim, os passos do VS Code ao lado da dica do shell.
- `doctor`: linha informativa sobre o wrapper nos `settings.json` conhecidos.
- `uninstall`: aviso para remover a configuração do VS Code quando ela aponta para este `claude-pm`.
- Ajuda do CLI e autocompletar (`init` completa `vscode`).
- Versão 1.1.0, publicada pelo fluxo de release da v1 (regras 53 e 66 da v1).
- Testes automatizados no Linux e verificação manual no Linux desktop e no WSL.

**Out of scope:**

- Edição automática de qualquer `settings.json` do VS Code, por qualquer comando.
- Aliases criados pelo `claude-pm` (o README só sugere um para o Neovim).
- Conta por aba no claudinho.nvim: a conta é a da abertura do Neovim.
- Saída para scripts do `which` (formato estável para máquinas).
- `claude-pm usage` (continua em `OPEN_QUESTIONS.md`).
- VS Code Insiders, VSCodium e Cursor: o README diz que a mesma linha deve funcionar, sem teste; o `doctor` e o `uninstall` não procuram esses arquivos.
- O `settings.json` de workspace (`.vscode/settings.json`): o `doctor` e o `uninstall` não o leem.
- Workspaces multi-root e janela sem pasta: sem regra própria; o comportamento da extensão não é documentado e vira verificação manual.
- macOS (continua fora, regra 68 da v1).
- Mudanças específicas no terminal integrado do VS Code: `claude-pm` e a função `claude` do `init --wrapper` já seguem o pin (e a escolha herdada, regra 40).
- Detectar se o `code .` reaproveitou uma instância já aberta do VS Code (regra 49).

## Business rules

### `exec` sem nome (Neovim e qualquer outro programa)

1. `claude-pm exec -- <cmd> [args...]` resolve a conta pela pasta atual, com a ordem da regra 40 (escolha herdada > pin > `CLAUDE_PM_ACCOUNT` > `default` > `main`), e executa `cmd` com o ambiente dessa conta (regra 26 da v1). A resolução acontece uma única vez, na abertura: o programa e tudo o que ele iniciar herdam essa conta, e uma troca de pasta dentro dele (por exemplo `:cd` no Neovim) não troca a conta. Quem resolve a conta de novo dentro dele (um `claude-pm` no `:terminal`, a função `claude`) segue a regra 41.
2. Sem nome, o `--` é obrigatório e vem logo depois de `exec`. `claude-pm exec <conta> [--] <cmd>` continua igual à v1 (regra 37 da v1), com o `--` opcional; o nome explícito ganha do pin e de qualquer outra origem, e vira a escolha herdada do programa (regra 39).
3. A leitura dos argumentos de `exec` é:
   - primeiro argumento `--`: sem nome; o próximo argumento é o comando;
   - primeiro argumento que começa com `-` e não é `--`: erro de uso (código 2);
   - qualquer outro primeiro argumento: é o nome da conta, como na v1 (um nome que não é conta sai com código 1, sem executar nada).
4. `claude-pm exec` sem argumentos, ou `claude-pm exec --` sem comando, é erro de uso (código 2), com a ajuda de uso mostrando as duas formas.
5. A conta resolvida sem nome segue as regras 24, 25 e 27 da v1: origem em formato inválido gera aviso e é ignorada; conta inexistente sai com código 1, cita a origem e não executa o comando; `CLAUDE_CONFIG_DIR` definido fora do `claude-pm` é substituído com aviso.
6. O comando é procurado como na v1: com `/`, precisa ser um arquivo regular executável; sem `/`, é procurado no `PATH`. Não encontrado: código 1, `command not found: <cmd>`.
7. O `claude-pm` não cria aliases nem edita arquivos do Neovim.

### Modo wrapper (VS Code)

8. O modo wrapper é acionado quando o primeiro argumento do `claude-pm` começa com `/`. Nomes de conta nunca começam com `/` (regra 14 da v1) e nenhum subcomando começa com `/`, então não há ambiguidade.
9. O primeiro argumento precisa ser o caminho de um arquivo regular executável, com qualquer nome (não precisa se chamar `claude`). Caminho inexistente, diretório ou arquivo sem permissão de execução: código 1, mensagem `not an executable: <caminho>` no stderr, nada é executado. Nunca é tratado como conta ou comando desconhecido.
10. A conta é resolvida pela pasta de trabalho do processo, com a ordem da regra 40: uma escolha herdada (por exemplo, VS Code aberto por `claude-pm exec work -- code .`) ganha do pin. O modo wrapper não recebe nome explícito.
11. O binário recebe exatamente os argumentos que vieram depois do caminho, na mesma ordem e sem interpretação (inclusive um `--`), com o ambiente da conta (regra 26 da v1): `CLAUDE_PM_ACCOUNT=<conta>` e `CLAUDE_CONFIG_DIR=<dir canônico>`, ou sem `CLAUDE_CONFIG_DIR` para `main` (regra 4 da v1). O processo do `claude-pm` é substituído pelo binário, então stdin, stdout, stderr, código de saída e sinais são os do binário.
12. No modo wrapper, o `claude-pm` nunca escreve no stdout (a extensão conversa com o binário pelo stdout). Avisos vão só para o stderr: os das regras 24, 27 e 49 da v1 continuam valendo. O banner `[claude-pm] account: <conta>` segue a regra 28 da v1: só aparece quando o stderr é TTY.
13. Cada chamada resolve a conta de novo, de forma independente. O `claude-pm` não guarda estado entre chamadas.
14. Erros no modo wrapper seguem a regra 25 da v1: código 1, nada é executado, nunca cai para outra conta (nem para `main`). A mensagem no stderr traz a conta, a origem e a dica de correção da regra 50.
15. Conta adotada cujo diretório sumiu: código 1, mesma mensagem do `run` da v1 (edge case de diretório adotado apagado da v1), nada é executado.
16. Sem o binário embutido, a extensão passa só opções: o primeiro argumento começa com `-` e cai na regra 19 da v1 (`run` sem nome, com o `claude` do `PATH`). Sem nenhum argumento, vale a regra 20 da v1. Nenhuma mudança de comportamento nesses dois casos.
17. O modo wrapper não depende da rede e não cria, altera ou apaga nenhum arquivo.

### `init vscode`

18. `claude-pm init vscode` imprime no stdout uma única linha, pronta para colar dentro do objeto de nível de cima do `settings.json`:
    `"claudeCode.claudeProcessWrapper": "<caminho absoluto do claude-pm>"`
    - o caminho é o do executável em uso (o mesmo da primeira linha do `doctor`), absoluto e já expandido: sem `~`, sem variáveis e sem trechos relativos, porque a extensão não expande `~`;
    - um symlink não é resolvido: imprime o caminho do link;
    - o valor é um texto JSON válido: `"` e `\` no caminho são escapados.
19. Os passos vão para o stderr, sempre (não só em TTY), para que o stdout fique só com a linha. Eles dizem:
    1. abrir as configurações em JSON: no Linux desktop, "Preferences: Open User Settings (JSON)"; no WSL, "Preferences: Open Remote Settings (JSON) (WSL)";
    2. colar a linha dentro das chaves de nível de cima (com vírgula, se houver outra entrada depois);
    3. rodar "Developer: Reload Window";
    4. conferir com `claude-pm which` na pasta do workspace qual conta o painel vai usar;
    5. a limitação conhecida: com o wrapper ligado, a extensão desliga o acesso a terminais e abas e a conversa pode começar em outro modo de permissão.
20. O WSL é detectado como no `doctor` da v1 (regra 50 da v1). Fora do WSL, valem os passos do Linux desktop.
21. `init vscode` não aceita `--wrapper` nem outros argumentos: erro de uso (código 2). `init` sem alvo, ou com um alvo fora de `bash`, `zsh`, `fish` e `vscode`, continua erro de uso (regra 45 da v1).
22. `init vscode` não lê nem escreve nenhum arquivo do VS Code.

### `install.sh`

23. No fim de uma instalação ou atualização pelo `install.sh`, junto com a dica do shell (regra 55 da v1), aparecem os passos do VS Code com a mesma linha e os mesmos passos de `init vscode` (regras 18 a 20), usando o caminho de destino real da instalação (`${CLAUDE_PM_BIN_DIR:-~/.local/bin}/claude-pm`, expandido).
24. Quando o `install.sh` não mostra a dica do shell (versão já instalada, regra 56 da v1), também não mostra os passos do VS Code.
25. O `install.sh` não edita nenhum arquivo do VS Code.

### `doctor`

26. Arquivos conhecidos do VS Code, procurados em todo sistema suportado:
    - Linux desktop: `${XDG_CONFIG_HOME:-~/.config}/Code/User/settings.json` (com o fallback da regra 1 da v1 para `XDG_CONFIG_HOME` vazio ou relativo);
    - WSL/Remote: `~/.vscode-server/data/Machine/settings.json`.
27. Para cada arquivo conhecido que existe, o `doctor` mostra uma linha com o caminho (em `~/...`) e o estado do wrapper:
    - chave ausente ou com valor vazio: `ok`, wrapper desligado, com a dica `claude-pm init vscode`;
    - valor aponta para este `claude-pm`: `ok`, wrapper ligado;
    - valor aponta para outro caminho: `warn`, com o valor encontrado e o caminho deste `claude-pm`, e dizendo se o outro caminho não existe;
    - valor com `~` ou caminho relativo: `warn`, dizendo que a extensão não expande `~` e exige caminho absoluto;
    - arquivo ilegível: `warn`, com o caminho.
28. "Aponta para este `claude-pm`" quer dizer: o valor é igual ao caminho do executável em uso, ou os dois levam ao mesmo arquivo depois de resolver os symlinks.
29. A leitura é só textual e tolerante, sem dependências: uma linha comentada com `//` não conta, e se a chave aparecer mais de uma vez vale a última (como no VS Code).
30. Se nenhum arquivo conhecido existir, o `doctor` não mostra linha do VS Code.
31. As linhas do VS Code nunca são `FAIL` e nunca mudam o código de saída do `doctor` (regra 52 da v1).

### `uninstall`

32. `uninstall` e `uninstall --purge` verificam os arquivos conhecidos (regra 26) antes de remover o executável. Para cada arquivo em que o wrapper aponta para este `claude-pm` (regra 28), depois de remover o executável, mostram um aviso no stderr: o painel do Claude Code no VS Code vai deixar de abrir até a linha `claudeCode.claudeProcessWrapper` ser removida desse arquivo (com o caminho).
33. Sem arquivo conhecido, com o wrapper desligado ou apontando para outro caminho, o `uninstall` não mostra esse aviso.
34. O aviso nunca impede, adia ou cancela o `uninstall`, e não muda o código de saída. Um `--purge` cancelado na confirmação não mostra o aviso (nada foi removido). Nenhuma forma de `uninstall` edita arquivos do VS Code.

### Ajuda, autocompletar e versão

35. A ajuda (regra 41 da v1) passa a mostrar:
    - `exec [name] -- <cmd> [args...]`, com o nome opcional e o `--` obrigatório sem nome;
    - `init <bash|zsh|fish|vscode> [--wrapper]`, explicando que `--wrapper` vale só para os shells;
    - o modo wrapper: `claude-pm /path/to/claude [args...]`, para o `claudeCode.claudeProcessWrapper` do VS Code;
    - um exemplo `claude-pm exec -- nvim`;
    - a ordem de escolha com a escolha herdada antes do pin (regra 40).
36. O autocompletar, nos três shells, completa `vscode` depois de `init`, além de `bash`, `zsh` e `fish` (regra 47 da v1).
37. `vscode` não vira nome reservado: é um argumento de `init`, não um subcomando (regra 15 da v1 sem mudança).
38. `claude-pm --version` imprime `claude-pm 1.1.0`, e a release sai pela tag `v1.1.0`, com o fluxo das regras 53 e 66 da v1.

### Escolha explícita herdada

Interpretação da decisão do usuário ("ao explicitamente passar uma conta, ela é usada no lugar da conta pinada"), a confirmar na revisão deste plano.

39. Uma conta escolhida por nome explícito, no argumento de `run`, do atalho `claude-pm <conta>`, de `login`, `logout`, `status` ou de `exec <conta>`, vale para toda a árvore de processos iniciada por esse comando. Essa é a "escolha explícita herdada" (ou só "escolha herdada").
40. Sem nome explícito, a ordem da regra 22 da v1 ganha um passo antes de todos:
    1. escolha herdada;
    2. `.claude-account` na pasta atual ou acima;
    3. `CLAUDE_PM_ACCOUNT`;
    4. `default` do `config`;
    5. `main`.

    A ordem vale em todo lugar que resolve sem nome: `run` sem nome (e `claude-pm` sem argumentos ou com uma opção), a função `claude`, `exec -- <cmd>`, o modo wrapper, `which`/`current` sem nome, o marcador `>` do `list` e a linha "account used here" do `doctor`.
41. Só um nome explícito cria a escolha herdada. Uma conta resolvida pelo pin, por `CLAUDE_PM_ACCOUNT`, pelo `default` ou por `main` (inclusive em `exec -- <cmd>` e no modo wrapper) não cria: os processos filhos voltam a resolver pela própria pasta, com o pin acima de `CLAUDE_PM_ACCOUNT`, como na v1. Quando a conta foi resolvida pela própria escolha herdada (passo 1), ela continua valendo para os filhos.
42. Um nome explícito sempre ganha da escolha herdada: `claude-pm personal` dentro de uma árvore de `work` usa `personal`, e os filhos dele herdam `personal`.
43. A escolha herdada só vale enquanto `CLAUDE_PM_ACCOUNT` no ambiente for a mesma conta. Se o usuário trocar ou apagar essa variável à mão, a escolha herdada é descartada e vale a ordem da regra 22 da v1.
44. `claude-pm env <conta>` e `env --reset` removem a escolha herdada do terminal; depois deles vale a regra 22 da v1 (pin acima de `CLAUDE_PM_ACCOUNT`), como hoje. O `env` nunca cria escolha herdada.
45. Uma escolha herdada para uma conta que não existe mais (removida depois da abertura do programa) segue a regra 25 da v1: código 1, nada é executado, nunca cai para o pin nem para outra regra. A mensagem cita a origem ("chosen by name in a parent claude-pm") e a dica da regra 50.
46. `which`/`current` sem nome, `list` e `doctor` mostram a escolha herdada como origem própria, diferente de `CLAUDE_PM_ACCOUNT`.
47. `pin` e `unpin` dentro de uma árvore com escolha herdada gravam ou removem o arquivo como na v1 (regras 34 e 35 da v1) e avisam no stderr que este terminal continua usando a conta herdada, e que o pin vale fora dela. O código de saída não muda.
48. Efeitos esperados:
    - dentro de `claude-pm exec work -- nvim`, o claudinho.nvim, um `claude-pm` e a função `claude` no `:terminal` usam `work`, também depois de um `:cd` para uma pasta com pin;
    - dentro de `claude-pm exec -- nvim` (sem nome), a conta da abertura veio da ordem normal, então um `claude-pm` no `:terminal` resolve de novo pela pasta dele (regra 41);
    - uma instância nova do VS Code aberta por `claude-pm exec work -- code .` usa `work` no painel (modo wrapper) e no terminal integrado, em qualquer pasta, com ou sem pin;
    - um `claude` iniciado por `claude-pm work` que roda `claude-pm` na sua ferramenta de shell usa `work`.
49. Limitação: com o VS Code já aberto, `code .` reaproveita a instância em execução, e o ambiente do comando não chega à janela nova; o painel segue a escolha que aquela instância já tinha (o pin, se ela não foi aberta com nome). Para forçar a conta, é preciso uma instância nova: fechar o VS Code antes, ou usar uma pasta de dados separada (`code --user-data-dir <pasta>`). O `claude-pm` não detecta esse caso; o README documenta. O comportamento com o servidor remoto do WSL já em execução é conferido na verificação manual.

### Dica de correção nos erros de conta inexistente

50. Todo comando que inicia processos (`run`, `login`, `logout`, `status`, `exec` com e sem nome, modo wrapper) e sai por conta inexistente (regra 25 da v1) diz a conta, a origem e como resolver, conforme a origem:
    - nome explícito no argumento: `claude-pm add <nome>`, ou `claude-pm list` para ver as contas;
    - escolha herdada: `claude-pm add <nome>`, ou abrir o programa de novo sem esse nome;
    - pin: `claude-pm add <nome>`, ou `claude-pm unpin` na pasta do pin;
    - `CLAUDE_PM_ACCOUNT`: `claude-pm add <nome>`, ou remover a variável do ambiente (no modo wrapper, do ambiente do VS Code);
    - `config`: `claude-pm add <nome>`, ou `claude-pm use <outra>`.
51. A dica não muda nenhum código de saída: conta inexistente continua com código 1. O atalho `claude-pm <nome>` só roda quando a conta existe; um nome que não é conta continua sendo comando desconhecido, com código 2 e a mensagem da regra 21 da v1. `list`, `which` e `doctor` continuam sem sair por isso (regra 25 da v1).

## Edge cases

| Situação | Comportamento esperado |
|---|---|
| `claude-pm exec nvim` (sem `--`), com `nvim` não sendo conta | Igual à v1: só um argumento é erro de uso (código 2); com mais argumentos, `nvim` é lido como conta e sai com código 1, sem executar nada. A mensagem de uso mostra a forma `exec -- <cmd>`. |
| `claude-pm exec -- nvim` em pasta sem pin, sem variável e sem `default` | Usa `main` (regra 22 da v1), sem `CLAUDE_CONFIG_DIR`. |
| `:cd` para uma pasta com outro pin dentro do Neovim aberto por `exec -- nvim` | A conta não muda (regra 1). Para outra conta, abrir outro Neovim. |
| Função `claude` (ou `claude-pm`) no `:terminal` do Neovim aberto por `exec -- nvim`, numa pasta com pin para outra conta | Sem escolha herdada: `claude-pm run` resolve de novo pela pasta do terminal, e o pin ganha do `CLAUDE_PM_ACCOUNT` herdado (regra 41). Quem executa o binário `claude` direto herda a conta da abertura (regra 1). |
| O mesmo, com o Neovim aberto por `exec work -- nvim` | Usa `work`: a escolha herdada ganha do pin (regra 40). |
| Wrapper ligado e pasta do workspace com pin para conta inexistente | Código 1, mensagem da regra 14, nada é executado; o painel não abre. O README indica `claude-pm which` na pasta e os logs da extensão ("Claude Code: Show Logs"). |
| Wrapper ligado e pin com nome em formato inválido | Aviso no stderr e a escolha segue para a próxima regra (regra 24 da v1). |
| `claudeProcessWrapper` com o caminho de um `claude-pm` removido (uninstall, ou Settings Sync levou a linha para outra máquina) | O VS Code não consegue iniciar o processo e o painel não abre. O `claude-pm` não tem como agir; o `uninstall` avisa (regra 32) e o README explica o risco do Settings Sync. |
| Valor do wrapper com `~` (`"~/.local/bin/claude-pm"`) | A extensão não expande e o painel não abre. O `doctor` avisa (regra 27); `init vscode` sempre imprime o caminho expandido. |
| Caminho do `claude-pm` com espaço, `"` ou `\` | `init vscode` e o `install.sh` imprimem JSON válido (regra 18). Se a extensão inicia o wrapper sem shell, o espaço funciona; confirmado na verificação manual. |
| Conta resolvida ainda sem login | O binário inicia com a pasta da conta; o painel mostra o login da extensão, e as credenciais ficam na pasta dessa conta (regra 7 da v1: o `claude-pm` não toca nelas). |
| Pin trocado com o painel aberto | A sessão em andamento continua na conta antiga; chamadas novas (nova conversa, auxiliares) usam a conta nova (regra 13). O README recomenda "Developer: Reload Window" depois de trocar o pin. |
| Instância nova do VS Code aberta por `claude-pm exec work -- code .` numa pasta com pin para outra conta | Painel e terminal integrado usam `work` (regras 40 e 48). |
| `claude-pm exec work -- code .` com o VS Code já aberto | A janela nova é da instância antiga e não recebe o ambiente: o painel segue a escolha daquela instância (regra 49). O README orienta a fechar o VS Code antes ou usar `--user-data-dir`. |
| VS Code aberto de um terminal com `eval "$(claude-pm env work)"`, numa pasta com pin para outra conta | Sem escolha herdada (regra 44): o pin ganha de `CLAUDE_PM_ACCOUNT` (regra 22 da v1). |
| `eval "$(claude-pm env personal)"` num shell aberto por `claude-pm exec work -- bash` | A escolha herdada `work` é removida; vale `CLAUDE_PM_ACCOUNT=personal` abaixo do pin (regra 44). |
| `export CLAUDE_PM_ACCOUNT=x` à mão dentro de uma árvore com escolha herdada | A escolha herdada é descartada e vale a regra 22 da v1 (regra 43). |
| `claude-pm remove work` enquanto um programa aberto por `exec work -- ...` ainda roda | Os lançamentos seguintes sem nome dentro dele saem com código 1, citando a escolha herdada e a dica (regras 45 e 50); nunca caem para o pin. |
| `claude-pm pin personal` num terminal dentro de `exec work -- nvim` | O pin é gravado e um aviso diz que este terminal continua usando `work` (regra 47). |
| `tmux` ou outro servidor de longa duração iniciado dentro de `exec work -- ...` | Todas as sessões desse servidor herdam `work`, mesmo abertas depois em outras pastas. O README cita o caso; `claude-pm env --reset` (ou um nome explícito) libera o terminal. |
| `claude-pm which` dentro de um `claude` iniciado por `claude-pm work`, numa pasta com pin para outra conta | Mostra `work` com a origem "escolha herdada" (regra 46). Na v1 mostrava a conta do pin. |
| `CLAUDE_CONFIG_DIR` definido em `claudeCode.environmentVariables` ou no ambiente do VS Code | O wrapper substitui pela conta resolvida e avisa no stderr (regra 27 da v1). O aviso pode não aparecer no painel; o README orienta a não definir `CLAUDE_CONFIG_DIR` ali. |
| `CLAUDE_CODE_OAUTH_TOKEN` ou outra variável da regra 49 da v1 no ambiente do VS Code | Aviso no stderr, e o binário é executado mesmo assim (regra 49 da v1). |
| Extensão sem binário embutido para a plataforma | O primeiro argumento é uma opção: `run` sem nome com o `claude` do `PATH` (regra 16). Sem `claude` no `PATH`: código 1, `claude not found in PATH`. |
| Primeiro argumento absoluto para um diretório, um arquivo sem `+x` ou inexistente (por exemplo, a extensão foi atualizada e o binário antigo sumiu) | Código 1, `not an executable: <caminho>` (regra 9). |
| `claude-pm ./claude` ou outro caminho relativo | Não é modo wrapper: comando ou conta desconhecida, código 2 (regra 21 da v1). |
| `claude-pm update` com o wrapper ligado | O executável é trocado no mesmo caminho (regra 57 da v1) e o wrapper continua funcionando sem mudar o `settings.json`. |
| `settings.json` com a linha do wrapper comentada (`// "claudeCode.claudeProcessWrapper": ...`) | O `doctor` mostra o wrapper desligado (regra 29) e o `uninstall` não avisa. |
| Wrapper definido no `.vscode/settings.json` do projeto | O `doctor` e o `uninstall` não leem esse arquivo (fora do escopo). O README recomenda as configurações de usuário (ou remotas, no WSL). |
| WSL com o VS Code do Windows conectado ao WSL | A extensão roda no lado do WSL, e o caminho do wrapper é o caminho Linux do `claude-pm`. A linha vai nas configurações remotas (regra 19); o `doctor` lê `~/.vscode-server/data/Machine/settings.json`. Confirmado na verificação manual. |
| Linux com o VS Code desktop e também `~/.vscode-server` (acesso remoto à mesma máquina) | O `doctor` mostra uma linha para cada arquivo encontrado; o `uninstall` avisa para cada arquivo que aponta para este `claude-pm`. |
| Workspace multi-root ou janela sem pasta | Sem regra própria: a conta é resolvida pela pasta de trabalho que a extensão passar. Vira verificação manual, e o resultado entra no README. |
| `settings.json` versionado e com symlink | É só lido pelo `doctor` e pelo `uninstall`; nenhum comando escreve nele (regras 22, 25 e 34). |
| Extensão ou binário mais antigos que a v2.1.339 | O binário embutido trata o primeiro argumento corretamente; o modo wrapper não muda os argumentos. Versões antigas ficam fora do suporte e o README cita o mínimo da doc oficial. |

## Approach

### Fluxos

| Fluxo | Passos do usuário | Resultado |
|---|---|---|
| Neovim pela pasta | `cd` no repositório com pin, `claude-pm exec -- nvim` (ou o alias sugerido `alias nv='claude-pm exec -- nvim'`). | O Neovim abre com a conta do pin, e todas as abas do claudinho.nvim usam essa conta. |
| Neovim forçando a conta | `claude-pm exec personal -- nvim`. | Abre com `personal`, mesmo com pin para outra conta, e tudo o que roda dentro dele (claudinho, `:terminal`) também usa `personal`. |
| VS Code forçando a conta | Fecha o VS Code e roda `claude-pm exec work -- code .`. | Painel e terminal integrado da instância usam `work` em qualquer pasta. |
| Ligar o VS Code na instalação | Roda o one-liner; o fim da saída mostra a linha e os passos do VS Code; cola a linha nas configurações em JSON e recarrega a janela. | O painel passa a abrir com a conta da pasta do workspace. |
| Ligar o VS Code depois | `claude-pm init vscode`, segue os passos impressos. | Igual ao anterior. |
| Conferir | `claude-pm doctor`. | Linha `vscode` dizendo se o wrapper está ligado e se aponta para este `claude-pm`. |
| Painel não abre | `claude-pm which` na pasta do workspace; `claude-pm doctor`; logs da extensão. | O `which` mostra a conta e a origem (ex. pin para conta inexistente), e o `doctor` mostra um valor errado no `settings.json`. |
| Desinstalar | `claude-pm uninstall`. | Remove o executável e, se o wrapper aponta para ele, lembra de remover a linha do `settings.json`. |

### Estados por comando

| Comando | Sucesso | Vazio | Erro | Sem permissão | Offline |
|---|---|---|---|---|---|
| `exec -- <cmd>` | Executa `cmd` com a conta resolvida, sem banner. | Sem pin, variável e `default`: `main`. | Sem `--` ou sem comando: 2. Conta inexistente: 1, com a origem. Comando não encontrado: 1. | Diretório adotado sumiu: 1. | Não depende da rede. |
| Modo wrapper | Substitui o processo pelo binário com a conta da pasta; stdout intocado. | Sem pin, variável e `default`: `main`. | Não executável: 1, `not an executable`. Conta inexistente: 1, com a origem e como resolver. | Diretório adotado sumiu: 1. | Não depende da rede. |
| `init vscode` | Linha no stdout e passos no stderr (Linux desktop ou WSL). | n/a | Argumento extra ou `--wrapper`: 2. | n/a | Não depende da rede. |
| `doctor` (linha `vscode`) | `ok` ligado e apontando para este `claude-pm`, ou `ok` desligado com a dica. | Nenhum arquivo conhecido: sem linha. | Outro caminho, `~` ou relativo: `warn`. | Arquivo ilegível: `warn`. | Não depende da rede. |
| `uninstall` (aviso `vscode`) | Aviso por arquivo que aponta para este `claude-pm`, depois da remoção. | Sem arquivo ou wrapper desligado: sem aviso. | n/a (o aviso não muda o código). | Arquivo ilegível: sem aviso para ele. | Não depende da rede. |
| `install.sh` (passos `vscode`) | Linha e passos ao lado da dica do shell. | Já instalado: sem dica nem passos. | Os erros da v1 não mudam. | n/a | Os erros de rede da v1 não mudam. |

### Mensagens (rascunho, em inglês, como todo o CLI)

- `init vscode`, stdout: `"claudeCode.claudeProcessWrapper": "/home/me/.local/bin/claude-pm"`.
- `init vscode`, stderr: `To use claude-pm in the Claude Code panel of VS Code:` seguido dos passos numerados da regra 19.
- Conta inexistente (pin), em qualquer comando que inicia processos: `account 'work' from pin /home/me/repo/.claude-account does not exist; create it with 'claude-pm add work' or run 'claude-pm unpin' in /home/me/repo`.
- Conta inexistente (escolha herdada): `account 'work' chosen by name in a parent claude-pm does not exist; create it with 'claude-pm add work' or start the program again without that name`.
- `pin` dentro de uma escolha herdada: `this terminal keeps using account 'work' (chosen by name in a parent claude-pm); the pin applies outside it`.
- `doctor`: `vscode: wrapper on (~/.config/Code/User/settings.json)`; `vscode: wrapper off (...); see: claude-pm init vscode`; `vscode: wrapper points to /opt/old/claude-pm (not found), not to this claude-pm (/home/me/.local/bin/claude-pm)`.
- `uninstall`: `VS Code still uses claude-pm for the Claude Code panel; remove "claudeCode.claudeProcessWrapper" from ~/.config/Code/User/settings.json`.

O texto final fica na spec; o conteúdo exigido está nas regras.

### Testes e verificação (nível de produto)

- Suíte: um binário falso num caminho absoluto (com espaço no nome) faz o papel do binário embutido e registra argumentos, pasta de trabalho e ambiente. Cobre cada regra numerada acima, inclusive:
  - stdout vazio antes do binário e argumentos repassados sem mudança (inclusive `--`);
  - erros do modo wrapper (não executável, diretório, conta inexistente por pin, variável e `config`), sempre sem executar nada;
  - `settings.json` falsos sob o `HOME` e o `XDG_CONFIG_HOME` de teste, em todos os estados da regra 27, conferindo que ficam idênticos depois de `init vscode`, `doctor`, `uninstall` e `install.sh`;
  - a linha de `init vscode` passando num validador JSON quando houver um disponível no ambiente de teste, e com caminho contendo espaço, `"` e `\`;
  - os passos de WSL simulando a detecção do WSL;
  - o autocompletar de `init` com `vscode` nos três shells;
  - a escolha herdada: `exec <conta>`, `run <conta>` e o atalho passando a escolha para um filho que roda `claude-pm` sem nome (`run`, `exec --`, modo wrapper, `which`) numa pasta com pin; `exec --` e o modo wrapper sem passar escolha; nome explícito ganhando da herdada; descarte por troca de `CLAUDE_PM_ACCOUNT`; `env` e `env --reset` removendo a escolha; conta herdada removida saindo com 1; aviso de `pin`/`unpin`;
  - a dica de correção para cada origem da regra 50, com os códigos de saída da v1.
- Verificação manual antes da release 1.1.0:
  - Linux desktop: painel com pin, sem pin (conta padrão e `main`), pin para conta inexistente (o painel não abre e o erro é encontrável nos logs), conta sem login (login pelo painel grava na pasta da conta), troca de pin com o painel aberto, workspace multi-root, janela sem pasta, caminho do `claude-pm` com espaço, tempo por chamada;
  - WSL com o VS Code do Windows: linha nas configurações remotas, painel com a conta do pin, `doctor` lendo o arquivo remoto;
  - terminal integrado: `claude` pela função do `init --wrapper` seguindo o pin e conectando ao VS Code via `/ide`;
  - Neovim: `claude-pm exec -- nvim` e `claude-pm exec <conta> -- nvim` com o claudinho.nvim, `:cd` sem trocar a conta, e o `:terminal` seguindo a regra 48;
  - VS Code: instância nova aberta por `claude-pm exec <conta> -- code .` numa pasta com pin para outra conta (painel e terminal integrado com a conta pedida), e o mesmo comando com o VS Code já aberto (regra 49), no Linux desktop e no WSL;
  - `~/.claude` e `~/.claude.json` intactos depois de tudo (regra 4 da v1).

### Documentação (feita depois, pelo `docs-writer`)

- README: seção de editores (Neovim com o alias sugerido; VS Code com `init vscode`, a linha e os passos, Linux desktop e WSL); o terminal integrado sem mudança; a limitação conhecida do wrapper (terminal e abas, modo de permissão, mínimo v2.1.339); o risco do Settings Sync levar o caminho absoluto para outras máquinas, com a opção de pôr `claudeCode.claudeProcessWrapper` em `settingsSync.ignoredSettings`; editores não testados (Insiders, VSCodium, Cursor); `claude-pm which` na pasta e os logs da extensão como diagnóstico quando o painel não abre; o resultado da verificação de multi-root e janela sem pasta.
- README: a escolha explícita herdada (o que ganha do pin, como `env` e `env --reset` a removem, o caso do `tmux`) e a limitação do `code .` com o VS Code já aberto, com a saída por `--user-data-dir`.
- Ajuda do CLI: a ordem de escolha passa a ter a escolha herdada antes do pin (parte do código, regra 35).
- Nota no plano da v1 apontando para este plano nas regras alteradas (21, 22, 25, 32, 34, 35, 36, 37, 41, 43, 44, 45, 47, 50, 55, 61 e 62).

## Risks & mitigations

| Risco | Mitigação |
|---|---|
| A extensão muda como chama o wrapper (ordem dos argumentos, binário fora do primeiro argumento, outra pasta de trabalho). | O comportamento vem da doc oficial e do spike de 2026-12-16; a verificação manual entra em cada release, e o README cita as versões testadas. A regra 16 cobre o caso sem binário embutido. |
| O wrapper desliga recursos da extensão (terminal, abas, ajuste do modo de permissão) e o usuário acha que é defeito do `claude-pm`. | `init vscode`, o `install.sh` e o README dizem a limitação antes de ligar (regra 19), com o link da doc oficial. |
| Erro do `claude-pm` no modo wrapper fica invisível no painel (stderr pode ir só para os logs). | Mensagem completa com origem e correção (regra 14); o README aponta `claude-pm which` e "Claude Code: Show Logs". A verificação manual confere onde a mensagem aparece. |
| Settings Sync leva o caminho absoluto para máquinas sem o `claude-pm` e o painel quebra lá. | README explica e sugere `settingsSync.ignoredSettings`; o caminho padrão `~/.local/bin/claude-pm` expandido costuma ser igual entre máquinas do mesmo usuário, mas o `HOME` pode mudar. |
| Qualquer saída no stdout no modo wrapper corrompe o protocolo `stream-json`. | Regra 12, com teste que confere o stdout vazio antes do binário, inclusive com todos os avisos ligados. |
| Várias chamadas por abertura do painel somam latência. | Meta de menos de 100 ms por chamada (critério 3), medida na verificação manual; o modo wrapper não lê nada além do que o `run` já lê. |
| A leitura textual do `settings.json` (JSONC) erra em casos raros (comentário de bloco, chave em outra linha). | A linha do `doctor` é só informativa e nunca é `FAIL` (regra 31); o aviso do `uninstall` é só um lembrete e não bloqueia. |
| Um `.claude-account` num repositório de terceiros escolhe a conta do painel. | Mesmo risco já aceito na v1 para o terminal: só escolhe entre contas que o usuário criou, e conta inexistente é erro, nunca fallback. |
| A escolha herdada muda o resultado de quem rodava `claude-pm` sem nome dentro de um programa aberto com nome (por exemplo, o `claude` de `claude-pm work` rodando `claude-pm which` numa pasta com pin). | É a decisão do usuário; `which`, `list` e `doctor` mostram a origem própria (regra 46), `env --reset` ou um nome explícito liberam o terminal, e a nota da release e o README explicam a mudança. |
| Escolha herdada "vazando" para programas de longa duração (tmux, servidor do VS Code, daemons) e escolhendo a conta errada mais tarde. | Edge case documentado no README; a escolha só vale enquanto `CLAUDE_PM_ACCOUNT` for a mesma conta (regra 43) e conta removida é erro, nunca fallback (regra 45). |
| O usuário espera que `code .` com o VS Code já aberto troque a conta do painel. | Regra 49 e README; o `claude-pm which` no terminal integrado mostra a conta da instância. |
| Mudança do `exec` quebra scripts que dependiam do erro de `exec -- cmd`. | Antes era erro de uso; passar a funcionar é uma adição compatível. As outras formas do `exec` ficam iguais (regras 2 e 3). |

## Open questions

Nenhuma aberta. As duas perguntas do primeiro rascunho foram respondidas pelo usuário em 2026-12-16:

1. Dica de correção: em todo comando que inicia processos, sem mudar códigos de saída (regras 50 e 51).
2. Conta escolhida por nome explícito ganha do pin nos processos filhos, inclusive no painel do VS Code aberto por `claude-pm exec work -- code .` (regras 39 a 49). As regras 39 a 49 são a interpretação dessa resposta e ficam a confirmar na revisão do plano, em especial: `login`, `logout` e `status` com nome também criarem a escolha herdada (regra 39), o `env` remover a escolha herdada em vez de ganhar dela (regra 44) e o descarte quando `CLAUDE_PM_ACCOUNT` é trocada à mão (regra 43).

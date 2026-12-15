# claude-pm

Gerenciador de múltiplas contas do Claude Code. Dá a cada conta o seu próprio
diretório de configuração e inicia o `claude` com `CLAUDE_CONFIG_DIR` apontando
para ele. Nunca lê, copia ou move tokens.

## Decisões de produto

- Repositório próprio, fora do dotfiles.
- Instalação apenas por script (sem npm, Homebrew ou outros gerenciadores de pacote).
- Plataformas: macOS, Linux e WSL. Windows nativo não é suportado.
- A conta `main` é o `~/.claude` original: nunca é alterada, roda sem
  `CLAUDE_CONFIG_DIR` e é o último fallback. Instalar e desinstalar não migram nada.
- Configuração e dados separados, via XDG nas três plataformas:
  - configuração: `${XDG_CONFIG_HOME:-~/.config}/claude-pm/config`, sem segredos, pode ser versionada;
  - contas: `${XDG_DATA_HOME:-~/.local/share}/claude-pm/accounts/<nome>/`, modo 700.
- A escolha da conta nunca cai sem aviso em outra conta: um nome que aponta para
  uma conta inexistente é erro.
- Toda integração com o shell é opt-in.
- O login fica separado por conta também no macOS: o Claude Code associa o item
  do Keychain ao `CLAUDE_CONFIG_DIR`.
- Um único script bash, compatível com o bash 3.2 e as ferramentas BSD do macOS.
  Sem dependências em tempo de execução, exceto curl ou wget no `update`.
- Shells suportados: bash, zsh e fish.
- Instalação: o `install.sh` baixa uma release com tag e confere o sha256. O executável
  vai para `~/.local/bin` (ou `CLAUDE_PM_BIN_DIR`). O instalador não edita
  arquivos de configuração do shell.
- Atualização: `claude-pm update`. É o único comando que acessa a rede.
- Desinstalação: `claude-pm uninstall` remove o executável e mantém a configuração
  e as contas. `--purge` também faz logout e apaga os dados. Nunca toca em
  `~/.claude` nem nos diretórios adotados.
- Fora da v1: seletor interativo (`claude-pm pick`).

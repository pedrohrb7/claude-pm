# claude-pm

Gerenciador de múltiplas contas do Claude Code. Dá a cada conta o seu próprio
diretório de configuração e inicia o `claude` com `CLAUDE_CONFIG_DIR` apontando
para ele. Nunca lê, copia ou move tokens.

## Decisões de produto

- Repositório próprio, fora do dotfiles.
- Instalação apenas por script (sem npm, Homebrew ou outros gerenciadores de pacote).
- Plataformas da v1: Linux e WSL. O macOS fica para uma versão futura. Windows nativo
  não é suportado. O CLI e o `install.sh` só rodam no Linux (o WSL também é Linux) e
  recusam com erro, sem fazer nada, no macOS e em qualquer outro sistema.
- A conta `main` é o `~/.claude` original: nunca é alterada, roda sem
  `CLAUDE_CONFIG_DIR` e é o último fallback. Instalar e desinstalar não migram nada.
- Configuração e dados separados, via XDG:
  - configuração: `${XDG_CONFIG_HOME:-~/.config}/claude-pm/config`, sem segredos, pode ser versionada;
  - contas: `${XDG_DATA_HOME:-~/.local/share}/claude-pm/accounts/<nome>/`, modo 700.
- A escolha da conta nunca cai sem aviso em outra conta: um nome que aponta para
  uma conta inexistente é erro.
- Toda integração com o shell é opt-in.
- Integração com editores: o mesmo executável serve o terminal, o Neovim (`claude-pm exec`)
  e o VS Code, onde o `claude-pm` é o `claudeCode.claudeProcessWrapper` da extensão e
  escolhe a conta pela pasta do workspace.
- O `claude-pm` nunca edita arquivos de configuração de outras ferramentas (shell, VS Code):
  ele imprime o trecho, o usuário aplica, e o `doctor` e o `uninstall` só informam.
- O login fica separado por conta: o Claude Code guarda as credenciais dentro do
  `CLAUDE_CONFIG_DIR` de cada conta.
- Um único script bash, compatível com o bash 3.2 (testado no CI do Linux com a
  imagem Docker oficial `bash:3.2`). Exige só as ferramentas GNU/coreutils do Linux
  e do WSL, e usa a forma POSIX quando ela é simples, para facilitar a versão do macOS.
  Sem dependências em tempo de execução, exceto curl ou wget no `update`.
- Shells suportados: bash, zsh e fish.
- Instalação: o `install.sh` baixa uma release com tag e confere o sha256. O executável
  vai para `~/.local/bin` (ou `CLAUDE_PM_BIN_DIR`). O instalador não edita
  arquivos de configuração do shell.
- Atualização: `claude-pm update`. É o único comando que acessa a rede.
- Desinstalação: `claude-pm uninstall` remove o executável e mantém a configuração
  e as contas. `--purge` também faz logout e apaga os dados. Nunca toca em
  `~/.claude` nem nos diretórios adotados.
- Fora da v1:
  - seletor interativo (`claude-pm pick`);
  - suporte ao macOS, previsto para uma versão futura. Ele é viável sem tocar no
    Keychain: o Claude Code associa o item do Keychain ao `CLAUDE_CONFIG_DIR`.

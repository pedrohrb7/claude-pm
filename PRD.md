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

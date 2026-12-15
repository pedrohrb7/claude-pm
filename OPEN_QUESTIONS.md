# Perguntas em aberto

- **Login no macOS:** as credenciais ficam no Keychain, não em `.credentials.json`.
  Falta confirmar se o Claude Code separa o item do Keychain por `CLAUDE_CONFIG_DIR`.
  Se não separar, as contas no Mac compartilham o login, e isso bloqueia o produto no macOS.
- **Portabilidade do script:** o macOS vem com bash 3.2, que não tem arrays
  associativos nem `mapfile`, e o `realpath` dele não tem `-m`/`-e`. Escrever
  compatível com bash 3.2 e BSD, ou exigir bash 4+?
- **Shells:** a função `claude` e o autocompletar cobrem bash e zsh. Suportar fish?
- **Instalador:** onde fica o executável (`~/.local/bin`?), como atualiza e como desinstala.
- **Seletor interativo:** um `claude-pm pick` explícito entra no escopo ou não?
- **`claude-pm/SPEC.md` no dotfiles:** ficou desatualizado (só Linux, `env`,
  `.claude-account`). Apagar ou manter como histórico quando o repo novo existir?

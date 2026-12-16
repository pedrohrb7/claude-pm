# claude-pm

Gerenciador de múltiplas contas do Claude Code. Produto: `PRD.md`. Perguntas em aberto: `OPEN_QUESTIONS.md`.

## Workflow

- docs layout: features
- Idioma: docs internos (`docs/`, `PRD.md`, planos e specs) em português; mensagens do CLI, `help` e `README.md` em inglês.

## Test suites

| Suite | Service | Type | Command | Gate |
|---|---|---|---|---|
| cli | claude-pm | integration | `bash test/run.sh` | task |
| lint | claude-pm | lint | `shellcheck -S warning bin/claude-pm install.sh test/run.sh test/lib.sh test/cases/*.sh` | task |

## Local runtime

Não se aplica: é um CLI local, não há serviço para iniciar.

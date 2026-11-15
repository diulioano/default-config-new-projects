# default-config-new-projects

Regras globais compartilhadas entre **Claude Code** e **Codex** para projetos com a stack
**Java 25 + Spring Boot 4 + React/Vite/TS**, com Spec Kit, commits por tarefa, PR por User Story,
agente de qualidade após cada tarefa e esteira de CI (testes, cobertura, lint, ArchUnit, SonarCloud).

As regras só se ativam em projetos dessa stack; em pasta vazia o agente pergunta antes de aplicar.

## Instalação (na sua máquina)

```bash
git clone git@github.com:diulioano/default-config-new-projects.git ~/.ai-agent-rules
~/.ai-agent-rules/install.sh
```

Isso cria symlinks:

| Arquivo | Aponta para |
|---|---|
| `~/.claude/CLAUDE.md` | `rules/AGENTS.md` |
| `~/.claude/agents/quality-reviewer.md` | `claude/agents/quality-reviewer.md` |
| `~/.codex/AGENTS.md` | `rules/AGENTS.md` |

Arquivos existentes são renomeados para `*.bak-<timestamp>` — mescle o conteúdo antigo em
`rules/AGENTS.md` se ele tinha regras que você quer manter.

## Estrutura

```
rules/AGENTS.md                 # fonte única das regras (Claude + Codex)
prompts/quality-review.md       # processo do agente de qualidade (Claude + Codex)
claude/agents/quality-reviewer.md  # subagente do Claude que carrega o prompt acima
templates/github-workflows/     # CI backend e frontend (copiados para cada projeto)
templates/backend/ArchitectureTest.java  # regras ArchUnit da arquitetura hexagonal
install.sh
```

## Pré-requisitos por projeto
- `uv` instalado (para `uvx ... specify init`).
- SonarCloud: criar os projetos em sonarcloud.io e o secret `SONAR_TOKEN` no repositório
  (sem o token o passo do Sonar é pulado, o resto da esteira roda normalmente).
- Proteção de branch na `main` exigindo os checks `backend-ci` / `frontend-ci`.

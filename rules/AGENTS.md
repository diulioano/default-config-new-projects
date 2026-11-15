# Regras globais — Stack padrão Java + React

> Fonte única de verdade, compartilhada entre **Claude Code** (`~/.claude/CLAUDE.md`)
> e **Codex** (`~/.codex/AGENTS.md`). Templates e prompts de apoio ficam em
> `~/.ai-agent-rules/` (clone deste repositório).

## 0. Quando estas regras se aplicam

Antes de qualquer outra coisa, classifique o projeto atual:

| Situação | O que fazer |
|---|---|
| Existe `build.gradle.kts`/`build.gradle`/`pom.xml` com Spring **ou** `vite.config.(ts\|js)` com React | **Aplicar** todas as regras abaixo (só a parte backend ou frontend, conforme o que existir). |
| Diretório vazio (ou só `.git`, `README`, `LICENSE`) | **Perguntar** ao usuário: *"Projeto novo vazio — usar a stack padrão Java 25 + Spring Boot 4 + React/Vite/TS com Spec Kit?"*. Só aplicar se ele confirmar. |
| Qualquer outra stack (Node backend, Python, Go, etc.) | **Ignorar** este arquivo inteiro. |

Regras de um `AGENTS.md`/`CLAUDE.md` do próprio projeto têm precedência sobre estas.

---

## 1. Bootstrap de projeto novo (após confirmação)

1. **Spec Kit** (se ainda não existir `.specify/`):
   - Claude Code: `uvx --from git+https://github.com/github/spec-kit.git specify init . --ai claude`
   - Codex: `uvx --from git+https://github.com/github/spec-kit.git specify init . --ai codex`
   - Rodar a constituição (`/speckit.constitution`) usando as seções 2–6 deste arquivo como princípios.
2. Estrutura de monorepo:
   ```
   backend/     # Spring Boot (Gradle KTS)
   frontend/    # React + Vite + TS
   .github/workflows/
   docker-compose.yml   # postgres, rabbitmq, otel-collector (+ jaeger/grafana-lgtm opcional)
   ```
3. Backend: gerar via Spring Initializr (`https://start.spring.io`) com **a versão estável mais recente do Spring Boot 4.x** e Java 25 — confirme a versão vigente no Initializr em vez de chutar.
4. Copiar workflows de `~/.ai-agent-rules/templates/github-workflows/` para `.github/workflows/` e ajustar `sonar.projectKey`/`sonar.organization`.
5. Copiar `~/.ai-agent-rules/templates/backend/ArchitectureTest.java` para os testes do backend e ajustar o pacote base.
6. Primeiro commit: `chore: bootstrap project`.

---

## 2. Backend — Java + Spring

### Versões
- **Java 25 (LTS)**, mínimo 21 se alguma dependência obrigar. Toolchain do Gradle fixando a versão.
- **Spring Boot 4.x** (Spring Framework 7, Jakarta EE 11).
- **Gradle Kotlin DSL** + wrapper + version catalog (`gradle/libs.versions.toml`).

### Dependências padrão
| Área | Escolha |
|---|---|
| Web | `spring-boot-starter-web` (MVC) + **virtual threads** (`spring.threads.virtual.enabled=true`) |
| Validação | `spring-boot-starter-validation` (Jakarta Bean Validation) em DTOs de entrada e `@Validated` em configs/serviços |
| Persistência | `spring-boot-starter-data-jpa` + **PostgreSQL** + **Flyway** (`ddl-auto=validate`, nunca `update`) |
| Mensageria | **RabbitMQ** via `spring-boot-starter-amqp`; mensagens JSON, DLQ configurada, consumidores idempotentes; *outbox pattern* quando o evento precisa ser consistente com o banco |
| Observabilidade | **OpenTelemetry** (starter OpenTelemetry do Boot 4 / Micrometer Tracing + OTLP), `spring-boot-starter-actuator`, logs estruturados JSON (`logging.structured.format.console=ecs`) com traceId |
| API docs | `springdoc-openapi` (versão compatível com Boot 4) |
| Clientes HTTP | `RestClient` + HTTP Interface (`@HttpExchange`); resiliência com `@Retryable`/`@ConcurrencyLimit` do Spring Framework 7 |
| Mapeamento | **MapStruct** (nada de mapeamento manual repetitivo) |
| Nulidade | **JSpecify** (`@NullMarked` em `package-info.java`) + **NullAway**/**Error Prone** no build |
| Formatação | **Spotless** com `palantir-java-format` |
| Dev local | `spring-boot-docker-compose` para subir postgres/rabbit automaticamente |
| Modularidade | **Spring Modulith** para verificar limites entre módulos de feature |

Evitar: Lombok (use `record`), `field injection` (`@Autowired` em campo), `Optional` como parâmetro/campo, `RestTemplate`, `WebClient` só se for reativo.

### Arquitetura — hexagonal por feature
```
com.<org>.<app>/
  <feature>/
    domain/          # entidades de domínio, value objects, regras, ports (interfaces). Zero Spring/JPA.
    application/     # casos de uso (@Service), orquestração, transações
    infrastructure/  # adapters: JPA (entities + repositories), RabbitMQ, clientes HTTP
    web/             # controllers, DTOs de request/response (records), mappers
  shared/            # exception handler, config, utilitários transversais
```
- Dependências apontam para dentro: `web`/`infrastructure` → `application` → `domain`.
- Validado por **ArchUnit** (`ArchitectureTest`) e Spring Modulith — o build quebra se violar.
- Entidades JPA ≠ modelo de domínio quando houver regra de negócio relevante; para CRUD simples pode unificar, justificando.

### Tratamento de erros
- `@RestControllerAdvice` global estendendo `ResponseEntityExceptionHandler`, respondendo **`ProblemDetail` (RFC 9457)** — `spring.mvc.problemdetails.enabled=true`.
- Exceções de domínio próprias (`NotFoundException`, `BusinessRuleException`...) mapeadas para status corretos; erros de validação com lista de campos.
- Nunca vazar stack trace ou mensagem de SQL para o cliente; logar com traceId.

### Clean code
- Métodos curtos, nomes expressivos, uma responsabilidade por classe, sem comentários que repetem o código.
- Injeção por construtor, classes `final` quando possível, imutabilidade (`record`, `List.copyOf`).
- Usar recursos modernos: `record`, `sealed` + pattern matching em `switch`, text blocks, `var` com bom senso.
- Sem números/strings mágicos; configs em `@ConfigurationProperties` (records) validados.
- Segredos só via variáveis de ambiente; nunca commitados.

### Testes
- **JUnit 5 + AssertJ + Mockito** para unitários (domínio e casos de uso — sem Spring context).
- **Testcontainers** com `@ServiceConnection` (PostgreSQL, RabbitMQ) para integração; `@WebMvcTest`/`@DataJpaTest` para fatias.
- `ArchitectureTest` (ArchUnit) e `ApplicationModules.verify()` (Modulith).
- **JaCoCo ≥ 80%** de cobertura de linhas no código novo; build falha abaixo disso.
- Nome dos testes descreve comportamento: `shouldRejectOrderWhenStockIsInsufficient`.
- Todo bug corrigido ganha um teste que o reproduz.

---

## 3. Frontend — React + Vite + TypeScript

- **React 19**, **Vite** (última estável), **TypeScript `strict: true`** (sem `any`; `unknown` + narrowing).
- **pnpm** como gerenciador.
- Dados de servidor: **TanStack Query**. Rotas: **React Router**. Formulários: **React Hook Form + Zod** (schemas Zod também validam respostas da API).
- Estilo: **Tailwind CSS v4 + shadcn/ui**.
- Cliente da API **gerado a partir do OpenAPI do backend** (`orval` ou `openapi-typescript`) — não escrever tipos de API à mão.
- Estrutura por feature: `src/features/<feature>/{components,hooks,api,schemas}`, `src/shared/`.
- Qualidade: **ESLint (flat config) + typescript-eslint + Prettier**, `tsc --noEmit` no CI.
- Testes: **Vitest + Testing Library + MSW** (unitários/componentes, cobertura ≥ 80%), **Playwright** para E2E dos fluxos principais.
- Acessibilidade: componentes semânticos, labels em inputs, testes buscam por role/label.

---

## 4. Fluxo de trabalho (Spec Kit + Git)

1. Cada **User Story (US)** segue o ciclo Spec Kit: `specify` → `plan` → `tasks` → `implement`.
2. Ao começar uma US: `git switch -c feature/US-<id>-<slug>` a partir da `main` atualizada.
3. Para **cada tarefa** do `tasks.md`:
   1. Implementar a tarefa **com testes**.
   2. Rodar build/testes/lint localmente (`./gradlew check` e/ou `pnpm lint && pnpm test`).
   3. Rodar o **agente de qualidade** (seção 5). Só seguir quando aprovado.
   4. Marcar a tarefa como concluída no `tasks.md`.
   5. **Commit** com Conventional Commits + ID da tarefa:
      `feat(order): add stock validation [T012]` — um commit por tarefa, sem misturar tarefas.
4. Ao **finalizar a US**:
   1. `git push -u origin feature/US-<id>-<slug>`
   2. Abrir PR para `main` (`gh pr create`) com: resumo da US, link para a spec, lista de tarefas, decisões recusadas do QA (se houver) e como testar.
   3. A esteira de CI (seção 6) é o gate do merge. Se falhar, corrigir na mesma branch.
   4. Não fazer merge sem CI verde. Nunca `push --force` na `main`.

---

## 5. Agente de qualidade (após CADA tarefa)

O prompt completo está em `~/.ai-agent-rules/prompts/quality-review.md`.

- **Claude Code**: invocar o subagente `quality-reviewer` (Agent tool) passando a tarefa e o diff (`git diff` + arquivos novos).
- **Codex**: rodar uma revisão em processo separado:
  `codex exec "$(cat ~/.ai-agent-rules/prompts/quality-review.md)" ` com o contexto da tarefa; se não for possível, executar o checklist do prompt como uma revisão explícita e separada antes do commit.

O revisor retorna um veredito `APPROVED` ou `BLOCKED` com achados classificados:
- **CRITICAL** — bug, falha de segurança, teste/build quebrando, violação de arquitetura, regra de negócio errada.
- **MAJOR** — teste faltando para caminho relevante, tratamento de erro ausente, clean code com impacto real.
- **MINOR** — estilo, nomes, sugestões.

### Protocolo de negociação revisor ↔ implementador
1. Se `BLOCKED`, o implementador recebe os achados e, para cada um, responde **ACEITO** (e corrige) ou **RECUSADO** com justificativa técnica.
2. **CRITICAL nunca pode ser recusado** — sempre corrigir.
3. MAJOR/MINOR podem ser recusados com justificativa; o revisor reavalia.
4. **Máximo de 2 rodadas.** Se ainda houver discordância, **parar e perguntar ao usuário**, apresentando os dois lados.
5. Itens recusados e aceitos pelo revisor são registrados no corpo do commit (`QA-declined: ...`) e listados no PR.

---

## 6. Esteira de qualidade (GitHub Actions, gate do PR)

Templates em `~/.ai-agent-rules/templates/github-workflows/`. O PR só pode ser mergeado com tudo verde:

- **Backend**: `./gradlew spotlessCheck build` (compilação com Error Prone/NullAway, testes unitários + integração com Testcontainers, ArchUnit/Modulith, JaCoCo ≥ 80% via `jacocoTestCoverageVerification`).
- **Frontend**: `pnpm install --frozen-lockfile`, `pnpm lint`, `pnpm typecheck`, `pnpm test --coverage` (≥ 80%), `pnpm build`.
- **SonarCloud**: análise + **Quality Gate** bloqueante (requer secret `SONAR_TOKEN` e o projeto criado em sonarcloud.io — avisar o usuário se faltar).
- Proteção de branch na `main`: exigir os checks acima e PR (orientar o usuário a ativar em *Settings → Branches* se não puder fazer via `gh`).

---

## 7. Pesquisa de práticas atuais

Ao iniciar um projeto ou adicionar uma dependência relevante, verificar a versão estável mais recente (Initializr, Maven Central, npm) em vez de confiar em versões memorizadas, e preferir as práticas oficiais do Spring/React vigentes. Se algo nestas regras estiver desatualizado, avisar o usuário e sugerir a atualização deste repositório.

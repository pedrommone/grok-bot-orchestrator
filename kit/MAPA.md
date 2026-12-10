# Mapa do kit

Este índice lista as capacidades do kit e diz onde fica cada uma. Os caminhos
são relativos à raiz do kit (`$KIT`). O estado da conta fica em `$ESTADO`, que
nunca vai para o Git.

| # | Capacidade | Artefatos | Fase do bootstrap | Evidência de conclusão |
|---|---|---|---|---|
| 1 | Verificação de origem e versão | [ferramentas/verificar-origem.sh](../ferramentas/verificar-origem.sh), [README.md](../README.md#zip-oficial-por-commit) | 1 | `RESULTADO: OK` com origin, SHA e versão |
| 2 | Testes do kit | [tests/run.sh](../tests/run.sh) | 1 | resumo "TODOS OS TESTES PASSARAM" |
| 3 | Skill: onboarding | [skills/onboarding-cliente/SKILL.md](../skills/onboarding-cliente/SKILL.md) | 3 | listada em Private skills |
| 4 | Skill: handoff | [skills/handoff-entre-bots/SKILL.md](../skills/handoff-entre-bots/SKILL.md) | 3 | listada em Private skills |
| 5 | Skill: melhoria contínua | [skills/melhoria-continua/SKILL.md](../skills/melhoria-continua/SKILL.md) | 3 | listada em Private skills |
| 6 | Skill: vigia | [skills/vigia-do-repositorio/SKILL.md](../skills/vigia-do-repositorio/SKILL.md) | 3 | listada em Private skills |
| 7 | Skill: skills oficiais Anthropic | [skills/skills-oficiais-anthropic/SKILL.md](../skills/skills-oficiais-anthropic/SKILL.md) | 3 | listada em Private skills |
| 8 | Skill: Firecrawl local | [skills/firecrawl-local/SKILL.md](../skills/firecrawl-local/SKILL.md) | 3 | listada em Private skills |
| 9 | Bot Coordenador | [bots/coordenador.md](../bots/coordenador.md) | 4 | na barra lateral + resumo do papel |
| 10 | Bot Controle de Bots | [bots/controle-de-bots.md](../bots/controle-de-bots.md) | 4 | na barra lateral + resumo do papel |
| 11 | Bot Aprendizagem e Melhoria | [bots/aprendizagem-e-melhoria.md](../bots/aprendizagem-e-melhoria.md) | 4 | na barra lateral + resumo do papel |
| 12 | Bot Vigia do Repositório | [bots/vigia-do-repositorio.md](../bots/vigia-do-repositorio.md) | 4 | na barra lateral + resumo do papel |
| 13 | Entrevista, mapa e ≥5 bots operacionais | [skills/onboarding-cliente/SKILL.md](../skills/onboarding-cliente/SKILL.md), [bots/perfis-exemplo.md](../bots/perfis-exemplo.md), [exemplos/entrevista-completa.md](../exemplos/entrevista-completa.md), [exemplos/mapa-exemplo.json](../exemplos/mapa-exemplo.json), [ferramentas/mapa.py](../ferramentas/mapa.py) | 5 | `mapa.json` válido + aceite + primeiro teste de cada bot |
| 14 | Handoff assíncrono | [protocolos/handoff.md](../protocolos/handoff.md), [ferramentas/handoff.py](../ferramentas/handoff.py) | 4–5 | primeiro teste do Coordenador (rotear e consolidar) |
| 15 | Autorização | [protocolos/autorizacao.md](../protocolos/autorizacao.md), [ferramentas/melhoria.py](../ferramentas/melhoria.py) | 5 | `autorizacao.json` registrado |
| 16 | Rotina Vigia semanal | [rotinas/vigia-semanal.md](../rotinas/vigia-semanal.md), [ferramentas/vigia.sh](../ferramentas/vigia.sh) | 6 | When to run + ativa + `BASELINE_REGISTRADA` |
| 17 | Rotina Autoaprendizado | [rotinas/autoaprendizado-diario.md](../rotinas/autoaprendizado-diario.md) | 6 | When to run + ativa + relatório do teste |
| 18 | Firecrawl local + Google comprovado | [infra/firecrawl/README.md](../infra/firecrawl/README.md), [infra/firecrawl/instalar.sh](../infra/firecrawl/instalar.sh), [infra/firecrawl/compose.kit.yaml](../infra/firecrawl/compose.kit.yaml), [infra/firecrawl/busca-google.sh](../infra/firecrawl/busca-google.sh), [infra/firecrawl/smoke.sh](../infra/firecrawl/smoke.sh) | 7 | `SMOKE: OK` ou bloqueio real |
| 19 | Rollback | [protocolos/rollback.md](../protocolos/rollback.md) | todas | `alteracoes.md` com "como desfazer" |
| 20 | Skill: registro e memória | [skills/registro-e-memoria/SKILL.md](../skills/registro-e-memoria/SKILL.md) | 3, 4b, 5 | conta/pasta confirmadas + uma planilha por bot + linha de teste relida |
| 21 | Rotina Registro e memória | [rotinas/registro-diario.md](../rotinas/registro-diario.md) | 6 | When to run (antes do Autoaprendizado) + ativa + teste de duas planilhas |
| 22 | Atualização sem reinstalar | [BOOTSTRAP.md](../BOOTSTRAP.md#atualizar-uma-instalação-existente) | upgrade | SHA anterior e novo + o que foi reimportado ou criado |

## Arquivos de estado (`$ESTADO`, fora do Git)

| Arquivo | Dono | Conteúdo |
|---|---|---|
| `entrevista.md` | Coordenador | respostas da entrevista |
| `mapa.json` | Coordenador | mapa aceito |
| `autorizacao.json` | Coordenador | política de autorização do cliente |
| `existentes.json` | Controle de Bots | bots que já existiam (nome e papel) |
| `correcoes.md` | Coordenador | correções explícitas e casos repetidos |
| `propostas/` | Aprendizagem e Melhoria | propostas de melhoria |
| `alteracoes.md` | todos | registro de mudanças com rollback |
| `handoffs.jsonl` | todos | livro-razão de handoffs |
| `vigia.estado`, `espelho-kit.git` | Vigia do Repositório | baseline e espelho só de leitura |
| `registro/mapa-registro.json` | Controle de Bots | conta, pasta, `bot_id` e arquivo de cada planilha |
| `registro/fila/<bot_id>/<escritor>.jsonl` | cada bot (um escritor por arquivo) | registros pendentes e sincronizados |
| `registro/locks/<bot_id>.lock/` | quem escreve na planilha | lock com dono e pulso |
| `registro/relatorio-<data>.md` | Controle de Bots | resultado da rotina de registro |
| `aprendizado/checkpoints.json`, `aprendizado/processados.txt`, `aprendizado/pendencias.jsonl` | Aprendizagem e Melhoria | progresso por bot, IDs processados e melhorias aguardando teste |

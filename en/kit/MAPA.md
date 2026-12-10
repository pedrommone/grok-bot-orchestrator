# Kit map

This index lists the kit's capabilities and says where each one lives. Paths
are relative to the kit root (`$KIT`). The account state lives in `$ESTADO`,
which never goes to Git.

| # | Capability | Artifacts | Bootstrap phase | Completion evidence |
|---|---|---|---|---|
| 1 | Origin and version verification | [ferramentas/verificar-origem.sh](../../ferramentas/verificar-origem.sh), [README.md](../README.md#official-zip-by-commit) | 1 | `RESULTADO: OK` with origin, SHA and version |
| 2 | Kit tests | [tests/run.sh](../../tests/run.sh) | 1 | summary "TODOS OS TESTES PASSARAM" |
| 3 | Skill: onboarding | [skills/onboarding-cliente/SKILL.md](../skills/onboarding-cliente/SKILL.md) | 3 | listed in Private skills |
| 4 | Skill: handoff | [skills/handoff-entre-bots/SKILL.md](../skills/handoff-entre-bots/SKILL.md) | 3 | listed in Private skills |
| 5 | Skill: continuous improvement | [skills/melhoria-continua/SKILL.md](../skills/melhoria-continua/SKILL.md) | 3 | listed in Private skills |
| 6 | Skill: watcher | [skills/vigia-do-repositorio/SKILL.md](../skills/vigia-do-repositorio/SKILL.md) | 3 | listed in Private skills |
| 7 | Skill: official Anthropic skills | [skills/skills-oficiais-anthropic/SKILL.md](../skills/skills-oficiais-anthropic/SKILL.md) | 3 | listed in Private skills |
| 8 | Skill: local Firecrawl | [skills/firecrawl-local/SKILL.md](../skills/firecrawl-local/SKILL.md) | 3 | listed in Private skills |
| 9 | Coordinator bot | [bots/coordenador.md](../bots/coordenador.md) | 4 | in the sidebar + role summary |
| 10 | Bot Control bot | [bots/controle-de-bots.md](../bots/controle-de-bots.md) | 4 | in the sidebar + role summary |
| 11 | Learning and Improvement bot | [bots/aprendizagem-e-melhoria.md](../bots/aprendizagem-e-melhoria.md) | 4 | in the sidebar + role summary |
| 12 | Repository Watcher bot | [bots/vigia-do-repositorio.md](../bots/vigia-do-repositorio.md) | 4 | in the sidebar + role summary |
| 13 | Interview, map and ≥5 operational bots | [skills/onboarding-cliente/SKILL.md](../skills/onboarding-cliente/SKILL.md), [bots/perfis-exemplo.md](../bots/perfis-exemplo.md), [exemplos/entrevista-completa.md](../exemplos/entrevista-completa.md), [exemplos/mapa-exemplo.json](../exemplos/mapa-exemplo.json), [ferramentas/mapa.py](../../ferramentas/mapa.py) | 5 | valid `mapa.json` + sign-off + first test of each bot |
| 14 | Asynchronous handoff | [protocolos/handoff.md](../protocolos/handoff.md), [ferramentas/handoff.py](../../ferramentas/handoff.py) | 4–5 | Coordinator's first test (route and consolidate) |
| 15 | Authorization | [protocolos/autorizacao.md](../protocolos/autorizacao.md), [ferramentas/melhoria.py](../../ferramentas/melhoria.py) | 5 | `autorizacao.json` logged |
| 16 | Weekly Watcher routine | [rotinas/vigia-semanal.md](../rotinas/vigia-semanal.md), [ferramentas/vigia.sh](../../ferramentas/vigia.sh) | 6 | When to run + active + `BASELINE_REGISTRADA` |
| 17 | Self-learning routine | [rotinas/autoaprendizado-diario.md](../rotinas/autoaprendizado-diario.md) | 6 | When to run + active + test report |
| 18 | Local Firecrawl + proven Google | [infra/firecrawl/README.md](../infra/firecrawl/README.md), [infra/firecrawl/instalar.sh](../../infra/firecrawl/instalar.sh), [infra/firecrawl/compose.kit.yaml](../../infra/firecrawl/compose.kit.yaml), [infra/firecrawl/busca-google.sh](../../infra/firecrawl/busca-google.sh), [infra/firecrawl/smoke.sh](../../infra/firecrawl/smoke.sh) | 7 | `SMOKE: OK` or real block |
| 19 | Rollback | [protocolos/rollback.md](../protocolos/rollback.md) | all | `alteracoes.md` with "how to undo" |
| 20 | Skill: log and memory | [skills/registro-e-memoria/SKILL.md](../skills/registro-e-memoria/SKILL.md) | 3, 4b, 5 | account/folder confirmed + one spreadsheet per bot + test row re-read |
| 21 | Log and memory routine | [rotinas/registro-diario.md](../rotinas/registro-diario.md) | 6 | When to run (before Self-learning) + active + two-spreadsheet test |
| 22 | Update without reinstalling | [BOOTSTRAP.md](../BOOTSTRAP.md#update-an-existing-installation) | upgrade | previous and new SHA + what was re-imported or created |

## State files (`$ESTADO`, outside Git)

| File | Owner | Contents |
|---|---|---|
| `entrevista.md` | Coordinator | interview answers |
| `mapa.json` | Coordinator | signed-off map |
| `autorizacao.json` | Coordinator | the client's authorization policy |
| `existentes.json` | Bot Control | bots that already existed (name and role) |
| `correcoes.md` | Coordinator | explicit corrections and repeated cases |
| `propostas/` | Learning and Improvement | improvement proposals |
| `alteracoes.md` | all | change log with rollback |
| `handoffs.jsonl` | all | handoff ledger |
| `vigia.estado`, `espelho-kit.git` | Repository Watcher | baseline and read-only mirror |
| `registro/mapa-registro.json` | Bot Control | account, folder, `bot_id` and file of each spreadsheet |
| `registro/fila/<bot_id>/<writer>.jsonl` | each bot (one writer per file) | pending and synced records |
| `registro/locks/<bot_id>.lock/` | whoever writes to the spreadsheet | lock with owner and heartbeat |
| `registro/relatorio-<date>.md` | Bot Control | result of the log routine |
| `aprendizado/checkpoints.json`, `aprendizado/processados.txt`, `aprendizado/pendencias.jsonl` | Learning and Improvement | progress per bot, processed IDs and improvements awaiting test |

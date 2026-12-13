# Changelog

The Repository Watcher reads this file and `VERSION` to report news.

## 0.3.0

- Removed local Firecrawl (the `firecrawl-local` skill, `infra/firecrawl/`,
  bootstrap phase 7 and its tests). It required Docker on the Grok Bot's
  computer, which has no permission to install packages or services. The kit
  no longer asks for Docker, sudo or installing anything; search and page
  reading use native Grok Bot features. The completion report is now phase 7.
- Existing installations: disable the `firecrawl-local` private skill.

## 0.2.0

- New skill `registro-e-memoria`: one spreadsheet per bot (tabs Execucoes and
  Memorias) in the client's Google Drive/Sheets or OneDrive/Excel, with the
  account and folder confirmed by the client (`AUT-REG`), stable IDs, local
  queue, per-bot lock, literal text and a re-read before declaring sync.
  OneDrive with upload only, or with an admin block, operates in assisted or
  blocked mode.
- New "Log and memory" routine (Bot Control), always before Self-learning.
- Self-learning now reviews the work of all active bots, by unprocessed ID and
  with no date filter, with bots with no coverage and a durable pending item
  when the improvement is applied by another bot.
- Bot prompts and the profile template include the "Log and memory" block.
- BOOTSTRAP: Phase 4b (log), updating an existing installation without
  reinstalling, and counting skills and routines from the kit, with no fixed
  number.
- Bilingual kit: a complete English version in `en/`, with the same relative
  paths. Tools, infrastructure and tests are shared, and identifiers (files,
  skills, states, codes, tabs and columns) are not translated. The interview
  asks for the working language, and `mapa.py` accepts the infrastructure roles
  in English.

## 0.1.0

- First version of the PT-BR kit: bootstrap, map, infrastructure bot prompts,
  reusable profiles, interview example, handoff, authorization and rollback
  protocols.
- Native routines: weekly Watcher and daily Self-learning.
- Skills: onboarding-cliente, handoff-entre-bots, melhoria-continua,
  vigia-do-repositorio, skills-oficiais-anthropic, firecrawl-local.
- Tools: vigia.sh, verificar-origem.sh, handoff.py, melhoria.py, mapa.py.
- Infra: Firecrawl v2.11.162 + SearXNG/Google, 127.0.0.1 only, with proven
  provenance search.
- Tests: `tests/run.sh`.

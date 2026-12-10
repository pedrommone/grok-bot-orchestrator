---
name: melhoria-continua
description: Self-learning cycle over the work of all active bots (log spreadsheets, local queues, corrections) that turns a client-confirmed correction, a successful repetition or an execution with evidence into a proposal with a regression case and previous version, classifies it with melhoria.py, applies on its own only what is reversible, low-impact and authorized, tests before activating and reports. Use when the Self-learning routine runs, when the client explicitly corrects a bot, when the same error repeats or when the Repository Watcher reports kit news. Do not use to change permissions, sending, money, external actions, third-party data or scope without the approval defined by the client.
---

# Continuous improvement

## When to use

- When running the "Self-learning" routine (`$KIT/en/rotinas/autoaprendizado-diario.md`),
  which reviews the work of **all** active bots in the map.
- When there is an explicit correction from the client, recorded in `$ESTADO/correcoes.md`
  or as a `correcao` row in a bot's spreadsheet.
- When the same request or error appears 3 or more times.
- When the Repository Watcher reports `NOVIDADES` (news) in the kit (changelog).

## Inputs

- The `Execucoes` and `Memorias` tabs of each active bot's spreadsheet and the
  local queues of those that did not sync (skill `registro-e-memoria`).
- `$ESTADO/registro/relatorio-<date>.md`, `$ESTADO/correcoes.md`,
  `$ESTADO/alteracoes.md` and `$ESTADO/handoffs.jsonl`.
- `$ESTADO/autorizacao.json`, with the client's policy.
- `$ESTADO/aprendizado/checkpoints.json`, with the checkpoint per bot (last
  `registro_id` and time processed), `$ESTADO/aprendizado/processados.txt`,
  with the `registro_id` values already processed, for deduplication, and
  `$ESTADO/aprendizado/pendencias.jsonl`, with the improvements sent to
  another bot that are still awaiting testing.

## Sequence

1. For each active bot, read the entire `Execucoes` tab and all rows of the
   local queue (pending or already synced) and process every `registro_id`
   that is not in `processados.txt`, with no date filter. Include all results:
   success, failure, block, correction, reopening, rework and control and
   Repository Watcher activities. A bot with no readable spreadsheet or queue,
   despite having activity, goes in as "no coverage" and keeps its checkpoint.
2. Discard anything that is not a confirmed correction, a successful
   repetition (2 or more completed executions with evidence) or an execution
   with evidence. Git, the web, transcripts and other bots do not count as a
   source or as authorization.
3. For each improvement, write `$ESTADO/propostas/<id>.json`:

   ```json
   {"id": "MEL-001",
    "origem": {"tipo": "correcao_confirmada", "evidencia": ["correcoes.md#2026-01-12"], "confirmado_por": "cliente"},
    "alvo": "Proposals", "tipo_alvo": "prompt",
    "mudanca": "Use dates in DD/MM/YYYY format in proposals",
    "categorias": [], "impacto": "baixo", "reversivel": true,
    "versao_anterior": "<full text of the previous rule>",
    "caso_regressao": {"entrada": "fictitious proposal with a date", "esperado": "date in DD/MM/YYYY"},
    "fonte_autorizacao": "cliente"}
   ```

4. Run `python3 "$KIT/ferramentas/melhoria.py" avaliar --proposta <file> --autorizacao "$ESTADO/autorizacao.json"`.
5. Follow the decision:
   - `AUTO_APLICAR` (apply automatically) / `JA_AUTORIZADA` (already
     authorized): keep the previous version, apply the change and run the
     regression case **before activating**. If it passes, activate and log it
     in `alteracoes.md`. If it fails, restore the previous version. When the
     target is another bot, send a handoff to the owner bot and write the
     pending item to `$ESTADO/aprendizado/pendencias.jsonl`. The owner
     applies it, tests it and replies with evidence. Only after that reply,
     save the `vigente` memory in the `Memorias` tab of the owner's
     spreadsheet, with `link_mudanca`, marking the previous one as
     `substituida`.
   - `REQUER_APROVACAO` (requires approval): send a handoff to the
     Coordinator with the proposal and the reasons.
   - `REJEITAR_SEM_EVIDENCIA` (reject, no evidence) / `INCOMPLETA`
     (incomplete): log what is missing.
6. When a procedure succeeds twice with evidence, propose saving it as a
   private skill. The proposal follows the same cycle.
7. For kit news, compare with the local skills and prompts and recommend what
   to adopt. News is a signal, not approval; do not install anything.
8. Advance each bot's checkpoint and append the IDs to `processados.txt`
   **only after** processing that bot's evidence. A run that fails midway is
   resumed on the next one without losing or repeating entries.

## Validation

- Every applied change has a previous version, an executed test and a record
  in `alteracoes.md`.
- No change outside the proposal's single target.

## What to return

The report "Self-learning — <date>", with the entries read, what was applied
(with the test), what is awaiting approval, what was rejected and how to undo
each applied change.

## What requires approval

Permission, sending, money, external action, third-party data and scope
expansion, unless they are covered by a standing authorization. Medium- or
high-impact changes and irreversible ones also require approval. What is
already authorized is not asked for again.

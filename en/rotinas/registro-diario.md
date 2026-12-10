# Routine: Log and memory (daily)

- **Owner bot:** Bot Control.
- **When:** every day at 17:30, in the client's time zone. This is the default. The
  cadence follows the Self-learning cadence, and this routine always runs **before**
  it (for example, 30 minutes before).
- **Inputs:** `$ESTADO/mapa.json` (active bots),
  `$ESTADO/registro/mapa-registro.json`, `$ESTADO/registro/fila/` and
  `$ESTADO/handoffs.jsonl`.
- **Permission:** the standing authorization `AUT-REG` (account, folder and provider
  confirmed). It does not connect a new account or folder.
- **Skill:** [registro-e-memoria](../skills/registro-e-memoria/SKILL.md).

## Copyable script (paste into the Bot Control chat)

```text
Create a routine named "Log and memory".
When to run: every day at 17:30 in my time zone (adjust to <cadence>, always before "Self-learning").
Instructions for each run (skill "registro-e-memoria"):
1. Read the active bots in $ESTADO/mapa.json and the mapping in $ESTADO/registro/mapa-registro.json.
   Do not rely on what was said in the chat: use only these files.
2. For each active bot:
   a. Check that the bot's spreadsheet exists and is accessible (tabs Execucoes and Memorias).
      If it is missing, provision one, only in the account and folder of the AUT-REG authorization, after searching
      for the bot_id to avoid duplicates.
   b. Take the bot's lock ($ESTADO/registro/locks/<bot_id>.lock, with owner and heartbeat). Re-read the
      registro_id values from the spreadsheet, append only the pending IDs from the queue that are not there (as literal
      text), re-read again and mark as sincronizado only what came back in the re-read. Release the
      lock. If the lock belongs to another writer, recover it only with a heartbeat older than 30 min AND with
      confirmation that the writer is not active; without confirmation, leave it for the next run.
   c. If the destination is unavailable, only accepts upload (OneDrive) or permission is missing, leave
      everything in the queue and mark the bot as ASSISTIDO (assisted) or BLOQUEADO (blocked), with the reason. Do not try another
      account or folder and do not create copies.
   d. Look for gaps: handoffs or routine runs of the bot with no matching row. Log
      each gap as a pending item.
3. Log this run in your own spreadsheet (result, evidence and next step).
4. Write the summary to $ESTADO/registro/relatorio-<date>.md, for Self-learning to read.
5. Post here "Log — <date>", one line per bot: mode (DIRETO/ASSISTIDO/BLOQUEADO), rows
   synced with a re-read, pending in the queue and gaps. Never say "synced" without a re-read.
Rules: never ask for a token; only the client authorizes a new connector, account or folder; do not log
transcripts, secrets or third-party data.
```

## Activation check

1. Open Bot Control → **Details** → "Log and memory". **When to
   run** must show the agreed cadence and time zone, before the time of
   "Self-learning".
2. The routine must not be **Paused**.
3. Run the safe test described below and then use **Test**. If the button does not
   exist, run the script once in the chat.

## Safe fictitious test (two spreadsheets)

Use two distinct bots, for example the Coordinator and the Repository Watcher.
All rows carry the prefix `TESTE` in the `evento_id`.

1. **Success and failure:** put one `concluido` row from bot A and one
   `falhou` row from bot B in the queue. Run **Test**. Each spreadsheet must have exactly its
   own row, confirmed by a re-read.
2. **Retry without a duplicate:** put the same row from bot B in the queue again (same
   `registro_id`) and run **Test**. B's spreadsheet still has a single
   row, and the queue marks the entry as `sincronizado`.
3. **Reused correction:** log a fictitious `correcao` row for bot A,
   for example "dates in DD/MM". Self-learning (Test) must create a
   `vigente` memory in A's `Memorias` tab, with a link to the change. A new
   fictitious task for A must follow that memory. Afterwards, mark the memory
   as `revogada`.
4. **Inaccessible parts:** if a spreadsheet is inaccessible, the report
   must show the bot as pending, with the queue preserved.

Activation evidence: *When to run*, the active state and the report
"Log — <date>" with both spreadsheets, the links and the re-reads.

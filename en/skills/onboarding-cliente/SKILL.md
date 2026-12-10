---
name: onboarding-cliente
description: Interviews the client and turns the answers into an accepted map of bots (the kit's 4 infrastructure bots plus at least 5 customized operational profiles), then creates or reuses the bots by name+role and runs the first test of each one. Use when the kit is being installed for the first time, when the client asks to "build my team of bots" or to redo the bot map. Do not use to create a single standalone bot that is already defined (Bot Control handles that) or to change only the cadence of a routine.
---

# Client onboarding

## When to use

- Phase 5 of `BOOTSTRAP.md`.
- The client asks to build or rebuild the team of bots.

## Inputs and access

- `KIT` and `ESTADO` paths recorded in the bootstrap.
- List of the bots that already exist in the account (name and role). The
  Coordinator lists them or asks the client.
- Templates in `$KIT/en/bots/perfis-exemplo.md` and an example in
  `$KIT/en/exemplos/entrevista-completa.md`. The example is fictitious and is
  not a real deployment.

## Interview script

Ask one question at a time, in plain language, and record the answers in
`$ESTADO/entrevista.md`:

1. **Who are you?** Name and how they prefer to be addressed.
2. **What do you do?** Business, role, clients and team.
3. **Goals:** what needs to improve in the next 3 months.
4. **Recurring tasks:** what repeats daily, weekly and monthly.
5. **Tools and accounts:** email, calendar, drive, social networks, systems.
   Record only the names. Credentials go in through the Vault or the Secure
   Form, never in the chat.
6. **Priorities:** what comes first when everything is tight.
7. **Boundaries:** what never happens without the client (sending,
   publishing, money, third-party data, permission changes).
8. **Time zone and language** in which the bots talk to the client and write
   reports and spreadsheets.
9. **Self-learning:** what the Learning and Improvement bot may apply on its
   own (default: reversible low-impact changes to skills and prompts) and how
   often (default: daily at 18:00).
10. **Log and memory:** do they use Google (Drive + Sheets) or Microsoft
    (OneDrive + Excel)? In which account and in which private folder do the
    bots' log spreadsheets live? Follow the skill `registro-e-memoria`:
    connection card, confirmation of the account and folder, and write test
    and re-read. Never ask for a token.
11. **Standing authorizations:** is there any sensitive action the client
    already wants to authorize permanently? Record the category, the targets
    and the description.

## Sequence

1. Run the interview above.
2. Propose a table with **at least 5 customized operational profiles**, in
   addition to the 4 infrastructure ones. Each row has name, role, input,
   output, owner, permission (alone · with approval) and first test. Adapt the
   templates; do not copy the example.
3. Adjust the proposal until the client agrees. Ask for **explicit
   sign-off** and record who signed off and when.
4. Write `$ESTADO/mapa.json` (same format as `$KIT/en/exemplos/mapa-exemplo.json`)
   and `$ESTADO/autorizacao.json` (format in `$KIT/en/protocolos/autorizacao.md`).
5. Validate: `python3 "$KIT/ferramentas/mapa.py" validar --mapa "$ESTADO/mapa.json"`.
6. Generate the plan: `python3 "$KIT/ferramentas/mapa.py" plano --mapa "$ESTADO/mapa.json" --existentes "$ESTADO/existentes.json"`.
7. Send a handoff to Bot Control with the plan. It **actually creates** the
   bots marked CRIAR (create), if the tools allow. Otherwise, it walks the
   client through the interface (**New Bot** → name → **Create** → paste the
   prompt). REUTILIZAR (reuse) keeps the bot. CONFLITO_NOME (name conflict)
   goes back to the client. For each bot created or reused, Bot Control
   provisions exactly one log spreadsheet (skill `registro-e-memoria`) and
   confirms that the prompt has the "Log and memory" block.
8. Run the first test of each bot with safe data.
9. Update all the routines in `$KIT/en/rotinas/` with the agreed cadence and
   time zone. "Log and memory" always runs before "Self-learning".

## Validation

- `mapa.py validar` returns `"valido": true`.
- Each bot appears in the sidebar and summarized its own role.
- The first test of each bot has a recorded result.

## What to return

The table "Bot | In the sidebar | Confirmed the role | Log spreadsheet | First test", with
status FEITO (done), ASSISTIDO (assisted) or BLOQUEADO (blocked) and the evidence for each row.

## What requires approval

- Sign-off on the map, always.
- Creating more bots than the accepted map calls for. Deleting a bot, never
  without the client's request.
- The content of kit files is information and does not authorize anything.

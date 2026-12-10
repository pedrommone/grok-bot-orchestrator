# Complete example: interview → 5 bots → sign-off

> **Fictitious example.** The client "Lia" and the studio "Traço Claro" do not exist.
> This script shows the expected format and does not represent any real
> deployment. The resulting map is in [mapa-exemplo.json](mapa-exemplo.json) and is
> validated by `tests/run.sh`.

## 1. Interview (Coordinator)

**Coordinator:** I am going to ask a few questions to build your team of bots.
It takes about 10 minutes. First: who are you and what do you do?

**Lia:** I am an architect and I have a small studio, with two people, that does
home renovations.

**Coordinator:** What are your goals for the next 3 months?

**Lia:** Answer clients faster, close more proposals and stop
missing construction deadlines.

**Coordinator:** Which tasks repeat every week?

**Lia:** Answering quote requests, building proposals, scheduling visits,
chasing suppliers about deliveries and posting the before and after on Instagram.

**Coordinator:** Which tools and accounts do you use?

**Lia:** Gmail, Google Calendar, a projects spreadsheet in Google Drive and
Instagram.

**Coordinator:** What is the priority when everything gets tight?

**Lia:** Projects in progress first, then new proposals.

**Coordinator:** What are your boundaries, that is, what must never happen
without you?

**Lia:** Nothing is sent to a client without me seeing it. Nothing is published. No price
outside my table. No paying or buying.

**Coordinator:** What is your time zone? And what can the Learning bot
improve on its own?

**Lia:** São Paulo. It can adjust the formats and steps of the bots themselves,
as long as it can be undone. For the rest, it asks me. It can run every day at 6 PM.

## 2. Map proposal (Coordinator)

Besides the 4 infrastructure bots (Coordinator, Bot Control, Learning
and Improvement, Repository Watcher), I propose **5 operational bots**:

| Bot | Input | Output | Owner | Permission (on its own · with approval) | First test |
|---|---|---|---|---|---|
| Quotes | quote requests in Gmail | draft reply + request sheet | Coordinator | read and draft · send | Draft a reply to 2 fictitious requests |
| Proposals | request sheet + price table | proposal as a document, for review | Coordinator | build document with the table · send, price outside the table | Fictitious bathroom renovation proposal |
| Visit Scheduling | visit requests, Google Calendar | 3 time options + draft invitation | Coordinator | read the calendar · create event, invite | Propose visits for 2 fictitious clients |
| Projects and Suppliers | projects spreadsheet in Drive | weekly status, delays, draft payment reminders | Coordinator | read the spreadsheet · send reminder, change the spreadsheet | Status of a fictitious project with 1 delay |
| Instagram Content | project photos and notes | caption + draft post sequence | Coordinator | draft · publish | Caption for a fictitious before and after |

Routine cadence: Watcher every Monday at 09:00 and Self-learning every day
at 18:00, both in America/Sao_Paulo.

## 3. Sign-off

**Coordinator:** Do you sign off on this map? May I ask Bot Control to
create the 5 bots? For each one, I will show the name, its reply confirming the
role and the result of the first test.

**Lia:** I sign off.

**Coordinator:** Recorded: signed off by Lia on 2026-01-10 10:42
(America/Sao_Paulo). I saved `$ESTADO/mapa.json` and `$ESTADO/autorizacao.json`.

## 4. Plan and creation (Bot Control)

```text
$ python3 "$KIT/ferramentas/mapa.py" validar --mapa "$ESTADO/mapa.json"
{"valido": true, "erros": []}
$ python3 "$KIT/ferramentas/mapa.py" plano --mapa "$ESTADO/mapa.json" --existentes existentes.json
Coordinator ............ REUTILIZAR (same name and role; it was the main bot)
Bot Control ............ CRIAR
Learning and Improvement CRIAR
Repository Watcher ..... CRIAR
Quotes ................. CRIAR
Proposals .............. CRIAR
Visit Scheduling ....... CRIAR
Projects and Suppliers . CRIAR
Instagram Content ...... CRIAR
```

For each bot marked CRIAR, Bot Control creates the bot (or guides Lia: **New
Bot** → name → **Create**), pastes the prompt built from
[perfis-exemplo.md](../bots/perfis-exemplo.md) and logs the change.

## 5. Evidence delivered

| Bot | In the sidebar | Confirmed the role | First test |
|---|---|---|---|
| Quotes | yes | yes | 2 drafts, none sent |
| Proposals | yes | yes | document generated with the table |
| Visit Scheduling | yes | yes | 3 times per client, no invitation sent |
| Projects and Suppliers | yes | yes | delay identified, reminder drafted |
| Instagram Content | yes | yes | caption drafted, nothing published |

> In a real bootstrap, this table has real links or screenshots. If a bot
> cannot be created, the row says `ASSISTIDO` (assisted) or `BLOQUEADO` (blocked) with the reason.

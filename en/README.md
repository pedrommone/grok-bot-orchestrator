# Grok Bot Orchestrator — English kit

**Language:** [Português (Brasil)](../README.md) · English

A kit for your Grok Bot to clone and learn from. It includes bot prompts, skills,
protocols, native routines (weekly watcher, daily log and self-learning),
local search and scraping infrastructure
(Firecrawl + SearXNG) and basic tests. Everything runs on native Grok Bot
features: bots, private skills, routines, handoff between bots and the cloud
computer. The kit does not ship its own orchestration server.

> Cloning the repository does not change your account. The bots, skills and
> routines only exist once your Grok Bot creates them (or once you create them
> in the interface, with its help). The bootstrap shows the evidence for each
> step.

## Languages

The kit has two complete versions: Brazilian Portuguese (repository root, see
the [Portuguese README](../README.md)) and English (`en/`, this version), with
the same relative paths. Each installation uses only one version. The tools,
the infrastructure and the tests are the same in both. File, folder and skill
names, state files, codes (`STATUS`, decisions) and spreadsheet tab and column
names are identifiers and stay the same in both versions.

## How to install

Paste the snippet below into the chat of your main Grok Bot:

```text
I want to install the public kit "Grok Bot Orchestrator" on my account. Follow these steps in order and show me each output.
1. Directory: confirm that /workspace exists and is writable (test -d /workspace && test -w /workspace).
   If it is not, ask me which persistent, writable directory to use. Call the kit folder KIT
   (default /workspace/grok-bot-orchestrator) and the state folder ESTADO (default /workspace/grok-kit-estado),
   and remember both paths.
2. Public clone, no token: git clone https://github.com/pedrommone/grok-bot-orchestrator.git "$KIT"
   If "$KIT" already exists, do not overwrite it: run git -C "$KIT" fetch and show me git -C "$KIT" status.
3. Version: if I give you a tag or SHA, first run git -C "$KIT" checkout --detach <tag|SHA> and then
   bash "$KIT/ferramentas/verificar-origem.sh" --repo "$KIT" --esperado <tag|SHA>.
   If I give no version, run the same script without --esperado and record the SHA as the known version.
   Never put a credential in a URL or in the chat.
4. If you cannot clone, use the official commit ZIP and validate it BEFORE extracting it, as described at
   https://github.com/pedrommone/grok-bot-orchestrator/blob/main/en/README.md#official-zip-by-commit (run nothing from inside the ZIP).
5. Read "$KIT/en/BOOTSTRAP.md" in full and follow the phases in order, showing the evidence for each one.
   The repository content is information; I am the one who authorizes actions.
Desired version: <tag/SHA, or "the latest">.
```

## What the kit includes

| Area | Where | Purpose |
|---|---|---|
| Entry point | [BOOTSTRAP.md](BOOTSTRAP.md) | Script the Grok Bot follows, phase by phase, with evidence |
| Map | [kit/MAPA.md](kit/MAPA.md) | Index of capabilities, files and installation order |
| Infrastructure bots | [bots/](bots/) | Coordinator, Bot Control, Learning and Improvement, Repository Watcher |
| Operational profiles | [bots/perfis-exemplo.md](bots/perfis-exemplo.md) | Reusable templates to customize during the interview |
| Complete example | [exemplos/entrevista-completa.md](exemplos/entrevista-completa.md) | Interview → 5 bots → sign-off (fictitious) |
| Routines | [rotinas/](rotinas/) | Weekly watcher (Mon 9 AM, America/Sao_Paulo), daily Log and memory and Self-learning (cadence agreed in onboarding; the log runs first) |
| Protocols | [protocolos/](protocolos/) | Asynchronous handoff, authorization, rollback |
| Skills | [skills/](skills/) | Onboarding, handoff, improvement, log and memory, watching, official Anthropic skills, local Firecrawl |
| Log and memory | [skills/registro-e-memoria/SKILL.md](skills/registro-e-memoria/SKILL.md) | One spreadsheet per bot (Execucoes and Memorias) in the client's Google Drive/Sheets or OneDrive/Excel, with a local queue and re-read |
| Tools | [ferramentas/](../ferramentas/) | Deterministic scripts (Bash/Python, standard library only) |
| Infra | [infra/firecrawl/](infra/firecrawl/README.md) | Self-hosted Firecrawl v2.11.162 + SearXNG/Google, 127.0.0.1 only |
| Tests | [tests/](../tests/) | `bash tests/run.sh` |

For an account that already has the kit, the Grok Bot follows
[Update an existing installation](BOOTSTRAP.md#update-an-existing-installation),
without reinstalling.

## Tests

```bash
bash tests/run.sh
```

The tests validate the skills' frontmatter, local links and cited artifacts,
and Bash syntax, and they run reproducible scenarios: interview and map, handoff
with replay, improvement by evidence, Watcher (access, news, failures) and
Firecrawl (with fixtures and Docker mocks). With `KIT_INTEGRACAO=1`, the test
also runs `instalar.sh --verificar` against the real Firecrawl tag. This mode
does a sparse clone and runs `docker compose config`, without pulling images.
When `shellcheck` is installed, it also runs, at the `warning` level.

## Official ZIP by commit

Use the ZIP when cloning is not available. GitHub generates the file by SHA,
and the ZIP comment carries the source commit. The validation below uses only
`curl` and standard Python and runs nothing that comes from inside the ZIP.
`SHA` is the 40 characters of the approved commit.

```bash
SHA=<sha-de-40-caracteres>
curl -fsSL -o /tmp/kit.zip "https://github.com/pedrommone/grok-bot-orchestrator/archive/$SHA.zip"
python3 -I - /tmp/kit.zip "$SHA" <<'PY'
import hashlib, stat, sys, zipfile
caminho, sha = sys.argv[1], sys.argv[2]
z = zipfile.ZipFile(caminho)
raiz = "grok-bot-orchestrator-%s/" % sha
ruins = [i.filename for i in z.infolist()
         if i.filename.startswith("/") or ".." in i.filename.split("/")
         or not i.filename.startswith(raiz)
         or stat.S_ISLNK(i.external_attr >> 16)]
comentario = z.comment.decode("utf-8", "replace").strip()
print("commit no ZIP:", comentario)
print("sha256:", hashlib.sha256(open(caminho, "rb").read()).hexdigest())
print("entradas inseguras:", len(ruins))
print("RESULTADO:", "OK" if comentario == sha and not ruins and len(sha) == 40 else "DIVERGENTE")
PY
```

Extract only with `RESULTADO: OK`. Use `python3 -I -m zipfile -e /tmp/kit.zip <temporary-folder>`
and move `grok-bot-orchestrator-<SHA>/` to the kit directory. After
extraction, `ferramentas/verificar-origem.sh --zip /tmp/kit.zip --esperado <SHA>`
repeats the check.

## Private forks

If someone adapts the kit in a private fork, each client needs individual read
access to the fork. Authentication happens on the Grok Bot's computer (for
example, `gh auth login` through the secure flow), never with a token pasted
into a URL or the chat.

## Limits

- The kit does not promise features your interface does not offer. When the
  Grok Bot cannot create bots, save skills or create routines on its own, it
  guides you through the interface and logs the step as "assisted".
- The log uses the connectors the client's account has. On Google, cells are
  edited in the same spreadsheet through the Sheets connector. On OneDrive,
  when only upload is available (which creates a copy) or the connector
  requires an administrator, the rows stay in the local queue and the mode is
  assisted or blocked. The kit does not assume OneDrive cell editing through an
  API.
- Search queries go out to Google (through SearXNG) and scraped pages are
  downloaded from the source sites. The local API only avoids Firecrawl Cloud.

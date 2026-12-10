---
name: firecrawl-local
description: Installs and verifies self-hosted Firecrawl (tag v2.11.162) with SearXNG restricted to Google in Docker Compose, ports bound to 127.0.0.1 only, no sudo, no token and without touching anyone else's installation; runs Google search with proven provenance (SearXNG JSON with engine=google on every result) and scraping through /v2/scrape, with a real smoke test. Use when the client approves local search and scraping, during bootstrap (phase 7), or when local search or scraping fails and needs diagnosis. Do not use for Firecrawl Cloud, to expose the API on the internet or to switch search engines without telling the client.
---

# Local Firecrawl

## When to use

- Phase 7 of the bootstrap, or when the client asks for local search and scraping.
- Diagnosing local search or scraping that stopped working.

## Verified facts (tag v2.11.162, commit `7666c1f9ae8720a6bba271e0f60b6a217f8a5210`)

- The upstream `docker-compose.yaml` publishes the API on all interfaces
  (`"${PORT:-3002}:${INTERNAL_PORT:-3002}"`). The kit replaces that with
  `127.0.0.1` through `compose.kit.yaml`.
- `apps/api/src/search/v2/index.ts` uses SearXNG when `SEARXNG_ENDPOINT` is
  set, but **falls back to DuckDuckGo** when SearXNG returns no web results.
  `searxng.ts` discards the `engine` field. So a `/v2/search` response **does
  not prove** it came from Google. Setting `SEARXNG_ENGINES` or having a
  passing health check does not prove it either.
- The "Firecrawl Local" binary forwards `/v2/search` to Firecrawl Cloud
  (docs.firecrawl.dev/quickstarts/firecrawl-local). It does not fit this kit.

## Where to install

The `localhost` of the computer in the Grok Bot's cloud is **another host**,
different from the client's computer. Choose with the client, in this order:

1. **The Grok Bot's computer:** only if `docker` exists and works there and the
   client authorizes it. Packages and images can disappear on a computer update
   or reset; run `--verificar` again afterwards.
2. **A host managed by the client** (Mac or Linux with Docker): the client runs
   the installer. Search and scraping are available on that host.
3. **An authenticated HTTPS connector restricted** to that host: only if the
   client authorizes it and sets up authentication and origin restriction.
   **Never** publish the test API without authentication.

With none of these options, log `BLOQUEADO` (blocked) and explain why.

## Sequence

1. `bash "$KIT/infra/firecrawl/instalar.sh" --verificar [--dir <dir>]`: runs the
   pre-checks and the sparse clone of the tag, checks the commit and the
   upstream contract, and runs `docker compose config` with ports on 127.0.0.1
   only. It does not download images.
2. `bash "$KIT/infra/firecrawl/instalar.sh" --subir [--dir <dir>]`: checks the
   disk (default: 20 GiB free), builds, brings the stack up, waits for
   readiness and runs `smoke.sh`.
3. Proven Google search:
   `bash "$KIT/infra/firecrawl/busca-google.sh" --raspar --limite 3 "<query>"`.

## Interpretation

| Output | Meaning | Action |
|---|---|---|
| `PROVADO_GOOGLE` | every result carries `engine=google` and no engine is blocked | use the results |
| `BLOQUEIO` | CAPTCHA, rate limit or access denied from Google | tell the client; do **not** switch engines silently |
| `SEM_RESULTADOS` | Google answered with no results | rephrase the query |
| `PROVENIENCIA_INVALIDA` | some result came from another engine | do not use it; review `settings.yml` |
| `FALHA_CONFIG` / `FALHA_LEITURA` | JSON disabled or SearXNG is down | diagnose with `docker compose ps/logs` |
| `RASPAGEM_FALHOU` | the search was proven, but `/v2/scrape` failed | check the `api` and `playwright-service` logs |
| installer `3` / `4` / `5` | environment block / someone else's ownership / upstream mismatch | report the exact message |

## What to return

The chosen environment and who approved it, the real output of `instalar.sh`
(result and code), the output of `smoke.sh` and, for each search, the STATUS
with the verified URLs. When blocked, give the exact message and the next step.

## Privacy

The local API avoids Firecrawl Cloud, but queries still go out to Google (via
SearXNG) and pages are still downloaded from the source sites.

## What requires approval

The installation environment, disk use, any exposure beyond 127.0.0.1 and the
use of another search engine when Google is blocked.

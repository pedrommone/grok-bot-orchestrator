# Local Firecrawl + proven Google

This guide installs self-hosted Firecrawl, pinned to tag **v2.11.162**, with a
SearXNG restricted to the Google engine, through Docker Compose, on macOS or
Linux.

| Guarantee | How |
|---|---|
| Pinned version | clone of the tag with a check of commit `7666c1f9ae8720a6bba271e0f60b6a217f8a5210` |
| 127.0.0.1 only | `compose.kit.yaml` replaces the upstream port (all interfaces) with `127.0.0.1`; the installer checks the rendered configuration |
| No sudo | the script never calls `sudo`; without Docker permission it stops with `BLOQUEIO` |
| No token | the clone is public over HTTPS with an empty `credential.helper` and `GIT_TERMINAL_PROMPT=0` |
| Does not touch anyone else's stack | `.grok-kit-firecrawl` marker in the directory; Compose project named from the absolute path; `working_dir` label checked before `--parar` and `--subir`; a port held by another process is refused |
| Local secrets | `kit.env` with permission 600 and locally generated passwords |
| Stuck Docker | every Docker call has a timeout (`timeout`, `gtimeout` or `perl alarm`) |

## Why `/v2/search` is not proof of Google

The points below were verified in the tag's code:

- [`apps/api/src/search/v2/index.ts`](https://github.com/firecrawl/firecrawl/blob/v2.11.162/apps/api/src/search/v2/index.ts)
  calls SearXNG when `SEARXNG_ENDPOINT` is set and, if it returns no web
  results, falls back to DuckDuckGo.
- `searxng.ts` maps each result only to `url`, `title` and `description` and
  discards the `engine`.

So neither the `/v2/search` response, nor `SEARXNG_ENGINES=google`, nor a
health check proves the search came from Google. The kit sets
`SEARXNG_ENDPOINT` and `SEARXNG_ENGINES=google` on the private network, for
anyone who wants to use `/v2/search`, but the **proven search** takes another
path:

1. [`busca-google.sh`](../../../infra/firecrawl/busca-google.sh) queries the local SearXNG JSON
   (`engines=google`);
2. it requires `engine == "google"` and `engines == ["google"]` on **every**
   result, and an empty `unresponsive_engines`;
3. only then does it scrape the verified URLs with `POST /v2/scrape`.

If Google blocks (CAPTCHA, 429, access denied), the result is `BLOQUEIO`. The
kit does not switch engines silently.

The "Firecrawl Local" binary ([docs](https://docs.firecrawl.dev/quickstarts/firecrawl-local))
forwards `/v2/search` to Firecrawl Cloud and is therefore not used here.

## Where to run

The Grok Bot's cloud computer is another host: its `127.0.0.1` is not the
client's. To choose the environment, see the skill
[firecrawl-local](../../skills/firecrawl-local/SKILL.md). Never publish the
test API without authentication.

## Steps

```bash
# 1. Verify: sparse clone of the tag + docker compose config. Does not download images.
bash infra/firecrawl/instalar.sh --verificar --dir ~/.local/share/grok-kit/firecrawl

# 2. Bring up in the approved environment: build + up + readiness + smoke. Requires 20 GiB free by default.
bash infra/firecrawl/instalar.sh --subir --dir ~/.local/share/grok-kit/firecrawl

# 3. Proven Google search + scrape
bash infra/firecrawl/busca-google.sh --raspar --limite 3 "consulta"

# Stop (only the kit's project in this directory)
bash infra/firecrawl/instalar.sh --parar --dir ~/.local/share/grok-kit/firecrawl
```

Options: `--tag` and `--commit-esperado`, for another tag that has already been
checked; `--porta` (default 3002); `--porta-searxng` (default 8088);
`--min-livre-gb`.

### Smoke test ([smoke.sh](../../../infra/firecrawl/smoke.sh))

1. `GET /health/readiness` → `{"status":"ok"}`. This only proves the API
   responds.
2. `POST /v2/scrape` on `https://example.com` → `success: true` with markdown
   containing "Example Domain".
3. `busca-google.sh --raspar --limite 1`: proven Google and a scrape of the
   first result.

The smoke test only prints `SMOKE: OK` when all three steps pass.

## Exit codes

`instalar.sh`: 0 ok · 2 usage · 3 environment block · 4 someone else's
ownership · 5 upstream mismatch · 6 smoke failed.

`busca-google.sh`: 0 `PROVADO_GOOGLE` · 2 `BLOQUEIO` · 3 `SEM_RESULTADOS` ·
4 `PROVENIENCIA_INVALIDA` · 5 `FALHA_LEITURA` · 6 `FALHA_CONFIG` ·
7 `RASPAGEM_FALHOU` · 8 usage.

## What this guide does not cover

- API authentication, TLS and data persistence, which are Firecrawl production
  requirements ("Before production" section of the official guide).
- Upgrading to another tag without reviewing that tag's `docker-compose.yaml`
  and `apps/api/src/search`.
- SearXNG's `settings.yml` (`keep_only: [google]`, `json` format,
  `SEARXNG_SECRET` through an environment variable) follows the SearXNG
  documentation and is only confirmed on `--subir`. If the smoke test fails at
  step 3 with `FALHA_CONFIG`, review that file.

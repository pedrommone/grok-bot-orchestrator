# Firecrawl local + Google comprovado

Este guia instala o Firecrawl self-host, fixado na tag **v2.11.162**, com um
SearXNG restrito ao engine Google, pelo Docker Compose, em macOS ou Linux.

| Garantia | Como |
|---|---|
| Versão fixada | clone da tag com conferência do commit `7666c1f9ae8720a6bba271e0f60b6a217f8a5210` |
| Só 127.0.0.1 | `compose.kit.yaml` troca a porta upstream (todas as interfaces) por `127.0.0.1`; o instalador confere a configuração renderizada |
| Sem sudo | o script não chama `sudo`; sem permissão no Docker, ele para com `BLOQUEIO` |
| Sem token | o clone é público por HTTPS com `credential.helper` vazio e `GIT_TERMINAL_PROMPT=0` |
| Não toca em stack alheio | marcador `.grok-kit-firecrawl` no diretório; projeto Compose com nome derivado do caminho absoluto; etiqueta `working_dir` conferida antes de `--parar` e `--subir`; porta ocupada por outro processo é recusada |
| Segredos locais | `kit.env` com permissão 600 e senhas geradas localmente |
| Docker travado | toda chamada ao Docker tem timeout (`timeout`, `gtimeout` ou `perl alarm`) |

## Por que não usar `/v2/search` como prova de Google

Os pontos abaixo foram verificados no código da tag:

- [`apps/api/src/search/v2/index.ts`](https://github.com/firecrawl/firecrawl/blob/v2.11.162/apps/api/src/search/v2/index.ts)
  chama o SearXNG quando `SEARXNG_ENDPOINT` está definido e, se ele não
  devolver resultados web, cai para DuckDuckGo.
- `searxng.ts` mapeia cada resultado só para `url`, `title` e `description` e
  descarta o `engine`.

Portanto nem a resposta de `/v2/search`, nem `SEARXNG_ENGINES=google`, nem um
health check provam que a busca veio do Google. O kit configura
`SEARXNG_ENDPOINT` e `SEARXNG_ENGINES=google` na rede privada, para quem quiser
usar `/v2/search`, mas a **busca comprovada** usa outro caminho:

1. [`busca-google.sh`](busca-google.sh) consulta o JSON do SearXNG local
   (`engines=google`);
2. exige `engine == "google"` e `engines == ["google"]` em **cada** resultado,
   e `unresponsive_engines` vazio;
3. só então raspa as URLs verificadas com `POST /v2/scrape`.

Se o Google bloquear (CAPTCHA, 429, acesso negado), o resultado é `BLOQUEIO`.
O kit não troca de motor em silêncio.

O binário "Firecrawl Local" ([docs](https://docs.firecrawl.dev/quickstarts/firecrawl-local))
encaminha `/v2/search` ao Firecrawl Cloud e por isso não é usado aqui.

## Onde rodar

O computador na nuvem do Grok Bot é outro host: o `127.0.0.1` dele não é o do
cliente. Para escolher o ambiente, veja a skill
[firecrawl-local](../../skills/firecrawl-local/SKILL.md). Nunca publique a API
de teste sem autenticação.

## Passos

```bash
# 1. Verificar: clone esparso da tag + docker compose config. Não baixa imagens.
bash infra/firecrawl/instalar.sh --verificar --dir ~/.local/share/grok-kit/firecrawl

# 2. Subir no ambiente aprovado: build + up + prontidão + smoke. Exige 20 GiB livres por padrão.
bash infra/firecrawl/instalar.sh --subir --dir ~/.local/share/grok-kit/firecrawl

# 3. Busca Google comprovada + scrape
bash infra/firecrawl/busca-google.sh --raspar --limite 3 "consulta"

# Parar (só o projeto do kit neste diretório)
bash infra/firecrawl/instalar.sh --parar --dir ~/.local/share/grok-kit/firecrawl
```

Opções: `--tag` e `--commit-esperado`, para outra tag já conferida;
`--porta` (padrão 3002); `--porta-searxng` (padrão 8088); `--min-livre-gb`.

### Smoke test ([smoke.sh](smoke.sh))

1. `GET /health/readiness` → `{"status":"ok"}`. Isso só prova que a API
   responde.
2. `POST /v2/scrape` em `https://example.com` → `success: true` com markdown
   contendo "Example Domain".
3. `busca-google.sh --raspar --limite 1`: Google comprovado e scrape do
   primeiro resultado.

O smoke só imprime `SMOKE: OK` quando os três passos passam.

## Códigos de saída

`instalar.sh`: 0 ok · 2 uso · 3 bloqueio de ambiente · 4 propriedade alheia ·
5 upstream divergente · 6 smoke falhou.

`busca-google.sh`: 0 `PROVADO_GOOGLE` · 2 `BLOQUEIO` · 3 `SEM_RESULTADOS` ·
4 `PROVENIENCIA_INVALIDA` · 5 `FALHA_LEITURA` · 6 `FALHA_CONFIG` ·
7 `RASPAGEM_FALHOU` · 8 uso.

## O que este guia não cobre

- Autenticação da API, TLS e persistência de dados, que são requisitos de
  produção do Firecrawl (seção "Before production" do guia oficial).
- Atualizar para outra tag sem revisar o `docker-compose.yaml` e
  `apps/api/src/search` da nova tag.
- O `settings.yml` do SearXNG (`keep_only: [google]`, formato `json`,
  `SEARXNG_SECRET` por variável de ambiente) segue a documentação do SearXNG e
  só se confirma no `--subir`. Se o smoke falhar no passo 3 com
  `FALHA_CONFIG`, revise esse arquivo.

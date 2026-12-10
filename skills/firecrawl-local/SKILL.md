---
name: firecrawl-local
description: Instala e verifica Firecrawl self-host (tag v2.11.162) com SearXNG restrito ao Google em Docker Compose, portas só em 127.0.0.1, sem sudo, sem token e sem tocar em instalação alheia; faz busca Google com proveniência comprovada (SearXNG JSON com engine=google por resultado) e scraping via /v2/scrape, com smoke test real. Use quando o cliente aprovar busca e scraping locais, no bootstrap (fase 7), ou quando a busca/scraping local falhar e precisar de diagnóstico. Não use para Firecrawl Cloud, para expor a API na internet ou para trocar de motor de busca sem avisar.
---

# Firecrawl local

## Quando usar

- Fase 7 do bootstrap, ou quando o cliente pedir busca e scraping locais.
- Diagnóstico de busca ou scraping local que parou de funcionar.

## Fatos verificados (tag v2.11.162, commit `7666c1f9ae8720a6bba271e0f60b6a217f8a5210`)

- O `docker-compose.yaml` upstream publica a API em todas as interfaces
  (`"${PORT:-3002}:${INTERNAL_PORT:-3002}"`). O kit troca isso por
  `127.0.0.1` com `compose.kit.yaml`.
- `apps/api/src/search/v2/index.ts` usa o SearXNG quando `SEARXNG_ENDPOINT`
  está definido, mas **cai para DuckDuckGo** quando o SearXNG não devolve
  resultados web. `searxng.ts` descarta o campo `engine`. Por isso, a resposta
  de `/v2/search` **não prova** que veio do Google. Configurar `SEARXNG_ENGINES`
  ou ter health check OK também não prova.
- O binário "Firecrawl Local" encaminha `/v2/search` para o Firecrawl Cloud
  (docs.firecrawl.dev/quickstarts/firecrawl-local). Ele não serve para este
  kit.

## Onde instalar

O `localhost` do computador na nuvem do Grok Bot é **outro host**, diferente do
computador do cliente. Escolha com o cliente, nesta ordem:

1. **Computador do Grok Bot:** só se `docker` existir e funcionar ali e o
   cliente autorizar. Pacotes e imagens podem sumir em update ou reset do
   computador; refaça o `--verificar` depois.
2. **Host administrado pelo cliente** (Mac ou Linux com Docker): o cliente
   roda o instalador. Busca e scraping ficam disponíveis nesse host.
3. **Conector HTTPS autenticado e restrito** a esse host: só se o cliente
   autorizar e configurar autenticação e restrição de origem. **Nunca**
   publique a API de teste sem autenticação.

Sem nenhuma dessas opções, registre `BLOQUEADO` e explique o motivo.

## Sequência

1. `bash "$KIT/infra/firecrawl/instalar.sh" --verificar [--dir <dir>]`: faz as
   pré-checagens e o clone esparso da tag, confere o commit e o contrato
   upstream e roda `docker compose config` com portas só em 127.0.0.1. Não
   baixa imagens.
2. `bash "$KIT/infra/firecrawl/instalar.sh" --subir [--dir <dir>]`: checa o
   disco (padrão: 20 GiB livres), faz o build, sobe a stack, espera a
   prontidão e roda `smoke.sh`.
3. Busca Google comprovada:
   `bash "$KIT/infra/firecrawl/busca-google.sh" --raspar --limite 3 "<consulta>"`.

## Interpretação

| Saída | Significado | Ação |
|---|---|---|
| `PROVADO_GOOGLE` | todos os resultados trazem `engine=google` e nenhum engine bloqueado | usar os resultados |
| `BLOQUEIO` | CAPTCHA, limite ou acesso negado do Google | informar o cliente; **não** trocar de motor em silêncio |
| `SEM_RESULTADOS` | o Google respondeu sem resultados | reformular a consulta |
| `PROVENIENCIA_INVALIDA` | algum resultado veio de outro engine | não usar; revisar `settings.yml` |
| `FALHA_CONFIG` / `FALHA_LEITURA` | JSON desabilitado ou SearXNG fora do ar | diagnosticar com `docker compose ps/logs` |
| `RASPAGEM_FALHOU` | a busca foi provada, mas o `/v2/scrape` falhou | ver os logs de `api` e `playwright-service` |
| instalador `3` / `4` / `5` | bloqueio de ambiente / propriedade alheia / upstream divergente | reportar exatamente a mensagem |

## O que retornar

O ambiente escolhido e quem aprovou, a saída real de `instalar.sh` (resultado e
código), a saída de `smoke.sh` e, em cada busca, o STATUS com as URLs
verificadas. Quando houver bloqueio, informe a mensagem exata e o próximo
passo.

## Privacidade

A API local evita o Firecrawl Cloud, mas as consultas ainda saem para o Google
(via SearXNG) e as páginas são baixadas dos sites de origem.

## O que exige aprovação

O ambiente de instalação, o uso de disco, qualquer exposição além de
127.0.0.1 e o uso de outro motor de busca quando o Google estiver bloqueado.

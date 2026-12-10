#!/usr/bin/env bash
# Smoke test documentado do Firecrawl local do kit. Não simula sucesso: cada
# passo faz uma requisição real e o resultado final é OK só se todos passarem.
#   1. GET  /health/readiness            (só prova que a API responde)
#   2. POST /v2/scrape https://example.com (prova pipeline de scrape + saída de rede)
#   3. busca-google.sh --raspar --limite 1 (prova Google via SearXNG JSON + scrape)
# Uso: smoke.sh [--firecrawl URL] [--searxng URL] [--consulta TEXTO]
set -uo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
FIRECRAWL="http://127.0.0.1:3002"
SEARXNG="http://127.0.0.1:8088"
CONSULTA="example domain iana"

valor() {
  if [ "$2" -lt 2 ] || [ -z "$3" ] || [ "${3#--}" != "$3" ]; then
    echo "Opção $1 exige um valor" >&2; exit 2
  fi
}
while [ $# -gt 0 ]; do
  case "$1" in
    --firecrawl) valor "$1" $# "${2-}"; FIRECRAWL="$2"; shift 2 ;;
    --searxng) valor "$1" $# "${2-}"; SEARXNG="$2"; shift 2 ;;
    --consulta) valor "$1" $# "${2-}"; CONSULTA="$2"; shift 2 ;;
    -h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Opção desconhecida: $1" >&2; exit 2 ;;
  esac
done

passo() { printf '[smoke] %s\n' "$*"; }

if curl -fsS -m 5 "${FIRECRAWL%/}/health/readiness" 2>/dev/null | grep -q '"ok"'; then
  passo "1/3 readiness: OK"
else
  passo "1/3 readiness: FALHOU"; echo "SMOKE: FALHOU (readiness)"; exit 1
fi

resposta="$(curl -sS -m 75 -X POST "${FIRECRAWL%/}/v2/scrape" -H 'Content-Type: application/json' \
  -d '{"url":"https://example.com","formats":["markdown"],"timeout":60000}' 2>/dev/null)"
if printf '%s' "$resposta" | python3 -I -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d.get("success") and "Example Domain" in (d.get("data") or {}).get("markdown","") else 1)' 2>/dev/null; then
  passo "2/3 /v2/scrape example.com: OK"
else
  passo "2/3 /v2/scrape example.com: FALHOU"; echo "SMOKE: FALHOU (scrape)"; exit 1
fi

if "$AQUI/busca-google.sh" --searxng "$SEARXNG" --firecrawl "$FIRECRAWL" --limite 1 --raspar "$CONSULTA"; then
  passo "3/3 Google comprovado + scrape: OK"
else
  rc=$?
  passo "3/3 Google comprovado + scrape: FALHOU (código $rc; 2 = bloqueio real do Google, não troque de motor)"
  echo "SMOKE: FALHOU (busca)"; exit 1
fi
echo "SMOKE: OK"

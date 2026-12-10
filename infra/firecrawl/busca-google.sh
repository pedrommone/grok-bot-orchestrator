#!/usr/bin/env bash
# Busca Google com proveniência comprovada: consulta o JSON do SearXNG local
# restrito ao engine google, exige que CADA resultado prove engine=google e que
# nenhum engine esteja bloqueado, e só então (opcional) raspa os resultados
# verificados com /v2/scrape do Firecrawl local.
#
# Não usa /v2/search: na tag v2.11.162 ele cai para DuckDuckGo quando o SearXNG
# não devolve resultados e descarta o campo "engine", então não prova Google.
#
# Uso: busca-google.sh [--searxng URL] [--firecrawl URL] [--limite N] [--idioma pt-BR]
#                      [--raspar] [--resposta-searxng ARQ_JSON] "consulta"
#   --resposta-searxng usa um JSON salvo (testes/reprodução) em vez da rede.
#
# Códigos: 0 PROVADO_GOOGLE · 2 BLOQUEIO (CAPTCHA, limite, acesso negado)
#          3 SEM_RESULTADOS · 4 PROVENIENCIA_INVALIDA · 5 FALHA_LEITURA
#          6 FALHA_CONFIG (JSON desabilitado, resposta não-JSON) · 7 RASPAGEM_FALHOU
#          8 uso incorreto
set -uo pipefail

SEARXNG="http://127.0.0.1:8088"
FIRECRAWL="http://127.0.0.1:3002"
LIMITE=5
IDIOMA="pt-BR"
RASPAR=""
ARQ=""
CONSULTA=""

valor() {
  if [ "$2" -lt 2 ] || [ -z "$3" ] || [ "${3#--}" != "$3" ]; then
    echo "Opção $1 exige um valor" >&2; exit 8
  fi
}
while [ $# -gt 0 ]; do
  case "$1" in
    --searxng) valor "$1" $# "${2-}"; SEARXNG="$2"; shift 2 ;;
    --firecrawl) valor "$1" $# "${2-}"; FIRECRAWL="$2"; shift 2 ;;
    --limite) valor "$1" $# "${2-}"; LIMITE="$2"; shift 2 ;;
    --idioma) valor "$1" $# "${2-}"; IDIOMA="$2"; shift 2 ;;
    --resposta-searxng) valor "$1" $# "${2-}"; ARQ="$2"; shift 2 ;;
    --raspar) RASPAR=1; shift ;;
    -h|--help) sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    --*) echo "Opção desconhecida: $1" >&2; exit 8 ;;
    *) CONSULTA="$1"; shift ;;
  esac
done
[ -n "$CONSULTA" ] || { echo "Informe a consulta" >&2; exit 8; }
case "$LIMITE" in ''|*[!0-9]*) echo "--limite deve ser numérico" >&2; exit 8 ;; esac

TMP="$(mktemp -d 2>/dev/null)" || { echo "STATUS: FALHA_LEITURA (mktemp)"; exit 5; }
[ -n "$TMP" ] && [ -d "$TMP" ] || { echo "STATUS: FALHA_LEITURA (mktemp)"; exit 5; }
trap 'rm -rf "$TMP"' EXIT
CONSULTADO_EM="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

if [ -n "$ARQ" ]; then
  cp "$ARQ" "$TMP/resposta.json" 2>/dev/null || { echo "STATUS: FALHA_LEITURA (arquivo $ARQ)"; exit 5; }
  HTTP="200"
else
  HTTP="$(curl -sS -m 30 -G -o "$TMP/resposta.json" -w '%{http_code}' "${SEARXNG%/}/search" \
    --data-urlencode "q=$CONSULTA" --data-urlencode "format=json" --data-urlencode "engines=google" \
    --data-urlencode "language=$IDIOMA" --data-urlencode "pageno=1" 2>"$TMP/curl.err")" \
    || { echo "STATUS: FALHA_LEITURA"; echo "Motivo: SearXNG inacessível em $SEARXNG ($(head -n 1 "$TMP/curl.err"))"; exit 5; }
fi
case "$HTTP" in
  200) ;;
  403) echo "STATUS: FALHA_CONFIG"; echo "Motivo: HTTP 403 do SearXNG (formato json desabilitado ou acesso negado)"; exit 6 ;;
  429) echo "STATUS: BLOQUEIO"; echo "Motivo: HTTP 429 do SearXNG (limite de requisições)"; exit 2 ;;
  *) echo "STATUS: FALHA_LEITURA"; echo "Motivo: HTTP $HTTP do SearXNG"; exit 5 ;;
esac

python3 -I - "$TMP/resposta.json" "$CONSULTA" "$LIMITE" "$CONSULTADO_EM" "$SEARXNG" > "$TMP/veredito.json" <<'PY'
import json, re, sys
arq, consulta, limite, quando, origem = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4], sys.argv[5]
def sair(status, codigo, motivo, extra=None):
    d = {"status": status, "codigo": codigo, "motivo": motivo, "consulta": consulta,
         "consultado_em": quando, "searxng": origem}
    d.update(extra or {})
    print(json.dumps(d, ensure_ascii=False, indent=2)); sys.exit(0)
try:
    dados = json.load(open(arq, encoding="utf-8"))
except Exception as e:
    sair("FALHA_CONFIG", 6, "resposta não é JSON (formato json habilitado?): %s" % type(e).__name__)
if not isinstance(dados, dict) or "results" not in dados:
    sair("FALHA_CONFIG", 6, "JSON sem campo 'results'")
bloqueados = dados.get("unresponsive_engines") or []
if bloqueados:
    texto = "; ".join("%s: %s" % (b[0], b[1]) if isinstance(b, list) and len(b) > 1 else str(b) for b in bloqueados)
    padrao = re.compile(r"captcha|too many|rate|limit|access denied|forbidden|suspend|blocked", re.I)
    if any(padrao.search(str(b)) for b in bloqueados):
        sair("BLOQUEIO", 2, "engine bloqueado: " + texto + ". Não troque de motor em silêncio; informe o cliente.")
    sair("FALHA_LEITURA", 5, "engine sem resposta: " + texto)
resultados = dados["results"]
if not resultados:
    sair("SEM_RESULTADOS", 3, "Google respondeu sem resultados para a consulta")
invalidos = []
for r in resultados:
    engs = r.get("engines") or []
    if r.get("engine") != "google" or not engs or any(e != "google" for e in engs):
        invalidos.append({"url": r.get("url"), "engine": r.get("engine"), "engines": engs})
if invalidos:
    sair("PROVENIENCIA_INVALIDA", 4, "%d resultado(s) sem prova de engine google" % len(invalidos), {"invalidos": invalidos})
verificados = [{"url": r["url"], "titulo": r.get("title", ""), "engine": r["engine"], "engines": r["engines"]}
               for r in resultados[:limite] if r.get("url")]
sair("PROVADO_GOOGLE", 0, "todos os %d resultados trazem engine=google e nenhum engine foi bloqueado" % len(resultados),
     {"resultados": verificados, "evidencia": {"total_resultados": len(resultados), "unresponsive_engines": []}})
PY
STATUS="$(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["status"], d["codigo"])' "$TMP/veredito.json" 2>/dev/null)" \
  || { echo "STATUS: FALHA_LEITURA (veredito)"; exit 5; }
CODIGO="${STATUS##* }"
echo "STATUS: ${STATUS% *}"
cat "$TMP/veredito.json"
[ "$CODIGO" = "0" ] || exit "$CODIGO"
[ -n "$RASPAR" ] || exit 0

echo
echo "Raspagem (/v2/scrape) dos resultados verificados:"
falhas=0
for url in $(python3 -I -c 'import json,sys; [print(r["url"]) for r in json.load(open(sys.argv[1]))["resultados"]]' "$TMP/veredito.json"); do
  corpo="$(python3 -I -c 'import json,sys; print(json.dumps({"url": sys.argv[1], "formats": ["markdown"], "timeout": 60000}))' "$url")"
  if curl -sS -m 75 -o "$TMP/scrape.json" -X POST "${FIRECRAWL%/}/v2/scrape" -H 'Content-Type: application/json' -d "$corpo" 2>/dev/null \
     && python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d.get("success") and (d.get("data") or {}).get("markdown") else 1)' "$TMP/scrape.json"; then
    tamanho="$(python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["data"]["markdown"]))' "$TMP/scrape.json")"
    echo "- OK $url (markdown: $tamanho caracteres)"
  else
    echo "- FALHOU $url"
    falhas=$((falhas + 1))
  fi
done
if [ "$falhas" -gt 0 ]; then
  echo "STATUS_RASPAGEM: FALHOU ($falhas)"
  exit 7
fi
echo "STATUS_RASPAGEM: OK"
exit 0

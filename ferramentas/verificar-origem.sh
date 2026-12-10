#!/usr/bin/env bash
# Verifica a origem e a versão do kit antes da instalação. Somente leitura.
#
# Clone:  verificar-origem.sh --repo DIR [--esperado SHA_OU_TAG]
# ZIP:    verificar-origem.sh --zip ARQUIVO.zip [--sha256 HASH] [--esperado SHA]
#
# Nunca imprime credenciais: se a URL de origin tiver usuário/token embutido,
# o script recusa e mostra só o host. Códigos: 0 ok, 1 divergência de versão,
# 2 uso incorreto, 3 credencial na URL, 4 falha de leitura.
set -uo pipefail

ORIGEM_OFICIAL="https://github.com/pedrommone/grok-bot-orchestrator.git"
REPO=""; ZIP=""; ESPERADO=""; SHA256=""
valor() {
  if [ "$2" -lt 2 ] || [ -z "$3" ] || [ "${3#--}" != "$3" ]; then
    echo "Opção $1 exige um valor" >&2; exit 2
  fi
}

while [ $# -gt 0 ]; do
  case "$1" in
    --repo) valor "$1" $# "${2-}"; REPO="$2"; shift 2 ;;
    --zip) valor "$1" $# "${2-}"; ZIP="$2"; shift 2 ;;
    --esperado) valor "$1" $# "${2-}"; ESPERADO="$2"; shift 2 ;;
    --sha256) valor "$1" $# "${2-}"; SHA256="$2"; shift 2 ;;
    -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Opção desconhecida: $1" >&2; exit 2 ;;
  esac
done

normaliza() {
  local u="${1%.git}"
  u="${u%/}"
  case "$u" in git@github.com:*) u="https://github.com/${u#git@github.com:}" ;; esac
  printf '%s' "$u" | tr 'A-Z' 'a-z'
}

if [ -n "$REPO" ]; then
  git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1 || { echo "RESULTADO: FALHA_LEITURA (não é um clone Git: $REPO)"; exit 4; }
  url="$(git -C "$REPO" remote get-url origin 2>/dev/null)" || { echo "RESULTADO: FALHA_LEITURA (sem remote origin)"; exit 4; }
  if printf '%s' "$url" | grep -Eq '^[a-zA-Z][a-zA-Z0-9+.-]*://[^/]*@|ghp_|gho_|ghs_|github_pat_|glpat-'; then
    host="$(printf '%s' "$url" | sed -E 's#^[a-zA-Z][a-zA-Z0-9+.-]*://[^/]*@([^/]+).*#\1#')"
    echo "RESULTADO: CREDENCIAL_NA_URL (host: $host). Rode: git -C \"$REPO\" remote set-url origin $ORIGEM_OFICIAL"
    exit 3
  fi
  sha="$(git -C "$REPO" rev-parse HEAD)"
  echo "Origin: $url"
  if [ "$(normaliza "$url")" = "$(normaliza "$ORIGEM_OFICIAL")" ]; then
    echo "Origin oficial: sim"
  else
    echo "Origin oficial: NAO (fork ou espelho: confirme com quem entregou o kit)"
  fi
  echo "SHA: $sha"
  echo "Versão (VERSION): $(head -n 1 "$REPO/VERSION" 2>/dev/null || echo ausente)"
  tags="$(git -C "$REPO" tag --points-at HEAD 2>/dev/null | tr '\n' ' ')"
  echo "Tags neste SHA: ${tags:-nenhuma}"
  if [ -n "$(git -C "$REPO" status --porcelain 2>/dev/null)" ]; then
    echo "Árvore de trabalho: com alterações locais (registre-as antes de atualizar)"
  else
    echo "Árvore de trabalho: limpa"
  fi
  if [ -n "$ESPERADO" ]; then
    alvo="$(git -C "$REPO" rev-parse --verify --quiet "${ESPERADO}^{commit}" 2>/dev/null || true)"
    if [ -n "$alvo" ] && [ "$alvo" = "$sha" ]; then
      echo "RESULTADO: OK (HEAD corresponde a $ESPERADO)"; exit 0
    fi
    echo "RESULTADO: DIVERGENTE (HEAD $sha não corresponde a $ESPERADO)"; exit 1
  fi
  echo "RESULTADO: OK (sem versão esperada informada; registre o SHA acima como versão conhecida)"
  exit 0
fi

if [ -n "$ZIP" ]; then
  [ -f "$ZIP" ] || { echo "RESULTADO: FALHA_LEITURA (ZIP ausente: $ZIP)"; exit 4; }
  # O ZIP gerado pelo GitHub por commit (ou por "git archive") traz o SHA do commit no comentário do arquivo.
  info="$(python3 -I - "$ZIP" <<'PY'
import hashlib, sys, zipfile
caminho = sys.argv[1]
h = hashlib.sha256()
with open(caminho, "rb") as f:
    for bloco in iter(lambda: f.read(1 << 20), b""):
        h.update(bloco)
try:
    with zipfile.ZipFile(caminho) as z:
        comentario = z.comment.decode("utf-8", "replace").strip()
        nomes = z.namelist()
except zipfile.BadZipFile:
    print("ERRO zip inválido"); sys.exit(0)
inseguro = [n for n in nomes if n.startswith("/") or ".." in n.split("/")]
print("SHA256", h.hexdigest())
print("COMMIT", comentario or "-")
print("INSEGURO", len(inseguro))
PY
)"
  case "$info" in ERRO*) echo "RESULTADO: FALHA_LEITURA (ZIP inválido)"; exit 4 ;; esac
  hash="$(printf '%s\n' "$info" | awk '/^SHA256/{print $2}')"
  commit="$(printf '%s\n' "$info" | awk '/^COMMIT/{print $2}')"
  inseguro="$(printf '%s\n' "$info" | awk '/^INSEGURO/{print $2}')"
  echo "SHA-256 do ZIP: $hash"
  echo "Commit no comentário do ZIP: $commit"
  [ "$inseguro" = "0" ] || { echo "RESULTADO: DIVERGENTE (ZIP com caminhos inseguros; não extraia)"; exit 1; }
  if [ -n "$SHA256" ] && [ "$SHA256" != "$hash" ]; then
    echo "RESULTADO: DIVERGENTE (SHA-256 diferente do informado)"; exit 1
  fi
  if [ -n "$ESPERADO" ]; then
    case "$commit" in
      "$ESPERADO"*) [ ${#ESPERADO} -ge 7 ] && { echo "RESULTADO: OK (ZIP corresponde ao commit $ESPERADO)"; exit 0; } ;;
    esac
    echo "RESULTADO: DIVERGENTE (commit do ZIP '$commit' não corresponde a $ESPERADO)"; exit 1
  fi
  echo "RESULTADO: OK (informe --esperado SHA para comparar com a versão conhecida)"
  exit 0
fi

echo "Informe --repo DIR ou --zip ARQUIVO" >&2
exit 2

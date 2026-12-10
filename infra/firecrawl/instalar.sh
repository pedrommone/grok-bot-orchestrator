#!/usr/bin/env bash
# Instalador repetível do Firecrawl LOCAL (self-host) + SearXNG restrito ao Google.
# macOS e Linux, Bash 3.2+, Docker Compose >= 2.24.4. Não usa sudo, não usa
# token do GitHub, não sobrescreve instalação que não pertença ao kit e publica
# portas só em 127.0.0.1.
#
# Modos:
#   instalar.sh --verificar   (padrão) pré-checagens, clone esparso da tag,
#                             verificação do contrato upstream, config gerada e
#                             "docker compose config". Não baixa nem constrói imagens.
#   instalar.sh --subir       tudo acima + checkout completo, checagem de disco,
#                             "docker compose up --build -d", prontidão e smoke test.
#   instalar.sh --parar       "docker compose down" do projeto do kit.
#
# Opções: --dir DIR  --tag TAG  --commit-esperado SHA  --porta N  --porta-searxng N
#         --min-livre-gb N (padrão 20)
#
# Códigos: 0 ok · 2 uso · 3 bloqueio de ambiente (Docker/Compose/disco/permissão)
#          4 propriedade (diretório, porta ou projeto alheio) · 5 upstream divergente
#          6 smoke test falhou
set -uo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
MODO="verificar"
DIR="${XDG_DATA_HOME:-$HOME/.local/share}/grok-kit/firecrawl"
TAG="v2.11.162"
COMMIT_ESPERADO=""
PORTA="3002"
PORTA_SEARXNG="8088"
MIN_LIVRE_GB="20"
UPSTREAM="https://github.com/firecrawl/firecrawl.git"
MARCADOR=".grok-kit-firecrawl"
TDOCKER="${KIT_DOCKER_TIMEOUT:-20}"   # timeout (s) das sondagens do Docker

# Tags verificadas pelo kit: tag -> commit (git/refs/tags + git/tags na API do GitHub).
commit_conhecido() {
  case "$1" in
    v2.11.162) echo "7666c1f9ae8720a6bba271e0f60b6a217f8a5210" ;;
    *) echo "" ;;
  esac
}

valor() {
  if [ "$2" -lt 2 ] || [ -z "$3" ] || [ "${3#--}" != "$3" ]; then
    echo "Opção $1 exige um valor" >&2; exit 2
  fi
}

while [ $# -gt 0 ]; do
  case "$1" in
    --verificar) MODO="verificar"; shift ;;
    --subir) MODO="subir"; shift ;;
    --parar) MODO="parar"; shift ;;
    --dir) valor "$1" $# "${2-}"; DIR="$2"; shift 2 ;;
    --tag) valor "$1" $# "${2-}"; TAG="$2"; shift 2 ;;
    --commit-esperado) valor "$1" $# "${2-}"; COMMIT_ESPERADO="$2"; shift 2 ;;
    --porta) valor "$1" $# "${2-}"; PORTA="$2"; shift 2 ;;
    --porta-searxng) valor "$1" $# "${2-}"; PORTA_SEARXNG="$2"; shift 2 ;;
    --min-livre-gb) valor "$1" $# "${2-}"; MIN_LIVRE_GB="$2"; shift 2 ;;
    -h|--help) sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Opção desconhecida: $1" >&2; exit 2 ;;
  esac
done

log() { printf '[firecrawl-kit] %s\n' "$*"; }
bloqueio() { log "BLOQUEIO: $*"; registrar "BLOQUEIO: $*"; exit 3; }
propriedade() { log "RECUSADO (propriedade): $*"; registrar "RECUSADO: $*"; exit 4; }
divergente() { log "UPSTREAM DIVERGENTE: $*"; registrar "UPSTREAM DIVERGENTE: $*"; exit 5; }
registrar() {
  if [ -f "$DIR/$MARCADOR" ]; then
    printf '%s %s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$MODO" "$*" >> "$DIR/relatorio.txt"
  fi
}

com_timeout() {
  local seg="$1"; shift
  if command -v timeout >/dev/null 2>&1; then timeout "$seg" "$@"
  elif command -v gtimeout >/dev/null 2>&1; then gtimeout "$seg" "$@"
  else perl -e 'alarm shift; exec @ARGV' "$seg" "$@"
  fi
}

case "$PORTA$PORTA_SEARXNG$MIN_LIVRE_GB" in *[!0-9]*) echo "Portas e --min-livre-gb devem ser numéricos" >&2; exit 2 ;; esac
[ -n "$COMMIT_ESPERADO" ] || COMMIT_ESPERADO="$(commit_conhecido "$TAG")"
[ -n "$COMMIT_ESPERADO" ] || { echo "Tag $TAG não verificada pelo kit: informe --commit-esperado SHA após conferir docker-compose.yaml e apps/api/src/search da tag." >&2; exit 2; }

# ---- pré-checagens -----------------------------------------------------------
for bin in git curl python3 docker; do
  command -v "$bin" >/dev/null 2>&1 || bloqueio "comando '$bin' ausente. Instale manualmente; o kit não usa sudo nem instala pacotes do sistema."
done

saida_docker="$(com_timeout "$TDOCKER" docker info --format '{{.ServerVersion}}' 2>&1)"
rc=$?
if [ $rc -ne 0 ]; then
  case "$saida_docker" in
    *ermission*denied*) bloqueio "sem permissão no socket do Docker. Um administrador deve conceder acesso (o kit não usa sudo)." ;;
    *) [ $rc -eq 124 ] || [ $rc -eq 142 ] && bloqueio "daemon do Docker não respondeu em ${TDOCKER}s" ; bloqueio "Docker indisponível: $(printf '%s' "$saida_docker" | head -n 1)" ;;
  esac
fi
vcompose="$(com_timeout "$TDOCKER" docker compose version --short 2>/dev/null | sed 's/^v//')"
[ -n "$vcompose" ] || bloqueio "Docker Compose v2 (docker compose) ausente"
python3 -I -c 'import sys
v=[int("".join(c for c in p if c.isdigit()) or 0) for p in sys.argv[1].split(".")[:3]]
sys.exit(0 if v >= [2,24,4] else 1)' "$vcompose" || bloqueio "Docker Compose $vcompose < 2.24.4 (necessário para '!override' de portas)"
log "Docker $saida_docker, Compose $vcompose"

# ---- propriedade ---------------------------------------------------------------
# O nome do projeto Compose deriva do caminho absoluto do --dir, então duas
# instalações em diretórios diferentes nunca compartilham projeto. Mesmo assim,
# antes de qualquer ação, as etiquetas working_dir dos contêineres do projeto
# precisam apontar para ESTE diretório.
DIR="$(python3 -I -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$DIR")" || exit 2
PROJETO="grok-kit-fc-$(printf '%s' "$DIR" | python3 -I -c 'import hashlib,sys; print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest()[:12])')"
if [ -e "$DIR" ] && [ ! -f "$DIR/$MARCADOR" ]; then
  if [ -n "$(ls -A "$DIR" 2>/dev/null)" ]; then
    propriedade "$DIR existe e não foi criado pelo kit (sem $MARCADOR). Escolha outro --dir; nada foi alterado."
  fi
fi
dirs_projeto="$(com_timeout "$TDOCKER" docker ps -a --filter "label=com.docker.compose.project=$PROJETO" \
  --format '{{.Label "com.docker.compose.project.working_dir"}}' 2>/dev/null | sort -u)"
if [ -n "$dirs_projeto" ]; then
  [ -f "$DIR/$MARCADOR" ] || propriedade "há contêineres do projeto '$PROJETO' mas $DIR não tem o marcador do kit. Não vou mexer neles."
  printf '%s\n' "$dirs_projeto" | grep -Fxv "$DIR/src" | grep -q . \
    && propriedade "o projeto '$PROJETO' tem contêineres de outro diretório ($(printf '%s' "$dirs_projeto" | tr '\n' ' ')). Não vou mexer neles."
fi
log "Projeto Compose: $PROJETO (diretório $DIR)"

dc() {
  local seg="$1"; shift
  com_timeout "$seg" docker compose -p "$PROJETO" --project-directory "$DIR/src" \
    -f "$DIR/src/docker-compose.yaml" -f "$DIR/compose.kit.yaml" --env-file "$DIR/kit.env" "$@"
}

if [ "$MODO" = "parar" ]; then
  [ -f "$DIR/$MARCADOR" ] || propriedade "$DIR não contém instalação do kit"
  dc 300 down && { registrar "parado"; log "Projeto $PROJETO parado."; exit 0; }
  bloqueio "docker compose down falhou"
fi

mkdir -p "$DIR" && chmod 700 "$DIR"
if [ ! -f "$DIR/$MARCADOR" ]; then
  printf 'tag=%s\ncommit=%s\nprojeto=%s\ncriado_em=%s\n' "$TAG" "$COMMIT_ESPERADO" "$PROJETO" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$DIR/$MARCADOR"
fi

# ---- código-fonte fixado -------------------------------------------------------
git_seguro() { GIT_TERMINAL_PROMPT=0 git -c credential.helper= "$@"; }
if [ ! -d "$DIR/src/.git" ]; then
  log "Clonando $UPSTREAM na tag $TAG (sem credenciais, esparso)..."
  com_timeout 600 env GIT_TERMINAL_PROMPT=0 git -c credential.helper= -c advice.detachedHead=false clone --quiet --depth 1 --branch "$TAG" \
    --filter=blob:none --sparse "$UPSTREAM" "$DIR/src" || bloqueio "falha ao clonar $UPSTREAM@$TAG (rede ou tag inexistente)"
  git_seguro -C "$DIR/src" sparse-checkout set --no-cone /docker-compose.yaml /apps/api/src/search/v2/ \
    /apps/api/Dockerfile /apps/playwright-service-ts/Dockerfile /apps/nuq-postgres/Dockerfile >/dev/null 2>&1 \
    || bloqueio "falha no sparse-checkout"
fi
atual="$(git -C "$DIR/src" rev-parse HEAD 2>/dev/null)"
[ "$atual" = "$COMMIT_ESPERADO" ] || divergente "checkout em $atual, esperado $COMMIT_ESPERADO ($TAG). Nada foi trocado automaticamente."
log "Fonte fixada: $TAG = $atual"

# ---- contrato upstream (compose e fonte do search) ----------------------------
COMPOSE="$DIR/src/docker-compose.yaml"
BUSCA="$DIR/src/apps/api/src/search/v2/index.ts"
SEARX="$DIR/src/apps/api/src/search/v2/searxng.ts"
for f in "$COMPOSE" "$BUSCA" "$SEARX"; do [ -f "$f" ] || divergente "arquivo esperado ausente: ${f#"$DIR"/src/}"; done
grep -Fq '"${PORT:-3002}:${INTERNAL_PORT:-3002}"' "$COMPOSE" || divergente "mapeamento de porta da API mudou; revise compose.kit.yaml"
grep -Fq 'SEARXNG_ENDPOINT: ${SEARXNG_ENDPOINT}' "$COMPOSE" || divergente "compose não repassa SEARXNG_ENDPOINT"
grep -Fq 'SEARXNG_ENGINES: ${SEARXNG_ENGINES}' "$COMPOSE" || divergente "compose não repassa SEARXNG_ENGINES"
grep -Fq 'config.SEARXNG_ENDPOINT' "$BUSCA" || divergente "search/v2 não usa SEARXNG_ENDPOINT"
if grep -Fq 'ddgSearch' "$BUSCA"; then
  FALLBACK="presente"
  log "Verificado: /v2/search cai para DuckDuckGo quando o SearXNG não devolve resultados web."
  log "Por isso o kit NÃO usa /v2/search como prova de Google: usa SearXNG JSON verificado + /v2/scrape."
else
  FALLBACK="ausente"
fi
grep -Eq 'engines?:[[:space:]]*a\.engine' "$SEARX" && SEARX_ENGINE="repassado" || SEARX_ENGINE="descartado"
log "searxng.ts: campo engine $SEARX_ENGINE na resposta do Firecrawl."

# ---- configuração gerada -------------------------------------------------------
aleatorio() { python3 -I -c 'import secrets; print(secrets.token_urlsafe(32))'; }
mkdir -p "$DIR/searxng" && chmod 755 "$DIR/searxng"
cp "$AQUI/searxng/settings.yml.modelo" "$DIR/searxng/settings.yml" && chmod 644 "$DIR/searxng/settings.yml"
cp "$AQUI/compose.kit.yaml" "$DIR/compose.kit.yaml"
if [ ! -f "$DIR/kit.env" ]; then
  ( umask 077
    cat > "$DIR/kit.env" <<EOF
USE_DB_AUTHENTICATION=false
POSTGRES_USER=postgres
POSTGRES_PASSWORD=$(aleatorio)
POSTGRES_DB=postgres
SEARXNG_ENDPOINT=http://searxng:8080
SEARXNG_ENGINES=google
SEARXNG_CATEGORIES=general
KIT_FIRECRAWL_PORT=$PORTA
KIT_SEARXNG_PORT=$PORTA_SEARXNG
KIT_SEARXNG_DIR=$DIR/searxng
KIT_SEARXNG_SECRET=$(aleatorio)
EOF
  )
  log "kit.env criado com senhas aleatórias (permissão 600)."
else
  log "kit.env existente preservado."
fi
chmod 600 "$DIR/kit.env"
PORTA="$(grep -E '^KIT_FIRECRAWL_PORT=' "$DIR/kit.env" | cut -d= -f2)"
PORTA_SEARXNG="$(grep -E '^KIT_SEARXNG_PORT=' "$DIR/kit.env" | cut -d= -f2)"

# ---- docker compose config + verificação da exposição -------------------------
renderizado="$(dc 60 config --format json 2>"$DIR/compose-config.err")" || {
  bloqueio "docker compose config falhou: $(head -n 3 "$DIR/compose-config.err")"
}
printf '%s' "$renderizado" | python3 -I -c '
import json, sys
c = json.load(sys.stdin)
erros = []
for nome, s in c.get("services", {}).items():
    for p in s.get("ports", []) or []:
        if p.get("host_ip") != "127.0.0.1":
            erros.append("%s publica %s em %s" % (nome, p.get("published"), p.get("host_ip") or "todas as interfaces"))
api = c["services"]["api"]["environment"]
if api.get("SEARXNG_ENDPOINT") != "http://searxng:8080": erros.append("SEARXNG_ENDPOINT inesperado")
if api.get("SEARXNG_ENGINES") != "google": erros.append("SEARXNG_ENGINES diferente de google")
if str(api.get("USE_DB_AUTHENTICATION")).lower() != "false": erros.append("USE_DB_AUTHENTICATION inesperado")
if "searxng" not in c["services"]: erros.append("serviço searxng ausente")
publicados = sorted("%s:%s" % (n, p.get("published")) for n, s in c["services"].items() for p in (s.get("ports") or []))
print("Portas publicadas (todas em 127.0.0.1): " + ", ".join(publicados))
if erros:
    print("ERROS: " + "; ".join(erros)); sys.exit(1)
' || divergente "configuração renderizada expõe porta fora de 127.0.0.1 ou não aponta para SearXNG/google"
rm -f "$DIR/compose-config.err"
registrar "verificado tag=$TAG commit=$atual compose=$vcompose fallback_ddg=$FALLBACK"
log "docker compose config: OK (nenhuma imagem baixada ou construída)."

if [ "$MODO" = "verificar" ]; then
  log "RESULTADO: VERIFICADO. Para subir no ambiente aprovado: $0 --subir --dir \"$DIR\""
  exit 0
fi

# ---- subir ---------------------------------------------------------------------
raiz_docker="$(com_timeout "$TDOCKER" docker info --format '{{.DockerRootDir}}' 2>/dev/null)"
livre_kb="$(df -Pk "$raiz_docker" 2>/dev/null | awk 'NR==2{print $4}')"
[ -n "$livre_kb" ] || livre_kb="$(df -Pk "$DIR" | awk 'NR==2{print $4}')"
livre_gb=$(( livre_kb / 1024 / 1024 ))
[ "$livre_gb" -ge "$MIN_LIVRE_GB" ] || bloqueio "só ${livre_gb} GiB livres para o Docker; mínimo configurado ${MIN_LIVRE_GB} GiB (build de API, Playwright e Postgres)."

porta_ocupada() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
rodando="$(com_timeout "$TDOCKER" docker ps --filter "label=com.docker.compose.project=$PROJETO" --format '{{.Names}}' 2>/dev/null | head -n 1)"
if [ -z "$rodando" ]; then
  porta_ocupada "$PORTA" && propriedade "127.0.0.1:$PORTA já está em uso por outro processo"
  porta_ocupada "$PORTA_SEARXNG" && propriedade "127.0.0.1:$PORTA_SEARXNG já está em uso por outro processo"
fi

git_seguro -C "$DIR/src" sparse-checkout disable >/dev/null 2>&1 || bloqueio "falha ao completar o checkout da tag"
[ "$(git -C "$DIR/src" rev-parse HEAD)" = "$COMMIT_ESPERADO" ] || divergente "checkout mudou após sparse-checkout disable"

log "Construindo e subindo (pode levar dezenas de minutos)..."
dc 3600 up --build -d || bloqueio "docker compose up falhou. Veja: docker compose -p $PROJETO logs --tail=200"

log "Aguardando prontidão em 127.0.0.1:$PORTA..."
pronto=""
for _ in $(seq 1 60); do
  if curl -fsS -m 5 "http://127.0.0.1:$PORTA/health/readiness" 2>/dev/null | grep -q '"ok"'; then pronto=1; break; fi
  sleep 5
done
[ -n "$pronto" ] || bloqueio "API não ficou pronta em 5 min. Veja: docker compose -p $PROJETO ps --all"

if "$AQUI/smoke.sh" --firecrawl "http://127.0.0.1:$PORTA" --searxng "http://127.0.0.1:$PORTA_SEARXNG"; then
  registrar "subido e smoke OK"
  log "RESULTADO: OPERACIONAL"
  exit 0
fi
registrar "smoke FALHOU"
log "RESULTADO: SMOKE FALHOU (stack de pé, mas não declare sucesso)."
exit 6

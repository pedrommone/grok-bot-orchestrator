#!/usr/bin/env bash
# Integração real e barata: clone esparso da tag v2.11.162 do Firecrawl (rede) e
# "docker compose config" (Docker real). Não baixa nem constrói imagens e não sobe nada.
# Também confirma que o compose upstream, sozinho, publicaria a API em todas as interfaces.
set -uo pipefail
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

if ! command -v docker >/dev/null 2>&1; then
  echo "PULADO: docker ausente neste host"; exit 0
fi

s="$(bash "$RAIZ/infra/firecrawl/instalar.sh" --verificar --dir "$T/fc" 2>&1)"; c=$?
printf '%s\n' "$s" | sed 's/^/   /'
[ $c -eq 0 ] || { echo "instalar.sh --verificar falhou ($c)"; exit 1; }
printf '%s' "$s" | grep -q "v2.11.162 = 7666c1f9ae8720a6bba271e0f60b6a217f8a5210" || { echo "commit da tag não confirmado"; exit 1; }
printf '%s' "$s" | grep -q "Portas publicadas (todas em 127.0.0.1): api:3002, searxng:8088" || { echo "portas inesperadas"; exit 1; }
printf '%s' "$s" | grep -q "cai para DuckDuckGo" || { echo "fallback DuckDuckGo não detectado na fonte"; exit 1; }

upstream="$(timeout 60 docker compose --project-directory "$T/fc/src" -f "$T/fc/src/docker-compose.yaml" \
  --env-file "$T/fc/kit.env" config --format json 2>/dev/null)" || { echo "compose config upstream falhou"; exit 1; }
printf '%s' "$upstream" | python3 -I -c '
import json, sys
c = json.load(sys.stdin)
p = c["services"]["api"]["ports"][0]
sys.exit(0 if not p.get("host_ip") else 1)' \
  && echo "   confirmado: sem o override do kit, a API seria publicada em todas as interfaces" \
  || { echo "upstream mudou: a API já não é publicada em todas as interfaces; revise compose.kit.yaml"; exit 1; }
echo "integracao_firecrawl: OK (sem imagens baixadas)"

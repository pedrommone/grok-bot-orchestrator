#!/usr/bin/env bash
# Cenários do Firecrawl local sem rede e sem imagens: instalador com Docker/curl
# simulados (registram cada chamada), busca Google com respostas SearXNG salvas e
# smoke test. Nada aqui prova que a stack real sobe; isso é o --subir no ambiente aprovado.
set -uo pipefail
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
INST="$RAIZ/infra/firecrawl/instalar.sh"
BUSCA="$RAIZ/infra/firecrawl/busca-google.sh"
SMOKE="$RAIZ/infra/firecrawl/smoke.sh"
FX="$RAIZ/tests/fixtures"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export GIT_AUTHOR_NAME=teste GIT_AUTHOR_EMAIL=teste@exemplo.invalid GIT_COMMITTER_NAME=teste GIT_COMMITTER_EMAIL=teste@exemplo.invalid
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
t5() { # timeout portável (Linux: timeout; macOS: gtimeout ou perl)
  if command -v timeout >/dev/null 2>&1; then timeout 5 "$@"
  elif command -v gtimeout >/dev/null 2>&1; then gtimeout 5 "$@"
  else perl -e 'alarm 5; exec @ARGV' "$@"; fi
}
falhas=0; total=0
ok() { total=$((total+1)); }
erro() { total=$((total+1)); falhas=$((falhas+1)); echo "FALHOU: $*"; }
espera() { if [ "$2" = "$3" ] && printf '%s' "$4" | grep -Eq -- "$5"; then ok; else erro "$1 (código $3, esperado $2): $(printf '%s' "$4" | tail -n 3 | tr '\n' ' ')"; fi; }

# ---- binários simulados ----------------------------------------------------------
mkdir -p "$T/bin" "$T/ps"
cat > "$T/bin/docker" <<'EOF'
#!/usr/bin/env bash
printf 'docker %s\n' "$*" >> "$FAKE_LOG"
case "${FAKE_DOCKER:-}" in
  perm) echo "permission denied while trying to connect to the Docker daemon socket" >&2; exit 1 ;;
  trava) sleep 30; exit 0 ;;
esac
if [ "$1" = info ]; then
  case "$*" in *DockerRootDir*) echo "$FAKE_ROOT" ;; *) echo "29.0.0" ;; esac; exit 0
fi
if [ "$1" = ps ]; then
  proj="$(printf '%s\n' "$@" | sed -n 's/^label=com.docker.compose.project=//p')"
  [ -f "$FAKE_PS/$proj" ] && cat "$FAKE_PS/$proj"; exit 0
fi
if [ "$1" = compose ]; then
  case "$*" in *"version --short"*) echo "${FAKE_COMPOSE_VERSION:-2.30.0}"; exit 0 ;; esac
  case " $* " in *" config --format json "*) cat "$FAKE_CONFIG"; exit 0 ;; esac
  exit 0
fi
exit 0
EOF
cat > "$T/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf 'curl %s\n' "$*" >> "$FAKE_LOG"
out=""; url=""; wfmt=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    -w) wfmt="$2"; shift 2 ;;
    -d|--data-urlencode|-H|-X|-m) shift 2 ;;
    http*) url="$1"; shift ;;
    *) shift ;;
  esac
done
emit() { if [ -n "$out" ]; then printf '%s' "$1" > "$out"; else printf '%s' "$1"; fi; }
case "$url" in
  */health/readiness) emit '{"status":"ok"}' ;;
  */v2/scrape)
    [ "${FAKE_SCRAPE:-}" = falha ] && { emit '{"success":false,"error":"timeout"}'; exit 0; }
    emit '{"success":true,"data":{"markdown":"# Example Domain\nThis domain is for use in illustrative examples.","metadata":{"statusCode":200}}}' ;;
  */search) emit "$(cat "$FAKE_SEARX")"; [ -n "$wfmt" ] && printf '%s' "${FAKE_HTTP:-200}" ;;
  *) exit 7 ;;
esac
EOF
cat > "$T/bin/sudo" <<'EOF'
#!/usr/bin/env bash
echo "sudo $*" >> "$FAKE_SUDO_LOG"; exit 1
EOF
chmod +x "$T/bin/"*
export FAKE_LOG="$T/chamadas.log" FAKE_SUDO_LOG="$T/sudo.log" FAKE_ROOT="$T" FAKE_PS="$T/ps"
export PATH="$T/bin:$PATH"

cat > "$T/config-ok.json" <<'EOF'
{"services": {
  "api": {"ports": [{"host_ip": "127.0.0.1", "published": "39821", "target": 3002}],
          "environment": {"SEARXNG_ENDPOINT": "http://searxng:8080", "SEARXNG_ENGINES": "google", "USE_DB_AUTHENTICATION": "false"}},
  "searxng": {"ports": [{"host_ip": "127.0.0.1", "published": "39822", "target": 8080}]},
  "redis": {}}}
EOF
python3 -I -c 'import json,sys; c=json.load(open(sys.argv[1])); del c["services"]["api"]["ports"][0]["host_ip"]; json.dump(c,open(sys.argv[2],"w"))' "$T/config-ok.json" "$T/config-exposto.json"
export FAKE_CONFIG="$T/config-ok.json"

# fonte "upstream" simulada: repositório local com os marcadores do contrato
git init -q -b main "$T/upstream"
cp -R "$FX/firecrawl-upstream/." "$T/upstream/"
git -C "$T/upstream" add -A && git -C "$T/upstream" commit -q -m fixture
SHA_FX="$(git -C "$T/upstream" rev-parse HEAD)"
prepara() { # prepara DIR [fonte] -> diretório do kit com marcador e src já clonado
  mkdir -p "$1"; touch "$1/.grok-kit-firecrawl"; git clone -q "${2:-$T/upstream}" "$1/src"
}
inst() { "$INST" --tag fixture --commit-esperado "$SHA_FX" --porta 39821 --porta-searxng 39822 "$@" 2>&1; }

# ---- instalador: uso -----------------------------------------------------------------
for f in --dir --tag --commit-esperado --porta --porta-searxng --min-livre-gb; do
  s="$(t5 "$INST" "$f" 2>&1)"; c=$?
  espera "instalar $f sem valor" 2 $c "$s" "exige um valor"
done
s="$("$INST" --tag v9.9.9 --dir "$T/x" 2>&1)"; c=$?
espera "tag não verificada" 2 $c "$s" "não verificada pelo kit"

# ---- instalador: bloqueios de ambiente (sem sudo) --------------------------------------
mkdir -p "$T/semdocker"
for cmd in bash sh env git curl python3 dirname basename sed grep awk cut head tail tr sort ls mkdir chmod cp rm mv cat date df seq sleep timeout perl printf mktemp id; do
  p="$(command -v "$cmd" 2>/dev/null)" && [ -n "$p" ] && ln -sf "$p" "$T/semdocker/$cmd"
done
ln -sf "$T/bin/sudo" "$T/semdocker/sudo"
s="$(PATH="$T/semdocker" "$INST" --dir "$T/a1" 2>&1)"; c=$?
espera "docker ausente" 3 $c "$s" "comando 'docker' ausente"
s="$(FAKE_DOCKER=perm inst --dir "$T/a2")"; c=$?
espera "docker sem permissão" 3 $c "$s" "sem permissão no socket"
s="$(FAKE_DOCKER=trava KIT_DOCKER_TIMEOUT=2 inst --dir "$T/a3")"; c=$?
espera "docker travado (timeout)" 3 $c "$s" "não respondeu em 2s"
s="$(FAKE_COMPOSE_VERSION=2.20.0 inst --dir "$T/a4")"; c=$?
espera "compose antigo" 3 $c "$s" "2.24.4"
[ ! -e "$FAKE_SUDO_LOG" ] && ok || erro "o instalador chamou sudo: $(cat "$FAKE_SUDO_LOG")"
if grep -Ev '^\s*#' "$INST" | grep -Eq '(^|[;&|(]|\$\()\s*sudo\b'; then erro "instalar.sh contém invocação de sudo"; else ok; fi
for f in "$INST" "$BUSCA" "$SMOKE"; do
  grep -Eq 'GITHUB_TOKEN|GH_TOKEN|ghp_' "$f" && erro "$(basename "$f") referencia token do GitHub" || ok
done

# ---- instalador: propriedade ------------------------------------------------------------
mkdir -p "$T/alheio"; echo "não mexer" > "$T/alheio/dados.txt"
s="$(inst --dir "$T/alheio")"; c=$?
espera "diretório alheio" 4 $c "$s" "não foi criado pelo kit"
[ "$(cat "$T/alheio/dados.txt")" = "não mexer" ] && [ ! -e "$T/alheio/.grok-kit-firecrawl" ] && ok || erro "diretório alheio foi alterado"

# ---- instalador: verificar (config renderizada, segredos, marcador) ----------------------
prepara "$T/A"
: > "$FAKE_LOG"
s="$(inst --verificar --dir "$T/A")"; c=$?
espera "verificar OK" 0 $c "$s" "RESULTADO: VERIFICADO"
espera "verificar: só 127.0.0.1" 0 $c "$s" "todas em 127.0.0.1"
espera "verificar: fallback DuckDuckGo detectado" 0 $c "$s" "cai para DuckDuckGo"
espera "verificar: engine descartado detectado" 0 $c "$s" "campo engine descartado"
[ "$(stat -c %a "$T/A/kit.env" 2>/dev/null || stat -f %Lp "$T/A/kit.env")" = "600" ] && ok || erro "kit.env sem permissão 600"
[ "$(stat -c %a "$T/A" 2>/dev/null || stat -f %Lp "$T/A")" = "700" ] && ok || erro "diretório do kit sem permissão 700"
grep -q '^SEARXNG_ENGINES=google$' "$T/A/kit.env" && grep -q '^KIT_FIRECRAWL_PORT=39821$' "$T/A/kit.env" && ok || erro "kit.env incompleto"
grep -q 'postgres$' "$T/A/kit.env" && grep -Eq '^POSTGRES_PASSWORD=.{30,}$' "$T/A/kit.env" && ok || erro "senha do Postgres não gerada"
grep -q ' up ' "$FAKE_LOG" && erro "verificar não deveria subir nada" || ok
grep -Eq 'compose -p grok-kit-fc-[0-9a-f]{12} --project-directory .*/A/src -f .*/A/src/docker-compose.yaml -f .*/A/compose.kit.yaml --env-file .*/A/kit.env config --format json' "$FAKE_LOG" && ok || erro "chamada de compose config inesperada: $(grep config "$FAKE_LOG")"
senha="$(grep '^POSTGRES_PASSWORD=' "$T/A/kit.env")"
s="$(inst --verificar --dir "$T/A")"; c=$?
espera "verificar de novo (idempotente)" 0 $c "$s" "kit.env existente preservado"
[ "$(grep '^POSTGRES_PASSWORD=' "$T/A/kit.env")" = "$senha" ] && ok || erro "segunda execução trocou a senha"
printf '%s' "$s" | grep -q "${senha#POSTGRES_PASSWORD=}" && erro "senha impressa na saída" || ok

s="$(FAKE_CONFIG="$T/config-exposto.json" inst --verificar --dir "$T/A")"; c=$?
espera "config exposta em todas as interfaces" 5 $c "$s" "api publica 39821 em todas as interfaces"
s="$("$INST" --tag fixture --commit-esperado 0000000000000000000000000000000000000000 --dir "$T/A" 2>&1)"; c=$?
espera "commit divergente" 5 $c "$s" "esperado 0000000"

git clone -q "$T/upstream" "$T/upstream2"
sed -i.bak 's/"${PORT:-3002}:${INTERNAL_PORT:-3002}"/"3002:3002"/' "$T/upstream2/docker-compose.yaml" && rm -f "$T/upstream2/docker-compose.yaml.bak"
git -C "$T/upstream2" commit -q -am "contrato mudou"
prepara "$T/C" "$T/upstream2"
s="$("$INST" --tag fixture --commit-esperado "$(git -C "$T/upstream2" rev-parse HEAD)" --dir "$T/C" 2>&1)"; c=$?
espera "contrato upstream mudou" 5 $c "$s" "mapeamento de porta da API mudou"

# ---- instalador: subir (literal do comando) e disco ----------------------------------------
: > "$FAKE_LOG"
s="$(inst --subir --dir "$T/A" --min-livre-gb 999999)"; c=$?
espera "disco insuficiente" 3 $c "$s" "GiB livres"
grep -q ' up ' "$FAKE_LOG" && erro "subiu mesmo sem disco" || ok
: > "$FAKE_LOG"
export FAKE_SEARX="$FX/searxng/google-ok.json"
s="$(inst --subir --dir "$T/A" --min-livre-gb 0)"; c=$?
espera "subir + smoke (simulado)" 0 $c "$s" "RESULTADO: OPERACIONAL"
PROJ_A="$(sed -n 's/^projeto=//p' "$T/A/.grok-kit-firecrawl")"
[ -z "$PROJ_A" ] && PROJ_A="$(grep -o 'grok-kit-fc-[0-9a-f]\{12\}' "$FAKE_LOG" | head -n 1)"
grep -Fq "docker compose -p $PROJ_A --project-directory $T/A/src -f $T/A/src/docker-compose.yaml -f $T/A/compose.kit.yaml --env-file $T/A/kit.env up --build -d" "$FAKE_LOG" \
  && ok || erro "comando up literal não encontrado: $(grep ' up' "$FAKE_LOG")"
grep -q 'up--build' "$FAKE_LOG" && erro "comando 'up--build' malformado" || ok
grep -q 'readiness' "$FAKE_LOG" && grep -q '/v2/scrape' "$FAKE_LOG" && grep -q 'engines=google' "$FAKE_LOG" && ok || erro "smoke não exercitou readiness/scrape/busca"

# ---- instalador: --parar isola projetos por diretório ---------------------------------------
prepara "$T/B"
inst --verificar --dir "$T/B" >/dev/null
PROJ_B="$(grep -o 'grok-kit-fc-[0-9a-f]\{12\}' <(inst --verificar --dir "$T/B") | head -n 1)"
[ -n "$PROJ_A" ] && [ -n "$PROJ_B" ] && [ "$PROJ_A" != "$PROJ_B" ] && ok || erro "projetos A e B deveriam ter nomes diferentes ($PROJ_A / $PROJ_B)"
echo "$T/A/src" > "$T/ps/$PROJ_A"; echo "$T/B/src" > "$T/ps/$PROJ_B"
: > "$FAKE_LOG"
s="$(inst --parar --dir "$T/A")"; c=$?
espera "parar A" 0 $c "$s" "parado"
grep -q " -p $PROJ_A .* down" "$FAKE_LOG" && ok || erro "parar A não derrubou A"
grep -q " -p $PROJ_B " "$FAKE_LOG" && erro "parar A tocou no projeto B" || ok
echo "/outro/lugar/src" > "$T/ps/$PROJ_A"
: > "$FAKE_LOG"
s="$(inst --parar --dir "$T/A")"; c=$?
espera "projeto com working_dir alheio" 4 $c "$s" "outro diretório"
grep -q ' down' "$FAKE_LOG" && erro "derrubou projeto com working_dir alheio" || ok
rm -f "$T/ps/$PROJ_A"
mkdir -p "$T/D"
PROJ_D="grok-kit-fc-$(printf '%s' "$(python3 -I -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$T/D")" | python3 -I -c 'import hashlib,sys; print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest()[:12])')"
echo "$T/D/src" > "$T/ps/$PROJ_D"
s="$(inst --parar --dir "$T/D")"; c=$?
espera "contêineres sem marcador" 4 $c "$s" "não tem o marcador"

# ---- busca Google comprovada (respostas SearXNG salvas) -------------------------------------
b() { "$BUSCA" --resposta-searxng "$FX/searxng/$1" "consulta de teste"; }
s="$(b google-ok.json)"; c=$?;     espera "busca: Google comprovado" 0 $c "$s" "STATUS: PROVADO_GOOGLE"
espera "busca: evidência por resultado" 0 $c "$s" '"engines": \['
s="$(b captcha.json)"; c=$?;       espera "busca: CAPTCHA" 2 $c "$s" "STATUS: BLOQUEIO"
espera "busca: sem troca de motor" 2 $c "$s" "Não troque de motor"
s="$(b rate-limit.json)"; c=$?;    espera "busca: limite" 2 $c "$s" "STATUS: BLOQUEIO"
s="$(b timeout.json)"; c=$?;       espera "busca: engine sem resposta" 5 $c "$s" "STATUS: FALHA_LEITURA"
s="$(b vazio.json)"; c=$?;         espera "busca: sem resultados" 3 $c "$s" "STATUS: SEM_RESULTADOS"
s="$(b misto-ddg.json)"; c=$?;     espera "busca: resultado DuckDuckGo" 4 $c "$s" "STATUS: PROVENIENCIA_INVALIDA"
s="$(b multi-engine.json)"; c=$?;  espera "busca: resultado multi-engine" 4 $c "$s" "STATUS: PROVENIENCIA_INVALIDA"
s="$(b nao-json.txt)"; c=$?;       espera "busca: JSON desabilitado" 6 $c "$s" "STATUS: FALHA_CONFIG"
s="$("$BUSCA" --resposta-searxng "$FX/searxng/google-ok.json" --raspar --limite 2 "q")"; c=$?
espera "busca + raspagem" 0 $c "$s" "STATUS_RASPAGEM: OK"
s="$(FAKE_SCRAPE=falha "$BUSCA" --resposta-searxng "$FX/searxng/google-ok.json" --raspar "q")"; c=$?
espera "busca + raspagem falha" 7 $c "$s" "STATUS_RASPAGEM: FALHOU"
s="$(FAKE_SEARX="$FX/searxng/google-ok.json" "$BUSCA" "q")"; c=$?
espera "busca via HTTP simulado" 0 $c "$s" "STATUS: PROVADO_GOOGLE"
s="$(FAKE_SEARX="$FX/searxng/google-ok.json" FAKE_HTTP=403 "$BUSCA" "q")"; c=$?
espera "busca HTTP 403" 6 $c "$s" "STATUS: FALHA_CONFIG"
s="$(FAKE_SEARX="$FX/searxng/google-ok.json" FAKE_HTTP=429 "$BUSCA" "q")"; c=$?
espera "busca HTTP 429" 2 $c "$s" "STATUS: BLOQUEIO"
for f in --searxng --firecrawl --limite --idioma --resposta-searxng; do
  s="$(t5 "$BUSCA" "$f" 2>&1)"; c=$?
  espera "busca $f sem valor" 8 $c "$s" "exige um valor"
done

# ---- smoke ------------------------------------------------------------------------------------
s="$(FAKE_SEARX="$FX/searxng/google-ok.json" "$SMOKE")"; c=$?
espera "smoke simulado OK" 0 $c "$s" "SMOKE: OK"
s="$(FAKE_SEARX="$FX/searxng/captcha.json" "$SMOKE")"; c=$?
espera "smoke com CAPTCHA falha de verdade" 1 $c "$s" "SMOKE: FALHOU \(busca\)"
s="$(FAKE_SEARX="$FX/searxng/google-ok.json" FAKE_SCRAPE=falha "$SMOKE")"; c=$?
espera "smoke com scrape falho" 1 $c "$s" "SMOKE: FALHOU \(scrape\)"
for f in --firecrawl --searxng --consulta; do
  s="$(t5 "$SMOKE" "$f" 2>&1)"; c=$?
  espera "smoke $f sem valor" 2 $c "$s" "exige um valor"
done

echo "test_firecrawl: $((total - falhas))/$total OK"
[ "$falhas" -eq 0 ]

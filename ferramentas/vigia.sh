#!/usr/bin/env bash
# Vigia do Repositório: compara o SHA remoto do kit com o último check confiável.
# Somente leitura: faz "git ls-remote"/"git fetch" do ramo vigiado e nunca altera a
# árvore de trabalho, nunca escreve no GitHub e nunca instala atualização.
#
# Uso:
#   vigia.sh --repo DIR --estado ARQUIVO [--ramo main] [--remoto origin]
#   vigia.sh --url URL_HTTPS --espelho DIR --estado ARQUIVO [--instalado SHA] [--ramo main]
#   vigia.sh (--repo DIR | --url URL --espelho DIR) --estado ARQUIVO --aceitar-baseline SHA
# --url/--espelho mantém um espelho só de leitura (útil quando o kit veio por ZIP).
# O arquivo de estado fica amarrado a (URL normalizada, ramo); outro repo/ramo é recusado.
#
# Primeira linha da saída: "STATUS: <BASELINE_REGISTRADA|SEM_ALTERACOES|NOVIDADES|
# HISTORICO_DIVERGENTE|REMOTO_VAZIO|FALHA_LEITURA|FALHA_ESTADO>".
# Códigos: 0 baseline/sem alterações/novidades · 10 histórico divergente ·
# 11 remoto acessível mas vazio · 20 falha de leitura · 21 falha ao gravar estado ·
# 2 uso incorreto.
set -uo pipefail

REPO=""
ESTADO=""
RAMO="main"
REMOTO="origin"
ACEITAR=""
URL_ESPELHO=""
INSTALADO_ARG=""
TIMEOUT_REDE="${VIGIA_TIMEOUT_REDE:-90}"

uso() { sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; }
valor() {
  # valor "--flag" "$#" "${2-}": exige valor não vazio que não seja outra flag
  if [ "$2" -lt 2 ] || [ -z "$3" ] || [ "${3#--}" != "$3" ]; then
    echo "Opção $1 exige um valor" >&2; exit 2
  fi
}

while [ $# -gt 0 ]; do
  case "$1" in
    --repo) valor "$1" $# "${2-}"; REPO="$2"; shift 2 ;;
    --estado) valor "$1" $# "${2-}"; ESTADO="$2"; shift 2 ;;
    --ramo) valor "$1" $# "${2-}"; RAMO="$2"; shift 2 ;;
    --remoto) valor "$1" $# "${2-}"; REMOTO="$2"; shift 2 ;;
    --aceitar-baseline) valor "$1" $# "${2-}"; ACEITAR="$2"; shift 2 ;;
    --url) valor "$1" $# "${2-}"; URL_ESPELHO="$2"; shift 2 ;;
    --espelho) valor "$1" $# "${2-}"; REPO="$2"; shift 2 ;;
    --instalado) valor "$1" $# "${2-}"; INSTALADO_ARG="$2"; shift 2 ;;
    -h|--help) uso; exit 0 ;;
    *) echo "Opção desconhecida: $1" >&2; uso >&2; exit 2 ;;
  esac
done
[ -n "$REPO" ] && [ -n "$ESTADO" ] || { uso >&2; exit 2; }

agora() { date -u +%Y-%m-%dT%H:%M:%SZ; }

com_timeout() {
  local seg="$1"; shift
  if command -v timeout >/dev/null 2>&1; then timeout "$seg" "$@"
  elif command -v gtimeout >/dev/null 2>&1; then gtimeout "$seg" "$@"
  else perl -e 'alarm shift; exec @ARGV' "$seg" "$@"
  fi
}

url_tem_credencial() {
  printf '%s' "$1" | grep -Eq '^[a-zA-Z][a-zA-Z0-9+.-]*://[^/]*@' && return 0
  printf '%s' "$1" | grep -Eq '(ghp_|gho_|ghu_|ghs_|ghr_|github_pat_|glpat-)' && return 0
  return 1
}

normaliza_url() {
  local u="$1" host
  case "$u" in
    git@*:*) host="${u#git@}"; host="${host%%:*}"; u="https://${host}/${u#*:}" ;;
    ssh://git@*) u="https://${u#ssh://git@}" ;;
  esac
  u="${u%/}"; u="${u%.git}"
  printf '%s' "$u" | tr 'A-Z' 'a-z'
}

base_web() {
  local n
  n="$(normaliza_url "$1")"
  case "$n" in https://github.com/*) printf '%s' "$n" ;; *) printf '' ;; esac
}

# ---- estado (arquivo chave=valor, lido sem "source") -----------------------
ler_estado() {
  [ -f "$ESTADO" ] || return 0
  grep -E "^${1}=" "$ESTADO" | tail -n 1 | cut -d= -f2-
}

gravar_estado() {
  # Escrita atômica: arquivo temporário no mesmo diretório (mktemp => 600),
  # verificado antes de usar e removido em qualquer falha. Retorna 1 se falhar.
  local dir tmp chaves
  [ -d "$ESTADO" ] && return 1
  dir="$(dirname "$ESTADO")"
  mkdir -p "$dir" 2>/dev/null || return 1
  tmp="$(mktemp "$dir/.vigia-estado.XXXXXX" 2>/dev/null)" || return 1
  [ -n "$tmp" ] && [ -f "$tmp" ] || return 1
  chaves="$(printf '%s\n' "$@" | cut -d= -f1 | tr '\n' ' ')"
  if ! (
    if [ -f "$ESTADO" ]; then
      awk -v chaves="$chaves" 'BEGIN{n=split(chaves,a," "); for(i=1;i<=n;i++) k[a[i]]=1}
        { i=index($0,"="); c=(i>0)?substr($0,1,i-1):$0; if(!(c in k)) print }' "$ESTADO" || exit 1
    fi
    printf '%s\n' "$@"
  ) > "$tmp"; then
    rm -f "$tmp"; return 1
  fi
  mv -f "$tmp" "$ESTADO" 2>/dev/null || { rm -f "$tmp"; return 1; }
}

falha_estado() {
  echo "STATUS: FALHA_ESTADO"
  echo "Motivo: não foi possível gravar o estado em $ESTADO ($1)."
  echo "Nada foi registrado: a baseline anterior continua valendo e este resultado NÃO deve ser tratado como check confiável."
  exit 21
}

ID_REPO=""
falha() {
  # FALHA_LEITURA: baseline intocada; alerta deduplicado por motivo
  local motivo="$1" chave anterior n repetido="nao" gravou="sim"
  chave="falha:${motivo}"
  anterior="$(ler_estado ultimo_alerta_chave)"
  n="$(ler_estado falhas_consecutivas)"; case "$n" in ''|*[!0-9]*) n=0 ;; esac
  n=$(( n + 1 ))
  [ "$anterior" = "$chave" ] && repetido="sim"
  if [ "${2:-}" != "sem_estado" ]; then
    gravar_estado ${ID_REPO:+"repo_id=$ID_REPO"} "falhas_consecutivas=$n" "ultimo_alerta_chave=$chave" \
      "ultima_execucao=$(agora)" "ultimo_status=FALHA_LEITURA" || gravou="nao"
  else
    gravou="nao"
  fi
  echo "STATUS: FALHA_LEITURA"
  echo "Motivo: $motivo"
  echo "Falhas consecutivas: $n"
  echo "Alerta repetido: $repetido"
  echo "Baseline mantida: $(ler_estado baseline_sha)"
  [ "$gravou" = "sim" ] || echo "Estado: não atualizado"
  echo "Ação: não houve leitura confiável; nada foi comparado. Não trate como 'sem alterações'."
  exit 20
}

if [ -e "$ESTADO" ] && { [ ! -f "$ESTADO" ] || [ ! -r "$ESTADO" ]; }; then
  falha_estado "arquivo de estado ilegível ou não é arquivo regular"
fi

# ---- origem --------------------------------------------------------------------
if [ -n "$URL_ESPELHO" ]; then
  url_tem_credencial "$URL_ESPELHO" && falha "a URL informada contém credencial embutida; use a URL HTTPS pública sem token" sem_estado
  if [ ! -d "$REPO" ]; then
    mkdir -p "$(dirname "$REPO")" 2>/dev/null && git init --quiet --bare "$REPO" 2>/dev/null \
      && git -C "$REPO" remote add "$REMOTO" "$URL_ESPELHO" 2>/dev/null \
      || falha "não foi possível criar o espelho em $REPO" sem_estado
  fi
fi

git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1 || falha "repositório local ausente ou não é Git: $REPO" sem_estado
URL="$(git -C "$REPO" remote get-url "$REMOTO" 2>/dev/null)" || falha "remote '$REMOTO' não configurado em $REPO" sem_estado
url_tem_credencial "$URL" && falha "a URL do remote contém credencial embutida; remova-a (git remote set-url) e autentique sem colar token no chat" sem_estado
if [ -n "$URL_ESPELHO" ] && [ "$(normaliza_url "$URL")" != "$(normaliza_url "$URL_ESPELHO")" ]; then
  falha "o espelho $REPO aponta para outro repositório ($(normaliza_url "$URL")); use outro --espelho" sem_estado
fi
ID_REPO="$(normaliza_url "$URL")#${RAMO}"
ID_ESTADO="$(ler_estado repo_id)"
if [ -n "$ID_ESTADO" ] && [ "$ID_ESTADO" != "$ID_REPO" ]; then
  ID_REPO=""
  falha "o estado $ESTADO pertence a '$ID_ESTADO', não a '$(normaliza_url "$URL")#${RAMO}'; use um arquivo de estado por repositório e ramo" sem_estado
fi
WEB="$(base_web "$URL")"

if [ -n "$ACEITAR" ]; then
  git -C "$REPO" cat-file -e "${ACEITAR}^{commit}" 2>/dev/null || { echo "SHA desconhecido localmente: $ACEITAR" >&2; exit 2; }
  completo="$(git -C "$REPO" rev-parse "${ACEITAR}^{commit}")"
  gravar_estado "repo_id=$ID_REPO" "baseline_sha=$completo" "baseline_em=$(agora)" "baseline_origem=aceite_humano" \
    "ultimo_alerta_chave=" "falhas_consecutivas=0" || falha_estado "gravação recusada"
  echo "STATUS: BASELINE_REGISTRADA"
  echo "Baseline aceita manualmente: $completo"
  exit 0
fi

# ---- leitura remota ------------------------------------------------------------
heads="$(com_timeout "$TIMEOUT_REDE" env GIT_TERMINAL_PROMPT=0 git -C "$REPO" ls-remote --heads "$REMOTO" 2>/dev/null)" \
  || falha "sem acesso ao remoto (autenticação, repositório privado/404, rede ou tempo excedido de ${TIMEOUT_REDE}s)"
if [ -z "$heads" ]; then
  chave="vazio:${ID_REPO}"
  repetido="nao"
  [ "$(ler_estado ultimo_alerta_chave)" = "$chave" ] && repetido="sim"
  gravar_estado "repo_id=$ID_REPO" "falhas_consecutivas=0" "ultimo_alerta_chave=$chave" \
    "ultima_execucao=$(agora)" "ultimo_status=REMOTO_VAZIO" || falha_estado "gravação recusada"
  echo "STATUS: REMOTO_VAZIO"
  echo "O remoto respondeu, mas não tem nenhum ramo publicado."
  echo "Alerta repetido: $repetido"
  echo "Baseline mantida: $(ler_estado baseline_sha)"
  exit 11
fi
printf '%s\n' "$heads" | awk '{print $2}' | grep -Fxq "refs/heads/${RAMO}" \
  || falha "o remoto está acessível, mas o ramo '${RAMO}' não existe"

com_timeout "$TIMEOUT_REDE" env GIT_TERMINAL_PROMPT=0 \
  git -C "$REPO" fetch --quiet --no-tags "$REMOTO" "+refs/heads/${RAMO}:refs/remotes/${REMOTO}/${RAMO}" 2>/dev/null \
  || falha "git fetch do ramo ${RAMO} falhou ou excedeu ${TIMEOUT_REDE}s"

NOVO="$(git -C "$REPO" rev-parse --verify --quiet "refs/remotes/${REMOTO}/${RAMO}^{commit}")" || falha "ramo ${RAMO} não encontrado após fetch"
BASE="$(ler_estado baseline_sha)"
if [ -n "$INSTALADO_ARG" ]; then INSTALADO="$INSTALADO_ARG"
else INSTALADO="$(git -C "$REPO" rev-parse --verify --quiet HEAD 2>/dev/null || echo desconhecido)"; fi

versao_em() { git -C "$REPO" show "$1:VERSION" 2>/dev/null | head -n 1 || true; }

if [ -z "$BASE" ]; then
  gravar_estado "repo_id=$ID_REPO" "baseline_sha=$NOVO" "baseline_em=$(agora)" "baseline_origem=primeiro_check" \
    "falhas_consecutivas=0" "ultimo_alerta_chave=" "ultima_execucao=$(agora)" "ultimo_status=BASELINE_REGISTRADA" \
    || falha_estado "gravação recusada"
  echo "STATUS: BASELINE_REGISTRADA"
  echo "Repositório: $ID_REPO"
  echo "SHA remoto: $NOVO"
  echo "Versão remota: $(versao_em "$NOVO")"
  echo "SHA instalado: $INSTALADO"
  echo "Primeiro check: nada a comparar; os próximos checks partem desta baseline."
  exit 0
fi

if [ "$NOVO" = "$BASE" ]; then
  gravar_estado "repo_id=$ID_REPO" "falhas_consecutivas=0" "ultima_execucao=$(agora)" "ultimo_status=SEM_ALTERACOES" \
    || falha_estado "gravação recusada"
  echo "STATUS: SEM_ALTERACOES"
  echo "SHA remoto: $NOVO (igual ao último check confiável de $(ler_estado baseline_em))"
  echo "SHA instalado: $INSTALADO"
  exit 0
fi

if ! git -C "$REPO" cat-file -e "${BASE}^{commit}" 2>/dev/null || \
   ! git -C "$REPO" merge-base --is-ancestor "$BASE" "$NOVO" 2>/dev/null; then
  chave="div:${BASE}:${NOVO}"
  repetido="nao"
  [ "$(ler_estado ultimo_alerta_chave)" = "$chave" ] && repetido="sim"
  gravar_estado "repo_id=$ID_REPO" "falhas_consecutivas=0" "ultimo_alerta_chave=$chave" \
    "ultima_execucao=$(agora)" "ultimo_status=HISTORICO_DIVERGENTE" || falha_estado "gravação recusada"
  echo "STATUS: HISTORICO_DIVERGENTE"
  echo "Baseline confiável: $BASE"
  echo "SHA remoto atual: $NOVO"
  echo "Alerta repetido: $repetido"
  echo "O SHA da baseline não é ancestral do remoto (reescrita de histórico ou ramo trocado)."
  echo "Ação: não atualizar. Confirmar com o mantenedor por canal oficial; só uma pessoa autorizada aceita nova baseline (--aceitar-baseline)."
  [ -n "$WEB" ] && echo "Links: $WEB/commit/$NOVO"
  exit 10
fi

# ---- novidades: grava antes de anunciar ----------------------------------------
gravar_estado "repo_id=$ID_REPO" "baseline_sha=$NOVO" "baseline_em=$(agora)" "baseline_origem=check_semanal" \
  "falhas_consecutivas=0" "ultimo_alerta_chave=" "ultima_execucao=$(agora)" "ultimo_status=NOVIDADES" \
  || falha_estado "gravação recusada; as novidades serão relistadas no próximo check"

echo "STATUS: NOVIDADES"
echo "Baseline anterior: $BASE"
echo "SHA remoto: $NOVO"
echo "SHA instalado: $INSTALADO"
echo "Versão: $(versao_em "$BASE") -> $(versao_em "$NOVO")"
echo
echo "Commits:"
git -C "$REPO" log --no-merges --format='- %h %s (%ad)' --date=short "${BASE}..${NOVO}"
echo
echo "Diff (resumo):"
git -C "$REPO" diff --stat "$BASE" "$NOVO" | sed 's/^/  /'
if [ -n "$WEB" ]; then
  echo
  echo "Links:"
  echo "- Comparação: $WEB/compare/${BASE}...${NOVO}"
  git -C "$REPO" log --no-merges --format="- $WEB/commit/%H" "${BASE}..${NOVO}"
fi
echo
echo "Impacto sugerido (recomendação; nada foi instalado):"
arquivos="$(git -C "$REPO" diff --name-only "$BASE" "$NOVO")"
printf '%s\n' "$arquivos" | grep -q '^skills/' && echo "- skills: reimportar as skills privadas alteradas e repetir o teste de cada uma"
printf '%s\n' "$arquivos" | grep -q '^bots/' && echo "- prompts de bots: revisar diferenças antes de atualizar a memória dos bots"
printf '%s\n' "$arquivos" | grep -q '^rotinas/' && echo "- rotinas: comparar com a rotina salva e reeditar só se o cliente aprovar"
printf '%s\n' "$arquivos" | grep -q '^protocolos/' && echo "- protocolos: revisar regras de handoff/autorização/rollback"
printf '%s\n' "$arquivos" | grep -q '^infra/' && echo "- infraestrutura: reinstalar só no ambiente aprovado e com smoke test"
printf '%s\n' "$arquivos" | grep -q '^ferramentas/' && echo "- ferramentas: rodar tests/run.sh antes de usar a nova versão"
printf '%s\n' "$arquivos" | grep -Eqv '^(skills|bots|rotinas|protocolos|infra|ferramentas)/' && echo "- documentação/outros: leitura recomendada"
exit 0

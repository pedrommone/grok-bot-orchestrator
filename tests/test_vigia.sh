#!/usr/bin/env bash
# Cenários do Vigia e da verificação de origem com repositórios Git locais (sem rede):
# baseline, sem alterações, novidades + deduplicação, histórico divergente, remoto vazio,
# ramo inexistente, sem acesso, credencial na URL, espelho com outra URL, estado de outro
# repo, estado não gravável, flags sem valor; verificar-origem por clone e por ZIP,
# incluindo o trecho inline do README.
set -uo pipefail
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
V="$RAIZ/ferramentas/vigia.sh"
O="$RAIZ/ferramentas/verificar-origem.sh"
T="$(mktemp -d)"
trap 'chmod -R u+w "$T" 2>/dev/null; rm -rf "$T"' EXIT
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
espera() { # espera "rótulo" código_esperado código_obtido saída padrão_regex
  if [ "$2" = "$3" ] && printf '%s' "$4" | grep -Eq "$5"; then ok; else erro "$1 (código $3, esperado $2): $(printf '%s' "$4" | head -n 3 | tr '\n' ' ')"; fi
}
nao_contem() { if printf '%s' "$2" | grep -Fq "$3"; then erro "$1: saída contém '$3'"; else ok; fi; }

commit() { # commit DIR mensagem versão
  printf '%s\n' "$3" > "$1/VERSION"; echo "$2" >> "$1/notas.txt"; mkdir -p "$1/skills"; echo "$2" > "$1/skills/x.md"
  git -C "$1" add -A && git -C "$1" commit -q -m "$2"
}

# ---- origem: remoto "nu" + clone de trabalho -----------------------------------
git init -q --bare "$T/remoto.git"
git -C "$T/remoto.git" symbolic-ref HEAD refs/heads/main
git init -q -b main "$T/dev"
git -C "$T/dev" remote add origin "$T/remoto.git"
commit "$T/dev" "versao inicial" 0.1.0
git -C "$T/dev" push -q origin main
git clone -q "$T/remoto.git" "$T/kit"
E="$T/estado/vigia.estado"

s="$("$V" --repo "$T/kit" --estado "$E")"; c=$?
espera "primeiro check" 0 $c "$s" "^STATUS: BASELINE_REGISTRADA"
grep -q '^repo_id=.*#main$' "$E" && ok || erro "estado sem repo_id"

s="$("$V" --repo "$T/kit" --estado "$E")"; c=$?
espera "sem alterações" 0 $c "$s" "^STATUS: SEM_ALTERACOES"

commit "$T/dev" "nova skill de exemplo" 0.2.0
git -C "$T/dev" push -q origin main
head_kit="$(git -C "$T/kit" rev-parse HEAD)"
s="$("$V" --repo "$T/kit" --estado "$E")"; c=$?
espera "novidades" 0 $c "$s" "^STATUS: NOVIDADES"
espera "novidades: commit listado" 0 $c "$s" "nova skill de exemplo"
espera "novidades: versão" 0 $c "$s" "Versão: 0.1.0 -> 0.2.0"
espera "novidades: impacto skills" 0 $c "$s" "skills: reimportar"
espera "novidades: diff" 0 $c "$s" "VERSION"
s="$("$V" --repo "$T/kit" --estado "$E")"; c=$?
espera "deduplicação após novidades" 0 $c "$s" "^STATUS: SEM_ALTERACOES"
[ "$(git -C "$T/kit" rev-parse HEAD)" = "$head_kit" ] && ok || erro "vigia alterou HEAD do kit (não deve fazer checkout)"
[ -z "$(git -C "$T/kit" status --porcelain)" ] && ok || erro "vigia alterou a árvore de trabalho"

# histórico reescrito (force-push)
git -C "$T/dev" reset -q --hard HEAD~1
commit "$T/dev" "historia reescrita" 0.2.1
git -C "$T/dev" push -q -f origin main
s="$("$V" --repo "$T/kit" --estado "$E")"; c=$?
espera "divergente" 10 $c "$s" "^STATUS: HISTORICO_DIVERGENTE"
espera "divergente: primeira vez" 10 $c "$s" "Alerta repetido: nao"
s="$("$V" --repo "$T/kit" --estado "$E")"; c=$?
espera "divergente repetido" 10 $c "$s" "Alerta repetido: sim"
novo="$(git -C "$T/dev" rev-parse HEAD)"
s="$("$V" --repo "$T/kit" --estado "$E" --aceitar-baseline "$novo")"; c=$?
espera "aceite humano" 0 $c "$s" "BASELINE_REGISTRADA"
s="$("$V" --repo "$T/kit" --estado "$E")"; c=$?
espera "após aceite" 0 $c "$s" "^STATUS: SEM_ALTERACOES"

# sem acesso (remoto some) -> falha, baseline mantida, deduplicada
base_antes="$(grep '^baseline_sha=' "$E")"
mv "$T/remoto.git" "$T/remoto.off"
s="$("$V" --repo "$T/kit" --estado "$E")"; c=$?
espera "sem acesso" 20 $c "$s" "^STATUS: FALHA_LEITURA"
espera "sem acesso: motivo" 20 $c "$s" "sem acesso ao remoto"
s="$("$V" --repo "$T/kit" --estado "$E")"; c=$?
espera "sem acesso repetido" 20 $c "$s" "Alerta repetido: sim"
espera "falhas consecutivas" 20 $c "$s" "Falhas consecutivas: 2"
[ "$(grep '^baseline_sha=' "$E")" = "$base_antes" ] && ok || erro "falha alterou a baseline"
mv "$T/remoto.off" "$T/remoto.git"
s="$("$V" --repo "$T/kit" --estado "$E")"; c=$?
espera "recupera após falha" 0 $c "$s" "^STATUS: SEM_ALTERACOES"

# remoto acessível mas vazio
git init -q --bare "$T/vazio.git"
git clone -q "$T/vazio.git" "$T/kit-vazio" 2>/dev/null
s="$("$V" --repo "$T/kit-vazio" --estado "$T/estado/vazio.estado")"; c=$?
espera "remoto vazio" 11 $c "$s" "^STATUS: REMOTO_VAZIO"
s="$("$V" --repo "$T/kit-vazio" --estado "$T/estado/vazio.estado")"; c=$?
espera "remoto vazio repetido" 11 $c "$s" "Alerta repetido: sim"

# ramo inexistente (remoto com outro ramo)
s="$("$V" --repo "$T/kit" --estado "$T/estado/ramo.estado" --ramo nao-existe)"; c=$?
espera "ramo inexistente" 20 $c "$s" "ramo 'nao-existe' não existe"

# credencial na URL: recusa e não imprime o token
git clone -q "$T/remoto.git" "$T/kit-cred"
git -C "$T/kit-cred" remote set-url origin "https://usuario:SEGREDO123@exemplo.invalid/r.git"
s="$("$V" --repo "$T/kit-cred" --estado "$T/estado/cred.estado")"; c=$?
espera "credencial na URL" 20 $c "$s" "credencial embutida"
nao_contem "credencial na URL" "$s" "SEGREDO123"
[ ! -e "$T/estado/cred.estado" ] && ok || erro "credencial: estado não deveria ser criado"

# modo espelho (--url/--espelho)
ES="$T/estado/espelho.estado"
s="$("$V" --url "$T/remoto.git" --espelho "$T/estado/espelho.git" --estado "$ES" --instalado abc123)"; c=$?
espera "espelho: baseline" 0 $c "$s" "^STATUS: BASELINE_REGISTRADA"
espera "espelho: instalado" 0 $c "$s" "SHA instalado: abc123"
s="$("$V" --url "$T/remoto.git" --espelho "$T/estado/espelho.git" --estado "$ES")"; c=$?
espera "espelho: sem alterações" 0 $c "$s" "^STATUS: SEM_ALTERACOES"
git init -q --bare "$T/outro.git"
s="$("$V" --url "$T/outro.git" --espelho "$T/estado/espelho.git" --estado "$T/estado/x.estado")"; c=$?
espera "espelho com outra URL" 20 $c "$s" "aponta para outro repositório"

# estado de outro repositório é recusado sem alteração
cp "$ES" "$T/estado/copia.estado"
s="$("$V" --repo "$T/kit-vazio" --estado "$T/estado/copia.estado")"; c=$?
espera "estado de outro repo" 20 $c "$s" "pertence a"
cmp -s "$ES" "$T/estado/copia.estado" && ok || erro "estado de outro repo foi modificado"
s="$("$V" --repo "$T/kit" --estado "$ES" --ramo outro)"; c=$?
espera "estado de outro ramo" 20 $c "$s" "pertence a"

# estado não gravável: FALHA_ESTADO, sem anunciar baseline, sem tmp sobrando
if [ "$(id -u)" != "0" ]; then
  mkdir -p "$T/ro"; chmod 555 "$T/ro"
  s="$("$V" --repo "$T/kit" --estado "$T/ro/vigia.estado")"; c=$?
  espera "estado não gravável" 21 $c "$s" "^STATUS: FALHA_ESTADO"
  nao_contem "estado não gravável" "$s" "BASELINE_REGISTRADA"
  [ -z "$(ls -A "$T/ro")" ] && ok || erro "estado não gravável: sobrou arquivo em $T/ro"
  mkdir -p "$T/ro2"; cp "$E" "$T/ro2/vigia.estado"; chmod 000 "$T/ro2/vigia.estado"
  s="$("$V" --repo "$T/kit" --estado "$T/ro2/vigia.estado")"; c=$?
  espera "estado ilegível" 21 $c "$s" "^STATUS: FALHA_ESTADO"
  chmod 600 "$T/ro2/vigia.estado"
  mkdir -p "$T/ro3/vigia.estado"
  s="$("$V" --repo "$T/kit" --estado "$T/ro3/vigia.estado")"; c=$?
  espera "estado é diretório" 21 $c "$s" "^STATUS: FALHA_ESTADO"
else
  echo "AVISO: rodando como root; cenários de estado não gravável pulados"
fi

# flags sem valor não entram em loop
for f in --repo --estado --ramo --remoto --url --espelho --instalado --aceitar-baseline; do
  s="$(t5 "$V" --estado "$E" "$f" 2>&1)"; c=$?
  espera "vigia $f sem valor" 2 $c "$s" "exige um valor"
done
s="$(t5 "$V" --repo --estado "$E" 2>&1)"; c=$?
espera "vigia --repo seguido de flag" 2 $c "$s" "exige um valor"
for f in --repo --zip --esperado --sha256; do
  s="$(t5 "$O" "$f" 2>&1)"; c=$?
  espera "verificar-origem $f sem valor" 2 $c "$s" "exige um valor"
done

# ---- verificar-origem ------------------------------------------------------------
sha="$(git -C "$T/kit" rev-parse HEAD)"
s="$("$O" --repo "$T/kit" --esperado "$sha")"; c=$?
espera "origem: SHA esperado" 0 $c "$s" "RESULTADO: OK"
s="$("$O" --repo "$T/kit" --esperado 0000000000000000000000000000000000000000)"; c=$?
espera "origem: SHA divergente" 1 $c "$s" "RESULTADO: DIVERGENTE"
s="$("$O" --repo "$T/kit-cred")"; c=$?
espera "origem: credencial" 3 $c "$s" "CREDENCIAL_NA_URL"
nao_contem "origem: credencial" "$s" "SEGREDO123"

# ZIP por commit (mesmo formato do GitHub: git archive grava o SHA no comentário)
git -C "$T/kit" archive --format=zip --prefix="grok-bot-orchestrator-$sha/" -o "$T/kit.zip" "$sha"
s="$("$O" --zip "$T/kit.zip" --esperado "$sha")"; c=$?
espera "zip: commit confere" 0 $c "$s" "RESULTADO: OK"
s="$("$O" --zip "$T/kit.zip" --esperado 1111111)"; c=$?
espera "zip: commit diverge" 1 $c "$s" "DIVERGENTE"

# trecho inline do README (validação sem executar nada do ZIP)
python3 -I - "$RAIZ/README.md" "$T/inline.py" <<'PY'
import re, sys
t = open(sys.argv[1], encoding="utf-8").read()
sec = t[t.index("## ZIP oficial por commit"):]
m = re.search(r"<<'PY'\n(.*?)\nPY\n", sec, re.S)
open(sys.argv[2], "w", encoding="utf-8").write(m.group(1) + "\n")
PY
s="$(python3 -I "$T/inline.py" "$T/kit.zip" "$sha")"; c=$?
espera "README inline: ZIP correto" 0 $c "$s" "RESULTADO: OK"
s="$(python3 -I "$T/inline.py" "$T/kit.zip" "$(printf 'f%.0s' $(seq 1 40))")"; c=$?
espera "README inline: SHA diferente" 0 $c "$s" "RESULTADO: DIVERGENTE"
python3 -I - "$T/mal.zip" "$sha" <<'PY'
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1], "w")
z.writestr("grok-bot-orchestrator-%s/ok.txt" % sys.argv[2], "ok")
z.writestr("grok-bot-orchestrator-%s/../../fora.txt" % sys.argv[2], "x")
z.comment = sys.argv[2].encode()
z.close()
PY
s="$(python3 -I "$T/inline.py" "$T/mal.zip" "$sha")"; c=$?
espera "README inline: caminho inseguro" 0 $c "$s" "entradas inseguras: 1"
espera "README inline: caminho inseguro recusado" 0 $c "$s" "RESULTADO: DIVERGENTE"

echo "test_vigia: $((total - falhas))/$total OK"
[ "$falhas" -eq 0 ]

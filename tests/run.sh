#!/usr/bin/env bash
# Roda todos os testes básicos do kit. Só usa Bash, Git e Python 3 (biblioteca padrão).
#   bash tests/run.sh                 testes locais (sem rede, sem Docker real)
#   KIT_INTEGRACAO=1 bash tests/run.sh  + clone esparso da tag real e "docker compose config"
set -uo pipefail
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RAIZ" || exit 1
falhas=""

etapa() {
  local nome="$1"; shift
  echo "== $nome"
  if "$@"; then echo "   ok"; else echo "   FALHOU"; falhas="${falhas:+$falhas; }$nome"; fi
}

sintaxe_bash() {
  local f r=0
  while IFS= read -r f; do
    bash -n "$f" || { echo "   erro de sintaxe: $f"; r=1; }
  done < <(find . -name '*.sh' -not -path './.git/*' | sort)
  if command -v shellcheck >/dev/null 2>&1; then
    find . -name '*.sh' -not -path './.git/*' -print0 | xargs -0 shellcheck -S warning || r=1
  else
    echo "   (shellcheck não instalado: só bash -n)"
  fi
  return $r
}

sintaxe_python() {
  python3 -I - <<'PY'
import ast, pathlib, sys
erros = 0
for p in sorted(pathlib.Path(".").rglob("*.py")):
    if ".git" in p.parts:
        continue
    try:
        ast.parse(p.read_text(encoding="utf-8"), str(p))
    except SyntaxError as e:
        print("   erro de sintaxe:", e); erros += 1
for p in sorted(pathlib.Path(".").rglob("*.json")):
    if ".git" in p.parts:
        continue
    try:
        import json; json.loads(p.read_text(encoding="utf-8"))
    except ValueError as e:
        print("   JSON inválido:", p, e); erros += 1
sys.exit(1 if erros else 0)
PY
}

etapa "frontmatter, links, artefatos e dados sensíveis" python3 -I tests/check_repo.py
etapa "sintaxe Bash" sintaxe_bash
etapa "sintaxe Python e JSON" sintaxe_python
etapa "cenários: entrevista/mapa, handoff/replay, melhoria" python3 -I tests/test_cenarios.py
etapa "cenários: Vigia (acessos, novidades, falhas) e origem" bash tests/test_vigia.sh
etapa "cenários: Firecrawl (instalador simulado, busca, smoke)" bash tests/test_firecrawl.sh
if [ "${KIT_INTEGRACAO:-}" = "1" ]; then
  etapa "integração: tag real do Firecrawl + docker compose config" bash tests/integracao_firecrawl.sh
fi

echo
if [ -z "$falhas" ]; then
  echo "TODOS OS TESTES PASSARAM"
  exit 0
fi
echo "FALHAS: $falhas"
exit 1

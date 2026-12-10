#!/usr/bin/env python3
"""Checks estáticos do kit: frontmatter das skills, links locais e âncoras,
artefatos citados, permissões de execução e ausência de dados sensíveis."""
import os
import re
import sys
import unicodedata

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
erros = []


def arquivos(ext=None):
    for base, dirs, nomes in os.walk(RAIZ):
        dirs[:] = [d for d in dirs if d not in (".git",)]
        for n in nomes:
            if ext is None or n.endswith(ext):
                yield os.path.join(base, n)


def rel(p):
    return os.path.relpath(p, RAIZ)


# ---- frontmatter das skills ------------------------------------------------
skills_dir = os.path.join(RAIZ, "skills")
skills = sorted(d for d in os.listdir(skills_dir) if os.path.isdir(os.path.join(skills_dir, d)))
ESPERADAS = {"onboarding-cliente", "handoff-entre-bots", "melhoria-continua", "vigia-do-repositorio",
             "skills-oficiais-anthropic", "firecrawl-local", "registro-e-memoria"}
if not ESPERADAS <= set(skills):
    erros.append("skills obrigatórias ausentes: %s" % sorted(ESPERADAS - set(skills)))

# ---- toda skill e toda rotina estão no mapa; bootstrap não fixa contagens ----
mapa_txt = open(os.path.join(RAIZ, "kit", "MAPA.md"), encoding="utf-8").read()
rotinas = sorted(f for f in os.listdir(os.path.join(RAIZ, "rotinas")) if f.endswith(".md"))
for s in skills:
    if "skills/%s/SKILL.md" % s not in mapa_txt:
        erros.append("kit/MAPA.md não lista a skill %s" % s)
for r in rotinas:
    if "rotinas/%s" % r not in mapa_txt:
        erros.append("kit/MAPA.md não lista a rotina %s" % r)
    if "rotinas/%s" % r not in open(os.path.join(RAIZ, "BOOTSTRAP.md"), encoding="utf-8").read():
        erros.append("BOOTSTRAP.md não ativa a rotina %s" % r)
CONTAGEM_FIXA = re.compile(r"\b(\d+|duas|três|seis|sete) (skills|rotinas)\b", re.I)
for doc in ("BOOTSTRAP.md", "README.md"):
    m = CONTAGEM_FIXA.search(open(os.path.join(RAIZ, doc), encoding="utf-8").read())
    if m:
        erros.append("%s fixa a contagem '%s'; conte pelo kit" % (doc, m.group(0)))

# ---- todo prompt de bot carrega o bloco de registro e memória ----------------
for b in sorted(os.listdir(os.path.join(RAIZ, "bots"))):
    texto = open(os.path.join(RAIZ, "bots", b), encoding="utf-8").read()
    for bloco in re.findall(r"```text\n(.*?)```", texto, re.S):
        if "registro-e-memoria" not in bloco or "memórias vigentes" not in bloco:
            erros.append("bots/%s: prompt sem o bloco 'Registro e memória'" % b)
for s in skills:
    p = os.path.join(skills_dir, s, "SKILL.md")
    if not os.path.isfile(p):
        erros.append("%s: SKILL.md ausente" % s)
        continue
    texto = open(p, encoding="utf-8").read()
    m = re.match(r"^---\n(.*?)\n---\n", texto, re.S)
    if not m:
        erros.append("%s: frontmatter YAML ausente" % rel(p))
        continue
    campos = {}
    for linha in m.group(1).splitlines():
        if not linha.strip():
            continue
        if ":" not in linha or linha.startswith(" "):
            erros.append("%s: linha de frontmatter inválida: %r" % (rel(p), linha))
            continue
        k, v = linha.split(":", 1)
        campos[k.strip()] = v.strip()
    if set(campos) != {"name", "description"}:
        erros.append("%s: frontmatter deve ter só name e description (tem %s)" % (rel(p), sorted(campos)))
    nome, desc = campos.get("name", ""), campos.get("description", "")
    if nome != s or not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", nome) or len(nome) > 64:
        erros.append("%s: name '%s' deve ser kebab-case e igual à pasta" % (rel(p), nome))
    if not (80 <= len(desc) <= 1024):
        erros.append("%s: description com %d caracteres (80..1024)" % (rel(p), len(desc)))
    if "Use quando" not in desc or "Não use" not in desc:
        erros.append("%s: description precisa de gatilhos 'Use quando' e 'Não use'" % rel(p))
    if desc[:1] in "\"'[{>|":
        erros.append("%s: description não deve começar com caractere especial de YAML" % rel(p))
    for secao in ("## Quando usar", "## O que retornar", "## O que exige aprovação"):
        if secao not in texto:
            erros.append("%s: seção '%s' ausente" % (rel(p), secao))

# ---- links locais e âncoras --------------------------------------------------
def ancora(titulo):
    t = titulo.strip().lower()
    t = re.sub(r"[^\w\- ]", "", t, flags=re.U)
    return t.replace(" ", "-")


def ancoras(caminho):
    out = set()
    for linha in open(caminho, encoding="utf-8"):
        m = re.match(r"^#{1,6}\s+(.*)", linha)
        if m:
            out.add(ancora(m.group(1)))
    return out


LINK = re.compile(r"\[[^\]]*\]\(([^)\s]+)\)")
for md in arquivos(".md"):
    texto = open(md, encoding="utf-8").read()
    texto_sem_codigo = re.sub(r"```.*?```", "", texto, flags=re.S)
    for alvo in LINK.findall(texto_sem_codigo):
        if re.match(r"^[a-z]+://", alvo) or alvo.startswith("mailto:"):
            continue
        caminho, _, frag = alvo.partition("#")
        destino = os.path.normpath(os.path.join(os.path.dirname(md), caminho)) if caminho else md
        if not os.path.exists(destino):
            erros.append("%s: link quebrado -> %s" % (rel(md), alvo))
            continue
        if frag and destino.endswith(".md") and frag not in ancoras(destino):
            erros.append("%s: âncora inexistente -> %s" % (rel(md), alvo))

# ---- artefatos citados em crase ($KIT/..., caminhos do kit) -------------------
CITADO = re.compile(r"(?:\$KIT/)?((?:ferramentas|infra|skills|bots|rotinas|protocolos|exemplos|tests|kit)/[A-Za-z0-9_./-]+\.(?:sh|py|md|json|yaml|yml|modelo))")
for md in arquivos(".md"):
    for alvo in set(CITADO.findall(open(md, encoding="utf-8").read())):
        if "<" in alvo:
            continue
        if not os.path.exists(os.path.join(RAIZ, alvo)) and not os.path.exists(os.path.join(os.path.dirname(md), alvo)):
            erros.append("%s: artefato citado inexistente -> %s" % (rel(md), alvo))

# ---- scripts executáveis -----------------------------------------------------
for f in list(arquivos(".sh")) + [p for p in arquivos(".py") if "/ferramentas/" in p]:
    if not os.access(f, os.X_OK):
        erros.append("%s: sem permissão de execução" % rel(f))

# ---- dados sensíveis ---------------------------------------------------------
PADROES = {
    "token GitHub": re.compile(r"\b(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}"),
    "token GitLab": re.compile(r"glpat-[A-Za-z0-9_-]{16,}"),
    "chave privada": re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    "credencial em URL": re.compile(r"https?://[^/\s:@]+:[^/\s@]+@"),
    "chave de API": re.compile(r"\b(sk|xai|fc)-[A-Za-z0-9]{24,}"),
}
EMAIL = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")
EMAILS_PERMITIDOS = {"git@github.com"}
for f in arquivos():
    if "/tests/" in f and f.endswith("check_repo.py"):
        continue
    try:
        texto = open(f, encoding="utf-8").read()
    except (UnicodeDecodeError, IsADirectoryError):
        continue
    for nome, rx in PADROES.items():
        for m in rx.finditer(texto):
            fim = texto[m.end():m.end() + 40].split("/")[0]
            if nome == "credencial em URL" and fim.endswith(".invalid"):
                continue  # credencial falsa de teste em domínio reservado
            erros.append("%s: possível %s" % (rel(f), nome))
            break
    for e in EMAIL.findall(texto):
        if e not in EMAILS_PERMITIDOS and not e.endswith((".invalid", ".example")):
            erros.append("%s: endereço de e-mail no kit: %s" % (rel(f), e))

# ---- PT-BR: nenhum documento sem acentuação (sinal de texto em inglês) ------
for md in arquivos(".md"):
    t = open(md, encoding="utf-8").read()
    if not any(unicodedata.category(c) == "Mn" or c in "ãõçéêáíóúâô" for c in unicodedata.normalize("NFC", t)):
        erros.append("%s: documento sem caracteres do português" % rel(md))

if erros:
    print("check_repo: %d erro(s)" % len(erros))
    for e in erros:
        print(" -", e)
    sys.exit(1)
print("check_repo: OK (%d skills, links, artefatos, permissões, dados sensíveis)" % len(skills))

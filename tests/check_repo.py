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


# ---- skills, mapa, rotinas e prompts, em cada idioma ------------------------
# PT-BR na raiz; inglês em en/, com os mesmos caminhos relativos.
IDIOMAS = {
    "pt": {"raiz": RAIZ, "use": "Use quando", "nao": "Não use",
           "secoes": ("## Quando usar", "## O que retornar", "## O que exige aprovação"),
           "contagem": r"\b(\d+|duas|três|seis|sete) (skills|rotinas)\b", "memorias": "memórias vigentes"},
    "en": {"raiz": os.path.join(RAIZ, "en"), "use": "Use when", "nao": "Do not use",
           "secoes": ("## When to use", "## What to return", "## What requires approval"),
           "contagem": r"\b(\d+|two|three|six|seven) (skills|routines)\b", "memorias": "current memories"},
}
ESPERADAS = {"onboarding-cliente", "handoff-entre-bots", "melhoria-continua", "vigia-do-repositorio",
             "skills-oficiais-anthropic", "firecrawl-local", "registro-e-memoria"}
skills = []
for idioma, cfg in IDIOMAS.items():
    raiz = cfg["raiz"]
    skills_dir = os.path.join(raiz, "skills")
    if not os.path.isdir(skills_dir):
        erros.append("%s: pasta skills/ ausente" % idioma)
        continue
    nomes = sorted(d for d in os.listdir(skills_dir) if os.path.isdir(os.path.join(skills_dir, d)))
    if idioma == "pt":
        skills = nomes
    if not ESPERADAS <= set(nomes):
        erros.append("%s: skills obrigatórias ausentes: %s" % (idioma, sorted(ESPERADAS - set(nomes))))

    # toda skill e toda rotina estão no mapa; bootstrap ativa todas; sem contagem fixa
    mapa_txt = open(os.path.join(raiz, "kit", "MAPA.md"), encoding="utf-8").read()
    boot_txt = open(os.path.join(raiz, "BOOTSTRAP.md"), encoding="utf-8").read()
    for n in nomes:
        if "skills/%s/SKILL.md" % n not in mapa_txt:
            erros.append("%s/kit/MAPA.md não lista a skill %s" % (idioma, n))
    for r in sorted(f for f in os.listdir(os.path.join(raiz, "rotinas")) if f.endswith(".md")):
        if "rotinas/%s" % r not in mapa_txt:
            erros.append("%s/kit/MAPA.md não lista a rotina %s" % (idioma, r))
        if "rotinas/%s" % r not in boot_txt:
            erros.append("%s/BOOTSTRAP.md não ativa a rotina %s" % (idioma, r))
    for doc in ("BOOTSTRAP.md", "README.md"):
        m = re.search(cfg["contagem"], open(os.path.join(raiz, doc), encoding="utf-8").read(), re.I)
        if m:
            erros.append("%s: %s fixa a contagem '%s'; conte pelo kit" % (idioma, doc, m.group(0)))

    # todo prompt de bot carrega o bloco de registro e memória
    for b in sorted(os.listdir(os.path.join(raiz, "bots"))):
        texto = open(os.path.join(raiz, "bots", b), encoding="utf-8").read()
        for bloco in re.findall(r"```text\n(.*?)```", texto, re.S):
            if "registro-e-memoria" not in bloco or cfg["memorias"] not in bloco:
                erros.append("%s/bots/%s: prompt sem o bloco de registro e memória" % (idioma, b))

    # frontmatter das skills
    for s in nomes:
        p = os.path.join(skills_dir, s, "SKILL.md")
        if not os.path.isfile(p):
            erros.append("%s: SKILL.md ausente" % rel(os.path.join(skills_dir, s)))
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
        if cfg["use"] not in desc or cfg["nao"] not in desc:
            erros.append("%s: description precisa de gatilhos '%s' e '%s'" % (rel(p), cfg["use"], cfg["nao"]))
        if desc[:1] in "\"'[{>|":
            erros.append("%s: description não deve começar com caractere especial de YAML" % rel(p))
        for secao in cfg["secoes"]:
            if secao not in texto:
                erros.append("%s: seção '%s' ausente" % (rel(p), secao))

# ---- paridade PT-BR x inglês ---------------------------------------------------
EN = os.path.join(RAIZ, "en")
docs_pt = sorted(rel(p) for p in arquivos(".md") if not rel(p).startswith(("en" + os.sep, "tests" + os.sep)))
docs_en = sorted(os.path.relpath(p, EN) for p in arquivos(".md") if rel(p).startswith("en" + os.sep))
for d in sorted(set(docs_pt) ^ set(docs_en)):
    erros.append("paridade: %s existe só em %s" % (d, "PT-BR" if d in docs_pt else "en/"))
CODIGO = re.compile(r"\b[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+\b|`([A-Z][A-Z0-9-]{2,})`|\$ESTADO/[A-Za-z0-9_./-]+")


def perfil(caminho, raiz_idioma):
    t = open(caminho, encoding="utf-8").read()
    sem_codigo = re.sub(r"```.*?```", "", t, flags=re.S)
    alvos = set()
    for a in LINK_ALVO.findall(sem_codigo):
        if re.match(r"^[a-z]+://", a):
            continue
        c = a.partition("#")[0]
        destino = os.path.normpath(os.path.join(os.path.dirname(caminho), c)) if c else caminho
        dentro_en = os.path.relpath(destino, EN).split(os.sep)[0] != ".."
        if destino.endswith(".md") and dentro_en != (raiz_idioma == EN):
            continue  # link de troca de idioma
        r = os.path.relpath(destino, raiz_idioma)
        alvos.add(r if not r.startswith("..") else os.path.relpath(destino, RAIZ))
    codigos = {m.group(0).strip("`") for m in CODIGO.finditer(re.sub(r"<[^>]*>", "", t))}
    return {"títulos": len(re.findall(r"(?m)^#{1,6} ", sem_codigo)),
            "blocos de código": t.count("```"),
            "linhas de tabela": len(re.findall(r"(?m)^\|", t)),
            "links": alvos, "códigos": codigos}


LINK_ALVO = re.compile(r"\[[^\]]*\]\(([^)\s]+)\)")
for d in sorted(set(docs_pt) & set(docs_en)):
    a, b = perfil(os.path.join(RAIZ, d), RAIZ), perfil(os.path.join(EN, d), EN)
    for k in a:
        if a[k] != b[k]:
            dif = (sorted(a[k] ^ b[k]) if isinstance(a[k], set) else "%s x %s" % (a[k], b[k]))
            erros.append("paridade %s: %s diferem (PT x EN): %s" % (d, k, dif))
for p in arquivos(".md"):
    if rel(p).startswith("en" + os.sep):
        t = open(p, encoding="utf-8").read()
        for m in re.finditer(r"\$KIT/(skills|rotinas|bots|protocolos|exemplos|kit|BOOTSTRAP\.md|README\.md|CHANGELOG\.md|infra/firecrawl/README\.md)", t):
            erros.append("%s: documento citado fora de en/ -> %s" % (rel(p), m.group(0)))
        for m in re.finditer(r"\$KIT/en/(ferramentas|tests|infra/firecrawl/[a-z.-]+\.(?:sh|yaml))", t):
            erros.append("%s: ferramenta não fica em en/ -> %s" % (rel(p), m.group(0)))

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
    if rel(md).startswith("en" + os.sep):
        continue
    t = open(md, encoding="utf-8").read()
    if not any(unicodedata.category(c) == "Mn" or c in "ãõçéêáíóúâô" for c in unicodedata.normalize("NFC", t)):
        erros.append("%s: documento sem caracteres do português" % rel(md))

if erros:
    print("check_repo: %d erro(s)" % len(erros))
    for e in erros:
        print(" -", e)
    sys.exit(1)
print("check_repo: OK (%d skills em PT-BR e en, paridade, links, artefatos, permissões, dados sensíveis)" % len(skills))

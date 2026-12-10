#!/usr/bin/env python3
"""Valida o mapa de bots do cliente e planeja criação/reaproveitamento.

  mapa.py validar --mapa mapa.json
  mapa.py plano   --mapa mapa.json --existentes existentes.json

O mapa precisa ter os bots de infraestrutura do kit e pelo menos cinco perfis
operacionais personalizados, cada um com entrada, saída, dono, permissão e
primeiro teste, além do aceite explícito do cliente.

No plano, um bot existente é reaproveitado quando nome E papel coincidem
(comparação sem acento/caixa). Mesmo nome com papel diferente é CONFLITO_NOME:
perguntar ao cliente, nunca sobrescrever.
"""
import argparse
import json
import sys
import unicodedata

INFRA = ["coordenador", "controle_de_bots", "aprendizagem_e_melhoria", "vigia_do_repositorio"]
# Papéis equivalentes da versão em inglês do kit (en/).
ALIAS_INFRA = {"coordinator": "coordenador", "bot control": "controle de bots",
               "learning and improvement": "aprendizagem e melhoria",
               "repository watcher": "vigia do repositorio"}
CAMPOS = ["nome", "papel", "entrada", "saida", "dono", "permissao", "primeiro_teste"]
MIN_OPERACIONAIS = 5


def norm(t):
    t = unicodedata.normalize("NFKD", str(t or "")).encode("ascii", "ignore").decode()
    return " ".join(t.lower().split())


def validar(mapa):
    erros = []
    infra = {norm(b.get("papel")).replace("_", " ") for b in mapa.get("infraestrutura", [])}
    infra |= {ALIAS_INFRA[i] for i in infra if i in ALIAS_INFRA}
    for papel in INFRA:
        if norm(papel.replace("_", " ")) not in {i.replace("_", " ") for i in infra}:
            erros.append("bot de infraestrutura ausente: " + papel)
    ops = mapa.get("operacionais", [])
    if len(ops) < MIN_OPERACIONAIS:
        erros.append("mínimo de %d perfis operacionais; há %d" % (MIN_OPERACIONAIS, len(ops)))
    vistos = set()
    for i, b in enumerate(mapa.get("infraestrutura", []) + ops):
        for c in CAMPOS:
            if not str(b.get(c, "")).strip():
                erros.append("perfil %d (%s): campo '%s' vazio" % (i + 1, b.get("nome", "?"), c))
        n = norm(b.get("nome"))
        if n in vistos:
            erros.append("nome duplicado no mapa: " + b.get("nome", ""))
        vistos.add(n)
    aceite = mapa.get("aceite") or {}
    if aceite.get("aceito") is not True or not aceite.get("por") or not aceite.get("em"):
        erros.append("mapa sem aceite explícito do cliente (aceito/por/em)")
    if not mapa.get("cliente", {}).get("fuso"):
        erros.append("fuso horário do cliente não registrado")
    return erros


def plano(mapa, existentes):
    idx = {}
    for e in existentes:
        idx.setdefault(norm(e.get("nome")), []).append(e)
    acoes = []
    for b in mapa.get("infraestrutura", []) + mapa.get("operacionais", []):
        candidatos = idx.get(norm(b["nome"]), [])
        mesmo_papel = [e for e in candidatos if norm(e.get("papel")) == norm(b["papel"])]
        if mesmo_papel:
            acoes.append({"nome": b["nome"], "acao": "REUTILIZAR", "motivo": "mesmo nome e papel"})
        elif candidatos:
            acoes.append({"nome": b["nome"], "acao": "CONFLITO_NOME",
                          "motivo": "já existe com papel '%s'; perguntar ao cliente" % candidatos[0].get("papel")})
        else:
            acoes.append({"nome": b["nome"], "acao": "CRIAR", "motivo": "não existe"})
    return acoes


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    v = sub.add_parser("validar")
    v.add_argument("--mapa", required=True)
    pl = sub.add_parser("plano")
    pl.add_argument("--mapa", required=True)
    pl.add_argument("--existentes", required=True)
    a = ap.parse_args(argv)
    with open(a.mapa, encoding="utf-8") as f:
        mapa = json.load(f)
    if a.cmd == "validar":
        erros = validar(mapa)
        print(json.dumps({"valido": not erros, "erros": erros}, ensure_ascii=False, indent=2))
        return 0 if not erros else 1
    erros = validar(mapa)
    if erros:
        print(json.dumps({"valido": False, "erros": erros}, ensure_ascii=False, indent=2))
        return 1
    with open(a.existentes, encoding="utf-8") as f:
        existentes = json.load(f)
    print(json.dumps({"valido": True, "acoes": plano(mapa, existentes)}, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())

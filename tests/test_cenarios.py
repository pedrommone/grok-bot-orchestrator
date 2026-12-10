#!/usr/bin/env python3
"""Cenários reproduzíveis: entrevista/mapa, handoff com replay e melhoria por evidência."""
import copy
import json
import os
import subprocess
import sys
import tempfile

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CEN = os.path.join(RAIZ, "tests", "cenarios")
FERR = os.path.join(RAIZ, "ferramentas")
falhas = []
total = 0


def rodar(args, entrada=None):
    r = subprocess.run([sys.executable, "-I"] + args, input=entrada, capture_output=True, text=True)
    return r.returncode, r.stdout, r.stderr


def checar(cond, msg):
    global total
    total += 1
    if not cond:
        falhas.append(msg)


def carregar(nome):
    with open(os.path.join(CEN, nome), encoding="utf-8") as f:
        return json.load(f)


# ---- entrevista e mapa -------------------------------------------------------
ent = carregar("entrevista.json")
for arq, topicos in ent["topicos_obrigatorios"].items():
    texto = open(os.path.join(RAIZ, arq), encoding="utf-8").read().replace("**", "").lower()
    for t in topicos:
        checar(t.lower() in texto, "entrevista: '%s' ausente em %s" % (t, arq))

base = json.load(open(os.path.join(RAIZ, ent["mapa_exemplo"]), encoding="utf-8"))
with tempfile.TemporaryDirectory() as tmp:
    for caso in ent["casos_mapa"]:
        m = copy.deepcopy(base)
        p = caso["patch"]
        if "remover_operacionais" in p:
            m["operacionais"] = m["operacionais"][: len(m["operacionais"]) - p["remover_operacionais"]]
        if "limpar_campo" in p:
            sec, i, campo = p["limpar_campo"]
            m[sec][i][campo] = ""
        if "aceite" in p:
            m["aceite"] = p["aceite"]
        if "cliente" in p:
            m["cliente"] = p["cliente"]
        if "remover_infra" in p:
            m["infraestrutura"] = [b for b in m["infraestrutura"] if b["papel"] != p["remover_infra"]]
        if "duplicar_nome" in p:
            sec, i, nome = p["duplicar_nome"]
            m[sec][i]["nome"] = nome
        arq = os.path.join(tmp, "mapa.json")
        json.dump(m, open(arq, "w", encoding="utf-8"), ensure_ascii=False)
        rc, out, err = rodar([os.path.join(FERR, "mapa.py"), "validar", "--mapa", arq])
        res = json.loads(out)
        checar(res["valido"] == caso["valido"], "mapa '%s': valido=%s, erros=%s" % (caso["nome"], res["valido"], res["erros"]))
        checar((rc == 0) == caso["valido"], "mapa '%s': código %d" % (caso["nome"], rc))
        if "erro_contem" in caso:
            checar(any(caso["erro_contem"] in e for e in res["erros"]), "mapa '%s': erro esperado '%s' em %s" % (caso["nome"], caso["erro_contem"], res["erros"]))
    exist = os.path.join(tmp, "existentes.json")
    json.dump(ent["plano"]["existentes"], open(exist, "w", encoding="utf-8"), ensure_ascii=False)
    rc, out, err = rodar([os.path.join(FERR, "mapa.py"), "plano", "--mapa", os.path.join(RAIZ, ent["mapa_exemplo"]), "--existentes", exist])
    acoes = {a["nome"]: a["acao"] for a in json.loads(out)["acoes"]}
    for nome, esperado in ent["plano"]["esperado"].items():
        checar(acoes.get(nome) == esperado, "plano: %s -> %s (esperado %s)" % (nome, acoes.get(nome), esperado))
    checar(sum(1 for a in acoes.values() if a == "CRIAR") >= 5, "plano: o exemplo deveria criar pelo menos 5 bots")

# ---- handoff (replay é reproduzível: livro novo por cenário) ----------------------
def substituir(v, vars_):
    if isinstance(v, str) and v.startswith("$"):
        nome, _, campo = v[1:].partition(".")
        msg = vars_[nome]
        return msg[campo] if campo else copy.deepcopy(msg)
    if isinstance(v, dict):
        return {k: substituir(x, vars_) for k, x in v.items()}
    if isinstance(v, list):
        return [substituir(x, vars_) for x in v]
    return v


for cen in carregar("handoff.json"):
    with tempfile.TemporaryDirectory() as tmp:
        livro = os.path.join(tmp, "handoffs.jsonl")
        vars_ = {}
        h = os.path.join(FERR, "handoff.py")
        for i, passo in enumerate(cen["passos"], 1):
            rotulo = "handoff '%s' passo %d" % (cen["nome"], i)
            a = passo["acao"]
            if a == "novo":
                rc, out, _ = rodar([h, "--livro", livro, "novo", "--de", passo["de"], "--para", passo["para"],
                                    "--etapa", passo["etapa"], "--objetivo", "teste"])
                d = json.loads(out)
                vars_[passo["guardar"]] = d["mensagem"]
                checar(d["decisao"] == passo["esperado"], "%s: %s" % (rotulo, d["decisao"]))
            elif a == "receber":
                msg = substituir(passo["mensagem"], vars_)
                rc, out, _ = rodar([h, "--livro", livro, "receber", "--bot", passo["bot"]], json.dumps(msg))
                d = json.loads(out)
                checar(d["decisao"] == passo["esperado"], "%s: %s (esperado %s; %s)" % (rotulo, d["decisao"], passo["esperado"], d.get("motivo")))
            elif a == "encaminhar":
                rc, out, _ = rodar([h, "--livro", livro, "encaminhar", "--bot", passo["bot"], "--id",
                                    substituir(passo["id"], vars_), "--para", passo["para"]])
                d = json.loads(out)
                checar(d["decisao"] == passo["esperado"], "%s: %s (esperado %s)" % (rotulo, d["decisao"], passo["esperado"]))
            elif a == "estado":
                rc, out, _ = rodar([h, "--livro", livro, "estado", "--id", substituir(passo["id"], vars_)])
                est = json.loads(out)
                checar(est and est[0]["estado"] == passo["esperado_estado"], "%s: estado %s (esperado %s)" % (rotulo, est, passo["esperado_estado"]))
        # replay completo do livro: reprocessar todas as mensagens recebidas não gera nada novo
        regs = [json.loads(l) for l in open(livro, encoding="utf-8") if l.strip()]
        antes = len(regs)
        for r in regs:
            if r["decisao"] == "ENVIADO":
                continue
            rodar([h, "--livro", livro, "receber", "--bot", r["bot"]], json.dumps(r["mensagem"]))
        depois = sum(1 for l in open(livro, encoding="utf-8") if l.strip())
        checar(antes == depois, "handoff '%s': replay do livro gerou %d registros novos" % (cen["nome"], depois - antes))

# ---- melhoria por evidência -----------------------------------------------------
mel = carregar("melhoria.json")
with tempfile.TemporaryDirectory() as tmp:
    for caso in mel["casos"]:
        p = copy.deepcopy(mel["base"])
        p.update(copy.deepcopy(caso["alteracoes"]))
        aut = copy.deepcopy(mel["autorizacao"])
        aut.update(caso.get("autorizacao", {}))
        pa, aa = os.path.join(tmp, "p.json"), os.path.join(tmp, "a.json")
        json.dump(p, open(pa, "w", encoding="utf-8"), ensure_ascii=False)
        json.dump(aut, open(aa, "w", encoding="utf-8"), ensure_ascii=False)
        rc, out, err = rodar([os.path.join(FERR, "melhoria.py"), "avaliar", "--proposta", pa, "--autorizacao", aa])
        d = json.loads(out)
        checar(d["decisao"] == caso["esperado"], "melhoria '%s': %s (esperado %s; %s)" % (caso["nome"], d["decisao"], caso["esperado"], d["motivos"]))

if falhas:
    print("test_cenarios: %d de %d checagens falharam" % (len(falhas), total))
    for f in falhas:
        print(" -", f)
    sys.exit(1)
print("test_cenarios: OK (%d checagens: entrevista/mapa, handoff/replay, melhoria)" % total)

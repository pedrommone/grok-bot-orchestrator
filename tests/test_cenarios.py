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
    texto = " ".join(open(os.path.join(RAIZ, arq), encoding="utf-8").read().replace("**", "").split()).lower()
    for t in topicos:
        checar(t.lower() in texto, "entrevista: '%s' ausente em %s" % (t, arq))

# Os mesmos casos valem para o exemplo em PT-BR e para o da versão em inglês (papéis em inglês).
bases = [("pt", json.load(open(os.path.join(RAIZ, ent["mapa_exemplo"]), encoding="utf-8"))),
         ("en", json.load(open(os.path.join(RAIZ, ent["mapa_exemplo_en"]), encoding="utf-8")))]
with tempfile.TemporaryDirectory() as tmp:
    for (idioma, base), caso in [(b, c) for b in bases for c in ent["casos_mapa"]]:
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
            papel = p["remover_infra_en"] if idioma == "en" else p["remover_infra"]
            m["infraestrutura"] = [b for b in m["infraestrutura"] if b["papel"] != papel]
        if "duplicar_nome" in p:
            sec, i, _ = p["duplicar_nome"]
            m[sec][i]["nome"] = m[sec][0]["nome"]  # repete o nome do primeiro perfil, em qualquer idioma
        arq = os.path.join(tmp, "mapa.json")
        json.dump(m, open(arq, "w", encoding="utf-8"), ensure_ascii=False)
        rc, out, err = rodar([os.path.join(FERR, "mapa.py"), "validar", "--mapa", arq])
        res = json.loads(out)
        checar(res["valido"] == caso["valido"], "mapa %s '%s': valido=%s, erros=%s" % (idioma, caso["nome"], res["valido"], res["erros"]))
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

# ---- registro e memória: duas planilhas, retry, lock, OneDrive, cobertura -------
# Modelo de referência das regras da skill registro-e-memoria (não é ferramenta do kit).
reg = carregar("registro.json")


class Frota:
    def __init__(self, c):
        self.destino = c["destinos"]
        self.ativos = c["bots_ativos"]
        self.planilhas = {b: {"arquivos": 1 if d == "direto" else 0, "Execucoes": [], "Memorias": []}
                          for b, d in self.destino.items()}
        self.fila, self.seq, self.processados, self.pendencias = [], {}, set(), []
        self.inacessivel, self.lock, self.checkpoint = set(), {}, set()

    def enfileirar(self, bot, rid, resultado, resumo):
        if not any(f["registro_id"] == rid for f in self.fila):
            self.fila.append({"registro_id": rid, "bot": bot, "estado": "pendente",
                              "linha": {"registro_id": rid, "resultado": resultado, "resumo": resumo}})
        return rid

    def registrar(self, bot, execucao, resultado, resumo=""):
        n = self.seq[(bot, execucao)] = self.seq.get((bot, execucao), 0) + 1
        return self.enfileirar(bot, rid := "%s:%s#%d" % (bot, execucao, n), resultado, resumo) and rid

    def sincronizar(self, bot, perder_confirmacao=False):
        d, pl = self.destino[bot], self.planilhas[bot]
        if d == "upload_apenas":
            pl["arquivos"] = 1  # criação única; atualização vira modo assistido, sem cópias
            return "ASSISTIDO", 0
        if d in ("bloqueado", "ausente"):
            return "BLOQUEADO", 0
        if bot in self.inacessivel:
            return "INDISPONIVEL", 0
        trava = self.lock.get(bot)
        if trava:
            if trava["pulso_min"] > 30 and not trava["escritor_ativo"]:
                del self.lock[bot]
            else:
                return "LOCK_OCUPADO", 0
        ids = {r["registro_id"] for r in pl["Execucoes"]}
        for f in [f for f in self.fila if f["bot"] == bot and f["estado"] == "pendente"]:
            if f["registro_id"] not in ids:
                linha = dict(f["linha"])
                if linha["resumo"][:1] in "=+-@":
                    linha["resumo"] = "'" + linha["resumo"]
                pl["Execucoes"].append(linha)
        if perder_confirmacao:
            return "DIRETO", 0
        relidos = {r["registro_id"] for r in pl["Execucoes"]}
        n = 0
        for f in self.fila:
            if f["bot"] == bot and f["estado"] == "pendente" and f["registro_id"] in relidos:
                f["estado"], n = "sincronizado", n + 1
        return "DIRETO", n

    def aprender(self, tmp, autorizacao, atividade_sem_registro=()):
        res = {"sem_cobertura": [], "parcial": [], "checkpoint_avancou": [], "propostas": {}, "novos": []}
        for bot in self.ativos:
            linhas = {f["registro_id"]: f["linha"] for f in self.fila if f["bot"] == bot}
            planilha_ok = self.destino[bot] == "direto" and bot not in self.inacessivel
            if planilha_ok:
                linhas.update({r["registro_id"]: r for r in self.planilhas[bot]["Execucoes"]})
            if not linhas and bot in atividade_sem_registro:
                res["sem_cobertura"].append(bot)
                continue
            for rid in sorted(set(linhas) - self.processados):  # sem filtro por data
                res["novos"].append(rid)
                if linhas[rid]["resultado"] == "correcao":
                    prop = dict(reg_base_proposta, id=rid, alvo=bot, mudanca=linhas[rid]["resumo"],
                                origem={"tipo": "correcao_confirmada", "evidencia": [rid], "confirmado_por": "cliente"})
                    pa, aa = os.path.join(tmp, "rp.json"), os.path.join(tmp, "ra.json")
                    json.dump(prop, open(pa, "w", encoding="utf-8"), ensure_ascii=False)
                    json.dump(autorizacao, open(aa, "w", encoding="utf-8"), ensure_ascii=False)
                    _, out, _ = rodar([os.path.join(FERR, "melhoria.py"), "avaliar", "--proposta", pa, "--autorizacao", aa])
                    decisao = json.loads(out)["decisao"]
                    res["propostas"][rid] = decisao
                    if decisao in ("AUTO_APLICAR", "JA_AUTORIZADA"):
                        self.pendencias.append({"proposta": rid, "bot": bot, "regra": linhas[rid]["resumo"]})
                self.processados.add(rid)
            if self.destino[bot] == "direto" and bot in self.inacessivel:
                res["parcial"].append(bot)
            else:
                self.checkpoint.add(bot)
                res["checkpoint_avancou"].append(bot)
        return res

    def memoria_vigente(self, bot, proposta):
        return any(m["status"] == "vigente" and m.get("link_mudanca") == proposta for m in self.planilhas[bot]["Memorias"])


reg_base_proposta = {k: v for k, v in mel["base"].items() if k not in ("id", "alvo", "mudanca", "origem")}
with tempfile.TemporaryDirectory() as tmp:
    fr = Frota(reg)
    for i, p in enumerate(reg["passos"], 1):
        a, e, rot = p["acao"], p.get("esperado", {}), "registro passo %d (%s)" % (i, p["acao"])
        if a == "carga_inicial":
            for fonte in p["fontes"]:
                fr.enfileirar(p["bot"], "%s:hist:%s" % (p["bot"], fonte), "parcial", "resultado não registrado na fonte")
            mems = fr.planilhas[p["bot"]]["Memorias"]
            for m in p["memorias_existentes"]:
                if not any(x["conteudo"] == m for x in mems):
                    mems.append({"conteudo": m, "status": "vigente", "fonte": "memoria_existente"})
            fr.sincronizar(p["bot"])
            checar(len(fr.planilhas[p["bot"]]["Execucoes"]) == e["linhas"], "%s: linhas" % rot)
            checar(sum(m["status"] == "vigente" for m in mems) == e["memorias_vigentes"], "%s: memórias" % rot)
        elif a == "registrar":
            rid = fr.registrar(p["bot"], p["execucao"], p["resultado"], p.get("resumo", ""))
            checar(rid == e["registro_id"], "%s: %s" % (rot, rid))
        elif a in ("sincronizar", "lock_ocupado"):
            if a == "lock_ocupado":
                fr.lock[p["bot"]] = {"pulso_min": p["pulso_min"], "escritor_ativo": p["escritor_ativo"]}
            if p.get("registrar_antes"):
                fr.registrar(p["bot"], "TESTE", "concluido", "linha fictícia")
            for _ in range(p.get("repetir", 1)):
                modo, n = fr.sincronizar(p["bot"], p.get("perder_confirmacao", False))
            checar(modo == e["modo"] and n == e["sincronizados"], "%s: modo=%s sincronizados=%d" % (rot, modo, n))
            if "linhas" in e:
                checar(len(fr.planilhas[p["bot"]]["Execucoes"]) == e["linhas"], "%s: linhas=%d" % (rot, len(fr.planilhas[p["bot"]]["Execucoes"])))
            if "arquivos" in e:
                checar(fr.planilhas[p["bot"]]["arquivos"] == e["arquivos"], "%s: arquivos" % rot)
            if "pendentes" in e:
                checar(sum(f["estado"] == "pendente" for f in fr.fila if f["bot"] == p["bot"]) == e["pendentes"], "%s: pendentes" % rot)
        elif a == "conferir_literal":
            linha = [r for r in fr.planilhas[p["bot"]]["Execucoes"] if r["registro_id"] == p["registro_id"]][0]
            checar(linha["resumo"] == e["resumo"], "%s: %r" % (rot, linha["resumo"]))
        elif a == "inacessivel":
            (fr.inacessivel.add if p["valor"] else fr.inacessivel.discard)(p["bot"])
        elif a == "linha_tardia":
            fr.planilhas[p["bot"]]["Execucoes"].append({"registro_id": p["registro_id"], "resultado": p["resultado"], "resumo": "evento antigo registrado por outro escritor"})
        elif a == "aprender":
            r = fr.aprender(tmp, mel["autorizacao"], p.get("atividade_sem_registro", ()))
            for chave in ("sem_cobertura", "parcial", "checkpoint_avancou", "propostas"):
                if chave in e:
                    checar(r[chave] == e[chave], "%s: %s=%s" % (rot, chave, r[chave]))
            if "novos_processados" in e:
                checar(r["novos"] == e["novos_processados"], "%s: novos=%s" % (rot, r["novos"]))
            checar(len(fr.pendencias) == e["pendencias"], "%s: pendências=%d" % (rot, len(fr.pendencias)))
            if "memoria_vigente" in e:
                checar(fr.memoria_vigente("bot-a", "bot-a:T3#1") == e["memoria_vigente"], "%s: memória antes do teste" % rot)
        elif a == "retorno_teste":
            pend = [x for x in fr.pendencias if x["proposta"] == p["proposta"]][0]
            fr.pendencias.remove(pend)
            fr.planilhas[p["bot"]]["Memorias"].append({"conteudo": pend["regra"], "status": "vigente", "link_mudanca": p["proposta"]})
            checar(len(fr.pendencias) == e["pendencias"] and fr.memoria_vigente(p["bot"], p["proposta"]) == e["memoria_vigente"], rot)
        elif a == "consultar":
            vig = [m["conteudo"] for m in fr.planilhas[p["bot"]]["Memorias"] if m["status"] == "vigente"]
            checar(any(e["contem"] in v for v in vig), "%s: %s" % (rot, vig))
    for b, pl in fr.planilhas.items():
        ids = [r["registro_id"] for r in pl["Execucoes"]]
        checar(len(ids) == len(set(ids)), "registro: duplicata na planilha de %s" % b)
        checar(pl["arquivos"] <= 1, "registro: mais de uma planilha para %s" % b)

if falhas:
    print("test_cenarios: %d de %d checagens falharam" % (len(falhas), total))
    for f in falhas:
        print(" -", f)
    sys.exit(1)
print("test_cenarios: OK (%d checagens: entrevista/mapa, handoff/replay, melhoria, registro/memória)" % total)

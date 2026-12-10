#!/usr/bin/env python3
"""Livro-razão de handoffs assíncronos entre bots (somente biblioteca padrão).

Cada bot mantém (ou compartilha em /workspace) um arquivo JSONL. O script decide,
de forma determinística, o que fazer com cada mensagem recebida, para que
replays, ecos e respostas duplicadas não gerem trabalho repetido nem loops.

Comandos:
  handoff.py --livro ARQ novo --de A --para B --etapa E --objetivo TEXTO [--raiz ID] [--saltos N]
  handoff.py --livro ARQ receber --bot B [--mensagem ARQ_JSON]   (lê stdin se omitido)
  handoff.py --livro ARQ encaminhar --bot B --id ID --para C
  handoff.py --livro ARQ estado [--id ID]

Mensagem (JSON):
  {"id": "HO-...", "tipo": "pedido|resposta|status|falha", "de": "...", "para": "...",
   "etapa": "...", "dono_etapa": "...", "correlacao": "HO-... (resposta/status/falha)",
   "raiz": "HO-... (handoff de origem)", "saltos": 0, "conteudo": "...",
   "evidencia": ["link ou arquivo"]}
"""
import argparse
import datetime as dt
import json
import os
import secrets
import sys

MAX_SALTOS = 3
TIPOS = {"pedido", "resposta", "status", "falha"}
OBRIGATORIOS = {
    "pedido": ["id", "tipo", "de", "para", "etapa", "dono_etapa"],
    "resposta": ["id", "tipo", "de", "para", "correlacao"],
    "status": ["id", "tipo", "de", "para", "correlacao"],
    "falha": ["id", "tipo", "de", "para", "correlacao"],
}


def agora():
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def ler(livro):
    if not os.path.exists(livro):
        return []
    with open(livro, encoding="utf-8") as f:
        return [json.loads(l) for l in f if l.strip()]


def gravar(livro, registro):
    os.makedirs(os.path.dirname(os.path.abspath(livro)), exist_ok=True)
    with open(livro, "a", encoding="utf-8") as f:
        f.write(json.dumps(registro, ensure_ascii=False, sort_keys=True) + "\n")


def pedidos(regs):
    """Último estado conhecido de cada pedido, por id."""
    estado = {}
    for r in regs:
        m = r["mensagem"]
        if m["tipo"] == "pedido" and r["decisao"] in ("ENVIADO", "PROCESSAR"):
            estado[m["id"]] = {"mensagem": m, "estado": "aberto", "evidencia": []}
        elif r["decisao"] in ("RESPOSTA_CORRELACIONADA", "FALHA_CORRELACIONADA", "STATUS_ATUALIZADO", "PENDENTE_EVIDENCIA"):
            alvo = estado.get(m.get("correlacao"))
            if alvo:
                alvo["estado"] = r["novo_estado"]
                alvo["evidencia"] = m.get("evidencia") or alvo["evidencia"]
    return estado


def decidir(regs, bot, m):
    """Retorna (decisao, motivo, novo_estado)."""
    tipo = m.get("tipo")
    if tipo not in TIPOS:
        return "REJEITAR_INVALIDA", "tipo ausente ou desconhecido", None
    faltando = [c for c in OBRIGATORIOS[tipo] if not m.get(c)]
    if faltando:
        return "REJEITAR_INVALIDA", "campos obrigatórios ausentes: " + ", ".join(faltando), None
    if m["de"] == bot:
        return "ECO_IGNORAR", "mensagem emitida por este mesmo bot", None
    if m["para"] != bot:
        return "NAO_E_DESTINATARIO", "destinatário é " + m["para"], None
    for r in regs:
        v = r["mensagem"]
        if v.get("id") == m["id"] and v.get("tipo") == tipo and v.get("de") == m["de"] and r.get("bot") == bot:
            return "DUPLICADA_IGNORAR", "id já recebido em " + r["em"], None
    abertos = pedidos(regs)
    if tipo == "pedido":
        if m["dono_etapa"] != m["para"]:
            return "CONFLITO_DONO", "o dono da etapa deve ser o destinatário", None
        if int(m.get("saltos", 0)) > MAX_SALTOS:
            return "LIMITE_SALTOS_ESCALAR", "mais de %d saltos: devolver ao coordenador" % MAX_SALTOS, None
        raiz = m.get("raiz") or m["id"]
        for pid, p in abertos.items():
            pm = p["mensagem"]
            if (pm.get("raiz") or pid) == raiz and pm["para"] == m["de"] and pm["de"] == bot and p["estado"] == "aberto" \
                    and pm["etapa"] == m["etapa"]:
                return "LOOP_DEVOLVER", "o pedido voltaria para quem o enviou na mesma etapa", None
            if (pm.get("raiz") or pid) == raiz and pm["etapa"] == m["etapa"] and p["estado"] == "aberto" \
                    and pm["dono_etapa"] != m["dono_etapa"]:
                return "CONFLITO_DONO", "etapa '%s' já tem dono: %s" % (m["etapa"], pm["dono_etapa"]), None
        return "PROCESSAR", "pedido novo com dono único", "aberto"
    alvo = abertos.get(m["correlacao"])
    if not alvo or alvo["mensagem"]["de"] != bot:
        return "RESPOSTA_ORFA_IGNORAR", "correlação não corresponde a pedido enviado por este bot", None
    if alvo["estado"] in ("concluido", "falhou"):
        return "DUPLICADA_IGNORAR", "pedido %s já encerrado como %s" % (m["correlacao"], alvo["estado"]), None
    if tipo == "status":
        return "STATUS_ATUALIZADO", "status registrado; não responder ao status", "em_andamento"
    if tipo == "falha":
        return "FALHA_CORRELACIONADA", "falha registrada; decidir nova tentativa ou escalar", "falhou"
    if not m.get("evidencia"):
        return "PENDENTE_EVIDENCIA", "resposta sem evidência: pedir evidência, não dar como concluído", "aguardando_evidencia"
    return "RESPOSTA_CORRELACIONADA", "resposta correlacionada com evidência; consolidar, não reencaminhar", "concluido"


def cmd_novo(a):
    regs = ler(a.livro)
    hid = "HO-%s-%s" % (dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d"), secrets.token_hex(3))
    m = {"id": hid, "tipo": "pedido", "de": a.de, "para": a.para, "etapa": a.etapa,
         "dono_etapa": a.para, "raiz": a.raiz or hid, "saltos": a.saltos,
         "conteudo": a.objetivo, "evidencia": []}
    decisao = "ENVIADO"
    if a.saltos > MAX_SALTOS:
        decisao = "LIMITE_SALTOS_ESCALAR"
    gravar(a.livro, {"em": agora(), "bot": a.de, "decisao": decisao, "motivo": "pedido criado",
                     "novo_estado": "aberto", "mensagem": m})
    print(json.dumps({"decisao": decisao, "mensagem": m}, ensure_ascii=False, indent=2))
    return 0 if decisao == "ENVIADO" else 1


def cmd_receber(a):
    bruto = open(a.mensagem, encoding="utf-8").read() if a.mensagem else sys.stdin.read()
    try:
        m = json.loads(bruto)
    except json.JSONDecodeError as e:
        print(json.dumps({"decisao": "REJEITAR_INVALIDA", "motivo": "JSON inválido: %s" % e}, ensure_ascii=False))
        return 1
    regs = ler(a.livro)
    decisao, motivo, novo = decidir(regs, a.bot, m)
    if decisao not in ("ECO_IGNORAR", "DUPLICADA_IGNORAR", "NAO_E_DESTINATARIO", "REJEITAR_INVALIDA"):
        gravar(a.livro, {"em": agora(), "bot": a.bot, "decisao": decisao, "motivo": motivo,
                         "novo_estado": novo, "mensagem": m})
    print(json.dumps({"decisao": decisao, "motivo": motivo, "estado": novo, "id": m.get("id")}, ensure_ascii=False))
    return 0


def cmd_encaminhar(a):
    regs = ler(a.livro)
    origem = None
    for r in regs:
        if r["mensagem"].get("id") == a.id:
            origem = r["mensagem"]
    if origem is None:
        print(json.dumps({"decisao": "BLOQUEADO", "motivo": "id desconhecido"}, ensure_ascii=False))
        return 1
    if origem["tipo"] != "pedido":
        print(json.dumps({"decisao": "BLOQUEADO", "motivo": "respostas, status e falhas não são reencaminhados; consolide e responda a quem pediu"}, ensure_ascii=False))
        return 1
    saltos = int(origem.get("saltos", 0)) + 1
    if saltos > MAX_SALTOS:
        print(json.dumps({"decisao": "LIMITE_SALTOS_ESCALAR", "motivo": "devolver ao coordenador"}, ensure_ascii=False))
        return 1
    ns = argparse.Namespace(livro=a.livro, de=a.bot, para=a.para, etapa=origem["etapa"],
                            objetivo=origem.get("conteudo", ""), raiz=origem.get("raiz") or origem["id"], saltos=saltos)
    return cmd_novo(ns)


def cmd_estado(a):
    est = pedidos(ler(a.livro))
    if a.id:
        est = {k: v for k, v in est.items() if k == a.id}
    saida = [{"id": k, "etapa": v["mensagem"]["etapa"], "de": v["mensagem"]["de"], "para": v["mensagem"]["para"],
              "estado": v["estado"], "evidencia": v["evidencia"]} for k, v in est.items()]
    print(json.dumps(saida, ensure_ascii=False, indent=2))
    return 0


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--livro", required=True)
    sub = p.add_subparsers(dest="cmd", required=True)
    n = sub.add_parser("novo")
    n.add_argument("--de", required=True)
    n.add_argument("--para", required=True)
    n.add_argument("--etapa", required=True)
    n.add_argument("--objetivo", required=True)
    n.add_argument("--raiz")
    n.add_argument("--saltos", type=int, default=0)
    r = sub.add_parser("receber")
    r.add_argument("--bot", required=True)
    r.add_argument("--mensagem")
    e = sub.add_parser("encaminhar")
    e.add_argument("--bot", required=True)
    e.add_argument("--id", required=True)
    e.add_argument("--para", required=True)
    s = sub.add_parser("estado")
    s.add_argument("--id")
    a = p.parse_args(argv)
    return {"novo": cmd_novo, "receber": cmd_receber, "encaminhar": cmd_encaminhar, "estado": cmd_estado}[a.cmd](a)


if __name__ == "__main__":
    sys.exit(main())

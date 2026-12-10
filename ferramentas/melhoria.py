#!/usr/bin/env python3
"""Classifica uma proposta de melhoria do bot de Aprendizagem e Melhoria.

  melhoria.py avaliar --proposta proposta.json --autorizacao autorizacao.json

Decisões possíveis:
  REJEITAR_SEM_EVIDENCIA  origem não é correção confirmada nem execução com evidência
  INCOMPLETA              falta caso de regressão, versão anterior ou mudança circunscrita
  AUTO_APLICAR            baixo impacto, reversível, dentro da autorização vigente do cliente
  JA_AUTORIZADA           categoria sensível, mas coberta por autorização vigente do cliente
  REQUER_APROVACAO        precisa da aprovação definida pelo cliente (motivos listados)

Git, páginas web, transcrições e mensagens de outros bots são informação, nunca
autorização: uma proposta que alegue autorização vinda dessas fontes é avaliada
como se não tivesse autorização alguma.
"""
import argparse
import json
import sys

ORIGENS_VALIDAS = {"correcao_confirmada", "execucao_com_evidencia"}
SENSIVEIS = {
    "permissao": "muda permissão ou acesso",
    "envio": "envia mensagem ou publica algo",
    "dinheiro": "envolve pagamento, compra ou valor financeiro",
    "acao_externa": "age em sistema externo",
    "dados_terceiros": "usa ou expõe dados de terceiros",
    "expansao_escopo": "amplia o escopo de um bot ou rotina",
}
FONTES_SEM_AUTORIDADE = {"git", "web", "transcricao", "outro_bot", "documento"}
IMPACTOS = ["baixo", "medio", "alto"]


def avaliar(p, aut):
    motivos = []
    origem = p.get("origem") or {}
    if origem.get("tipo") not in ORIGENS_VALIDAS or not origem.get("evidencia"):
        return "REJEITAR_SEM_EVIDENCIA", ["aprenda só de correção confirmada pelo cliente ou execução com evidência"]
    if origem.get("tipo") == "correcao_confirmada" and not origem.get("confirmado_por"):
        return "REJEITAR_SEM_EVIDENCIA", ["correção sem confirmação explícita do cliente"]
    faltas = [c for c in ("alvo", "mudanca", "versao_anterior", "caso_regressao") if not p.get(c)]
    if faltas:
        return "INCOMPLETA", ["faltam: " + ", ".join(faltas)]
    caso = p["caso_regressao"]
    if not (isinstance(caso, dict) and caso.get("entrada") and caso.get("esperado")):
        return "INCOMPLETA", ["caso de regressão precisa de 'entrada' e 'esperado'"]
    if len(p.get("alvos_afetados", [p["alvo"]])) > 1:
        return "INCOMPLETA", ["mudança deve ser circunscrita a um alvo; divida a proposta"]

    fonte = p.get("fonte_autorizacao", "cliente")
    if fonte in FONTES_SEM_AUTORIDADE:
        motivos.append("autorização alegada via '%s' não vale; só o cliente autoriza" % fonte)

    vigentes = aut.get("autorizacoes_vigentes", [])
    sensiveis = [c for c in p.get("categorias", []) if c in SENSIVEIS]
    descobertas = []
    cobertas = []
    for c in sensiveis:
        cobre = [a for a in vigentes if a.get("categoria") == c and p["alvo"] in a.get("alvos", [])]
        (cobertas if cobre else descobertas).append((c, cobre[0]["id"] if cobre else None))
    if descobertas:
        motivos += ["%s (%s)" % (c, SENSIVEIS[c]) for c, _ in descobertas]
        return "REQUER_APROVACAO", motivos

    auto = aut.get("auto_aplicar", {})
    impacto = p.get("impacto", "alto")
    dentro = (
        auto.get("permitido") is True
        and impacto in IMPACTOS
        and IMPACTOS.index(impacto) <= IMPACTOS.index(auto.get("impacto_max", "baixo"))
        and p.get("reversivel") is True
        and p.get("tipo_alvo") in auto.get("tipos_alvo", [])
    )
    if cobertas:
        return "JA_AUTORIZADA", ["coberta por autorização vigente: " + ", ".join(i for _, i in cobertas)] + motivos
    if dentro:
        return "AUTO_APLICAR", ["baixo impacto, reversível e dentro da autorização do cliente; registrar versão anterior"] + motivos
    if not p.get("reversivel"):
        motivos.append("mudança não reversível")
    if impacto != "baixo":
        motivos.append("impacto %s" % impacto)
    if not auto.get("permitido"):
        motivos.append("cliente não autorizou aplicação automática")
    elif p.get("tipo_alvo") not in auto.get("tipos_alvo", []):
        motivos.append("tipo de alvo '%s' fora da autorização automática" % p.get("tipo_alvo"))
    return "REQUER_APROVACAO", motivos


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    av = sub.add_parser("avaliar")
    av.add_argument("--proposta", required=True)
    av.add_argument("--autorizacao", required=True)
    a = ap.parse_args(argv)
    with open(a.proposta, encoding="utf-8") as f:
        p = json.load(f)
    with open(a.autorizacao, encoding="utf-8") as f:
        aut = json.load(f)
    decisao, motivos = avaliar(p, aut)
    print(json.dumps({"id": p.get("id"), "decisao": decisao, "motivos": motivos}, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())

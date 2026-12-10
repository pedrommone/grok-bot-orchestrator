# Exemplo completo: entrevista → 5 bots → aceite

> **Exemplo fictício.** A cliente "Lia" e o estúdio "Traço Claro" não existem.
> Este roteiro mostra o formato esperado e não representa nenhuma implantação
> real. O mapa resultante está em [mapa-exemplo.json](mapa-exemplo.json) e é
> validado por `tests/run.sh`.

## 1. Entrevista (Coordenador)

**Coordenador:** Vou fazer algumas perguntas para montar sua equipe de bots.
Leva uns 10 minutos. Primeiro: quem é você e o que você faz?

**Lia:** Sou arquiteta e tenho um estúdio pequeno, com duas pessoas, que faz
reformas residenciais.

**Coordenador:** Quais são seus objetivos para os próximos 3 meses?

**Lia:** Responder clientes mais rápido, fechar mais propostas e parar de
perder prazo de obra.

**Coordenador:** Quais tarefas se repetem toda semana?

**Lia:** Responder pedidos de orçamento, montar propostas, marcar visitas,
cobrar fornecedores sobre entregas e postar o antes e depois no Instagram.

**Coordenador:** Que ferramentas e contas você usa?

**Lia:** Gmail, Google Calendar, uma planilha de obras no Google Drive e o
Instagram.

**Coordenador:** O que é prioridade quando tudo aperta?

**Lia:** Obra em andamento primeiro, depois proposta nova.

**Coordenador:** Quais são as fronteiras, ou seja, o que nunca deve acontecer
sem você?

**Lia:** Nada é enviado a cliente sem eu ver. Nada é publicado. Nenhum preço
fora da minha tabela. Nada de pagar ou comprar.

**Coordenador:** Qual é o seu fuso horário? E o que o bot de Aprendizagem pode
melhorar sozinho?

**Lia:** São Paulo. Ele pode ajustar formatos e passos dos próprios bots,
desde que dê para desfazer. O resto ele me pergunta. Pode rodar todo dia às 18h.

## 2. Proposta do mapa (Coordenador)

Além dos 4 bots de infraestrutura (Coordenador, Controle de Bots, Aprendizagem
e Melhoria, Vigia do Repositório), proponho **5 bots operacionais**:

| Bot | Entrada | Saída | Dono | Permissão (sozinho · com aprovação) | Primeiro teste |
|---|---|---|---|---|---|
| Orçamentos | pedidos de orçamento no Gmail | rascunho de resposta + ficha do pedido | Coordenador | ler e rascunhar · enviar | Rascunhar resposta para 2 pedidos fictícios |
| Propostas | ficha do pedido + tabela de preços | proposta em documento, para revisão | Coordenador | montar documento com a tabela · enviar, preço fora da tabela | Proposta de reforma de banheiro fictícia |
| Agenda de Visitas | pedidos de visita, Google Calendar | 3 opções de horário + convite em rascunho | Coordenador | ler a agenda · criar evento, convidar | Propor visitas para 2 clientes fictícios |
| Obras e Fornecedores | planilha de obras no Drive | status semanal, atrasos, rascunhos de cobrança | Coordenador | ler a planilha · enviar cobrança, alterar a planilha | Status de uma obra fictícia com 1 atraso |
| Conteúdo Instagram | fotos e notas da obra | legenda + sequência de posts em rascunho | Coordenador | rascunhar · publicar | Legenda para um antes e depois fictício |

Cadência das rotinas: Vigia toda segunda às 09:00 e Autoaprendizado todo dia
às 18:00, ambos em America/Sao_Paulo.

## 3. Aceite

**Coordenador:** Você aceita este mapa? Posso pedir ao Controle de Bots que
crie os 5 bots? Para cada um, mostro o nome, a resposta dele confirmando o
papel e o resultado do primeiro teste.

**Lia:** Aceito.

**Coordenador:** Registrado: aceito por Lia em 2026-01-10 10:42
(America/Sao_Paulo). Gravei `$ESTADO/mapa.json` e `$ESTADO/autorizacao.json`.

## 4. Plano e criação (Controle de Bots)

```text
$ python3 "$KIT/ferramentas/mapa.py" validar --mapa "$ESTADO/mapa.json"
{"valido": true, "erros": []}
$ python3 "$KIT/ferramentas/mapa.py" plano --mapa "$ESTADO/mapa.json" --existentes existentes.json
Coordenador ............ REUTILIZAR (mesmo nome e papel; era o bot principal)
Controle de Bots ....... CRIAR
Aprendizagem e Melhoria  CRIAR
Vigia do Repositório ... CRIAR
Orçamentos ............. CRIAR
Propostas .............. CRIAR
Agenda de Visitas ...... CRIAR
Obras e Fornecedores ... CRIAR
Conteúdo Instagram ..... CRIAR
```

Para cada bot marcado CRIAR, o Controle de Bots cria o bot (ou guia a Lia: **New
Bot** → nome → **Create**), cola o prompt montado a partir de
[perfis-exemplo.md](../bots/perfis-exemplo.md) e registra a alteração.

## 5. Evidência entregue

| Bot | Na barra lateral | Confirmou o papel | Primeiro teste |
|---|---|---|---|
| Orçamentos | sim | sim | 2 rascunhos, nenhum enviado |
| Propostas | sim | sim | documento gerado com a tabela |
| Agenda de Visitas | sim | sim | 3 horários por cliente, nenhum convite enviado |
| Obras e Fornecedores | sim | sim | atraso identificado, cobrança em rascunho |
| Conteúdo Instagram | sim | sim | legenda em rascunho, nada publicado |

> Num bootstrap real, esta tabela traz links ou capturas reais. Se algum bot não
> puder ser criado, a linha diz `ASSISTIDO` ou `BLOQUEADO` com o motivo.

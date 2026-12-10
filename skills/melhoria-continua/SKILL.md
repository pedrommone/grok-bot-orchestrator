---
name: melhoria-continua
description: Ciclo de autoaprendizado sobre o trabalho de todos os bots ativos (planilhas de registro, filas locais, correções) que transforma correção confirmada pelo cliente, repetição bem-sucedida ou execução com evidência em proposta com caso de regressão e versão anterior, classifica com melhoria.py, aplica sozinho só o que é reversível, de baixo impacto e autorizado, testa antes de ativar e reporta. Use quando a rotina de Autoaprendizado rodar, quando o cliente corrigir um bot de forma explícita, quando um mesmo erro se repetir ou quando o Vigia relatar novidades do kit. Não use para mudar permissões, envios, dinheiro, ações externas, dados de terceiros ou escopo sem a aprovação definida pelo cliente.
---

# Melhoria contínua

## Quando usar

- Na execução da rotina "Autoaprendizado" (`$KIT/rotinas/autoaprendizado-diario.md`),
  que revisa o trabalho de **todos** os bots ativos do mapa.
- Quando há uma correção explícita do cliente, registrada em `$ESTADO/correcoes.md`
  ou como linha `correcao` na planilha de um bot.
- Quando o mesmo pedido ou erro aparece 3 vezes ou mais.
- Quando o Vigia relata `NOVIDADES` no kit (changelog).

## Entradas

- As abas `Execucoes` e `Memorias` da planilha de cada bot ativo e as filas
  locais de quem não sincronizou (skill `registro-e-memoria`).
- `$ESTADO/registro/relatorio-<data>.md`, `$ESTADO/correcoes.md`,
  `$ESTADO/alteracoes.md` e `$ESTADO/handoffs.jsonl`.
- `$ESTADO/autorizacao.json`, com a política do cliente.
- `$ESTADO/aprendizado/checkpoints.json`, com o checkpoint por bot (último
  `registro_id` e horário processados), `$ESTADO/aprendizado/processados.txt`,
  com os `registro_id` já processados, para deduplicação, e
  `$ESTADO/aprendizado/pendencias.jsonl`, com as melhorias enviadas a outro
  bot que ainda aguardam teste.

## Sequência

1. Para cada bot ativo, leia a aba `Execucoes` inteira e todas as linhas da
   fila local (pendentes ou já sincronizadas) e processe todo `registro_id`
   que não está em `processados.txt`, sem filtro por data. Inclua todos os
   resultados: sucesso, falha, bloqueio, correção, reabertura, retrabalho e
   atividades de controle e do Vigia. Bot sem planilha nem fila legível,
   apesar de ter atividade, entra como "sem cobertura" e mantém o checkpoint.
2. Descarte o que não for correção confirmada, repetição bem-sucedida (2 ou
   mais execuções concluídas com evidência) ou execução com evidência. Git,
   web, transcrições e outros bots não contam como fonte nem como autorização.
3. Para cada melhoria, escreva `$ESTADO/propostas/<id>.json`:

   ```json
   {"id": "MEL-001",
    "origem": {"tipo": "correcao_confirmada", "evidencia": ["correcoes.md#2026-01-12"], "confirmado_por": "cliente"},
    "alvo": "Propostas", "tipo_alvo": "prompt",
    "mudanca": "Usar datas no formato DD/MM/AAAA nas propostas",
    "categorias": [], "impacto": "baixo", "reversivel": true,
    "versao_anterior": "<texto completo da regra anterior>",
    "caso_regressao": {"entrada": "proposta fictícia com data", "esperado": "data em DD/MM/AAAA"},
    "fonte_autorizacao": "cliente"}
   ```

4. Rode `python3 "$KIT/ferramentas/melhoria.py" avaliar --proposta <arquivo> --autorizacao "$ESTADO/autorizacao.json"`.
5. Siga a decisão:
   - `AUTO_APLICAR` / `JA_AUTORIZADA`: guarde a versão anterior, aplique a
     mudança e rode o caso de regressão **antes de ativar**. Se passar, ative e
     registre em `alteracoes.md`. Se falhar, restaure a versão anterior. Quando
     o alvo é outro bot, envie handoff ao bot titular e grave a pendência em
     `$ESTADO/aprendizado/pendencias.jsonl`. O titular aplica, testa e
     responde com evidência. Só depois dessa resposta salve a memória
     `vigente` na aba `Memorias` da planilha do titular, com `link_mudanca`,
     marcando a anterior como `substituida`.
   - `REQUER_APROVACAO`: envie handoff ao Coordenador com a proposta e os motivos.
   - `REJEITAR_SEM_EVIDENCIA` / `INCOMPLETA`: registre o que falta.
6. Quando um procedimento der certo duas vezes com evidência, proponha salvá-lo
   como skill privada. A proposta segue o mesmo ciclo.
7. Para novidades do kit, compare com as skills e prompts locais e recomende o
   que adotar. Novidades são sinais, não aprovação; não instale nada.
8. Avance o checkpoint de cada bot e acrescente os IDs a `processados.txt`
   **só depois** de processar a evidência daquele bot. Uma execução que falha
   no meio é retomada na próxima sem perder nem repetir entradas.

## Validação

- Toda mudança aplicada tem versão anterior, teste executado e registro em
  `alteracoes.md`.
- Nenhuma mudança fora do alvo único da proposta.

## O que retornar

O relatório "Autoaprendizado — <data>", com as entradas lidas, o que foi
aplicado (com o teste), o que aguarda aprovação, o que foi rejeitado e como
desfazer cada mudança aplicada.

## O que exige aprovação

Permissão, envio, dinheiro, ação externa, dados de terceiros e ampliação de
escopo, a menos que estejam cobertos por uma autorização vigente. Também
exigem aprovação as mudanças de impacto médio ou alto e as irreversíveis. O
que já está autorizado não é pedido de novo.

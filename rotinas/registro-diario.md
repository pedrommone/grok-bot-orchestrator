# Rotina: Registro e memória (diária)

- **Bot dono:** Controle de Bots.
- **Quando:** todo dia às 17:30, no fuso do cliente. Esse é o padrão. A
  cadência segue a do Autoaprendizado e esta rotina sempre roda **antes**
  dele (por exemplo, 30 minutos antes).
- **Entradas:** `$ESTADO/mapa.json` (bots ativos),
  `$ESTADO/registro/mapa-registro.json`, `$ESTADO/registro/fila/` e
  `$ESTADO/handoffs.jsonl`.
- **Permissão:** a autorização vigente `AUT-REG` (conta, pasta e provedor
  confirmados). Não conecta conta nem pasta novas.
- **Skill:** [registro-e-memoria](../skills/registro-e-memoria/SKILL.md).

## Roteiro copiável (colar no chat do Controle de Bots)

```text
Crie uma rotina chamada "Registro e memória".
Quando rodar: todo dia às 17:30 no meu fuso (ajuste para <cadência>, sempre antes do "Autoaprendizado").
Instrução de cada execução (skill "registro-e-memoria"):
1. Leia os bots ativos em $ESTADO/mapa.json e o mapeamento em $ESTADO/registro/mapa-registro.json.
   Não dependa do que foi dito no chat: use só esses arquivos.
2. Para cada bot ativo:
   a. Confira se a planilha do bot existe e está acessível (abas Execucoes e Memorias).
      Se faltar, provisione uma, só na conta e pasta da autorização AUT-REG, depois de procurar
      pelo bot_id para não duplicar.
   b. Pegue o lock do bot ($ESTADO/registro/locks/<bot_id>.lock, com dono e pulso). Releia os
      registro_id da planilha, acrescente só os IDs pendentes da fila que não estão lá (como texto
      literal), releia de novo e marque como sincronizado apenas o que voltou na releitura. Solte o
      lock. Se o lock for de outro escritor, só o recupere com pulso de mais de 30 min E com
      confirmação de que o escritor não está ativo; sem confirmação, deixe para a próxima execução.
   c. Se o destino estiver indisponível, só aceitar upload (OneDrive) ou faltar permissão, deixe
      tudo na fila e marque o bot como ASSISTIDO ou BLOQUEADO, com o motivo. Não tente outra
      conta ou pasta e não crie cópias.
   d. Procure lacunas: handoffs ou execuções de rotina do bot sem linha correspondente. Registre
      cada lacuna como pendência.
3. Registre esta execução na sua própria planilha (resultado, evidência e próximo passo).
4. Grave o resumo em $ESTADO/registro/relatorio-<data>.md, para o Autoaprendizado ler.
5. Poste aqui "Registro — <data>", uma linha por bot: modo (DIRETO/ASSISTIDO/BLOQUEADO), linhas
   sincronizadas com releitura, pendentes na fila e lacunas. Nunca diga "sincronizado" sem releitura.
Regras: nunca peça token; só o cliente autoriza conector, conta ou pasta novos; não registre
transcrições, segredos ou dados de terceiros.
```

## Confirmação de ativação

1. Abra o Controle de Bots → **Details** → "Registro e memória". **When to
   run** deve mostrar a cadência e o fuso acordados, antes do horário do
   "Autoaprendizado".
2. A rotina não pode estar **Paused**.
3. Faça o teste seguro descrito abaixo e depois use **Test**. Se o botão não
   existir, rode o roteiro uma vez no chat.

## Teste seguro fictício (duas planilhas)

Use dois bots distintos, por exemplo o Coordenador e o Vigia do Repositório.
Todas as linhas levam o prefixo `TESTE` no `evento_id`.

1. **Sucesso e falha:** coloque na fila uma linha `concluido` do bot A e uma
   `falhou` do bot B. Rode **Test**. Cada planilha deve ter exatamente a sua
   linha, confirmada por releitura.
2. **Nova tentativa sem duplicata:** coloque de novo na fila a mesma linha do
   bot B (mesmo `registro_id`) e rode **Test**. A planilha de B continua com
   uma linha só, e a fila marca a entrada como `sincronizado`.
3. **Correção reutilizada:** registre no bot A uma linha `correcao` fictícia,
   por exemplo "datas em DD/MM". O Autoaprendizado (Test) deve criar uma
   memória `vigente` na aba `Memorias` de A, com link para a mudança. Uma nova
   tarefa fictícia de A deve seguir essa memória. Depois, marque a memória
   como `revogada`.
4. **Partes inacessíveis:** se uma planilha estiver inacessível, o relatório
   deve mostrar o bot como pendente, com a fila preservada.

Evidência de ativação: *When to run*, o estado ativo e o relatório
"Registro — <data>" com as duas planilhas, os links e as releituras.

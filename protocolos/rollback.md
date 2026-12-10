# Rollback de alterações do cliente

Toda mudança feita pelo kit ou pelos bots na conta do cliente entra em
`$ESTADO/alteracoes.md` **antes** de ser considerada concluída:

```text
## ALT-<data>-<n> — <título>
- Alvo: <bot | skill | rotina | kit | firecrawl>
- Feita por: <bot> · Autorização: <AUTO_APLICAR | JA_AUTORIZADA AUT-xxx | aprovação do cliente em <data>>
- Antes: <texto completo anterior ou "não existia">
- Depois: <texto novo>
- Teste: <caso de regressão e resultado>
- Como desfazer: <passos>
```

## Como desfazer, por tipo

| Alvo | Rollback |
|---|---|
| Prompt ou regra de um bot | No chat do bot: "Substitua a regra X pela versão anterior a seguir: <Antes>. Esqueça a versão nova." Peça que o bot confirme o papel atual. |
| Skill privada | Salve de novo a skill com o texto de "Antes", ou desative-a em *Connect apps → Private skills*. Rode o caso de regressão. |
| Bot criado pelo kit | Prefira **Hide from sidebar**, que mantém memória e histórico. **Delete** é irreversível e apaga memória, rotinas e anexos; só com pedido do cliente. |
| Rotina | **Pause** primeiro. Para voltar a versão, use **Edit** com a instrução anterior. **Delete routine** é irreversível. |
| Versão do kit | `git -C "$KIT" checkout --detach <SHA anterior>` e depois `verificar-origem.sh --esperado <SHA anterior>`. Reimporte só as skills que mudaram entre as versões. |
| Firecrawl local | `bash "$KIT/infra/firecrawl/instalar.sh" --parar --dir <dir>`. Para remover, apague o diretório do kit depois do `--parar`. O instalador nunca toca em stack alheio. |
| Planilha de registro | Não apague linhas: marque a memória como `substituida` ou `revogada`. Uma linha de execução errada recebe uma linha `correcao` com o mesmo `evento_id`. Para trocar de destino, o cliente autoriza a conta e a pasta novas; a planilha antiga fica como histórico, e o mapeamento guarda as duas. |
| Autorização vigente | Remova o item de `autorizacao.json`, avise o Coordenador e registre a revogação. |

## Regras

- Rollback também é uma alteração e entra no registro com o próprio
  ALT-<id>.
- Se não houver "Antes" registrado, não improvise: avise o cliente e peça a
  versão de referência.
- Ações já realizadas fora da conta (mensagem enviada, compra) não se desfazem
  com rollback. Por isso elas dependem de aprovação.

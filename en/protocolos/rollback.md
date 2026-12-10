# Rolling back client changes

Every change made by the kit or the bots in the client's account goes into
`$ESTADO/alteracoes.md` **before** it is considered done:

```text
## ALT-<date>-<n> — <title>
- Target: <bot | skill | routine | kit | firecrawl>
- Done by: <bot> · Authorization: <AUTO_APLICAR | JA_AUTORIZADA AUT-xxx | client approval on <date>>
- Before: <full previous text or "did not exist">
- After: <new text>
- Test: <regression case and result>
- How to undo: <steps>
```

## How to undo, by type

| Target | Rollback |
|---|---|
| A bot's prompt or rule | In the bot's chat: "Replace rule X with the previous version below: <Before>. Forget the new version." Ask the bot to confirm its current role. |
| Private skill | Save the skill again with the "Before" text, or disable it in *Connect apps → Private skills*. Run the regression case. |
| Bot created by the kit | Prefer **Hide from sidebar**, which keeps memory and history. **Delete** is irreversible and erases memory, routines and attachments; only at the client's request. |
| Routine | **Pause** first. To restore a version, use **Edit** with the previous instruction. **Delete routine** is irreversible. |
| Kit version | `git -C "$KIT" checkout --detach <previous SHA>` and then `verificar-origem.sh --esperado <previous SHA>`. Re-import only the skills that changed between versions. |
| Local Firecrawl | `bash "$KIT/infra/firecrawl/instalar.sh" --parar --dir <dir>`. To remove it, delete the kit directory after `--parar`. The installer never touches someone else's stack. |
| Log spreadsheet | Do not delete rows: mark the memory as `substituida` or `revogada`. A wrong run row gets a `correcao` row with the same `evento_id`. To switch destination, the client authorizes the new account and folder; the old spreadsheet stays as history, and the mapping keeps both. |
| Standing authorization | Remove the item from `autorizacao.json`, notify the Coordinator and log the revocation. |

## Rules

- A rollback is also a change and goes into the log with its own
  ALT-<id>.
- If there is no "Before" recorded, do not improvise: tell the client and ask for the
  reference version.
- Actions already carried out outside the account (a message sent, a purchase) cannot be undone
  with a rollback. That is why they depend on approval.

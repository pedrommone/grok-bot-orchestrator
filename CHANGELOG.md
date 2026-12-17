# Changelog

O Vigia do Repositório lê este arquivo e o `VERSION` para relatar novidades.

## 0.4.0

- Novo bot opcional "Proxy de CLI" e skill `proxy-cli`: repassa atividades
  complexas, por handoff, a uma CLI de agente (Claude Code, Codex ou
  Antigravity) instalada na pasta do usuário, sem sudo e com aprovação do
  cliente (`AUT-PROXY`). Modo leitura por padrão, uma pasta por execução em
  `$ESTADO/proxy/`, sessão retomável e conferência antes de responder. O login
  é sempre por código, pelo navegador do próprio cliente.
- BOOTSTRAP: Fase 5b (opcional) para criar o Proxy e ensinar os outros bots a
  delegar.
- Instalações existentes: salve a skill `proxy-cli`. O bot só é criado se o
  cliente quiser.

## 0.3.0

- Removido o Firecrawl local (skill `firecrawl-local`, `infra/firecrawl/`, a
  fase 7 do bootstrap e os testes dele). Ele exigia Docker no computador do
  Grok Bot, que não tem permissão para instalar pacotes ou serviços. O kit não
  pede mais Docker, sudo nem instalação de nada; busca e leitura de páginas
  usam os recursos nativos do Grok Bot. O relatório de conclusão passa a ser a
  fase 7.
- Instalações existentes: desative a skill privada `firecrawl-local`.

## 0.2.0

- Nova skill `registro-e-memoria`: uma planilha por bot (abas Execucoes e
  Memorias) no Google Drive/Sheets ou OneDrive/Excel do cliente, com conta e
  pasta confirmadas pelo cliente (`AUT-REG`), IDs estáveis, fila local, lock
  por bot, texto literal e releitura antes de declarar sincronização. OneDrive
  só com upload ou com bloqueio de admin opera em modo assistido ou bloqueado.
- Nova rotina "Registro e memória" (Controle de Bots), sempre antes do
  Autoaprendizado.
- Autoaprendizado passa a revisar o trabalho de todos os bots ativos, por ID
  não processado e sem filtro por data, com bots sem cobertura e pendência
  durável quando a melhoria é aplicada por outro bot.
- Prompts dos bots e o modelo de perfil incluem o bloco "Registro e memória".
- BOOTSTRAP: Fase 4b (registro), atualização de instalação existente sem
  reinstalar e contagem de skills e rotinas pelo kit, sem número fixo.
- Kit bilíngue: versão completa em inglês em `en/`, com os mesmos caminhos
  relativos. Ferramentas, infraestrutura e testes são compartilhados, e os
  identificadores (arquivos, skills, estados, códigos, abas e colunas) não se
  traduzem. A entrevista pergunta o idioma de trabalho, e `mapa.py` aceita os
  papéis de infraestrutura em inglês.

## 0.1.0

- Primeira versão do kit PT-BR: bootstrap, mapa, prompts dos bots de
  infraestrutura, perfis reutilizáveis, exemplo de entrevista, protocolos de
  handoff, autorização e rollback.
- Rotinas nativas: Vigia semanal e Autoaprendizado diário.
- Skills: onboarding-cliente, handoff-entre-bots, melhoria-continua,
  vigia-do-repositorio, skills-oficiais-anthropic, firecrawl-local.
- Ferramentas: vigia.sh, verificar-origem.sh, handoff.py, melhoria.py, mapa.py.
- Infra: Firecrawl v2.11.162 + SearXNG/Google, só em 127.0.0.1, com busca de
  proveniência comprovada.
- Testes: `tests/run.sh`.

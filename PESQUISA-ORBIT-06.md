# Pesquisa de produtos semelhantes · Orbit 0.6

18 de dezembro de 2026 · Análise das páginas oficiais de seis produtos. A comparação considera recursos documentados. Não houve teste de contas dos concorrentes.

O critério de seleção foi o tempo entre terminar uma tarefa e decidir o próximo passo. Priorizei recursos úteis com várias conversas abertas, compatíveis com o histórico local do Orbit e com baixo risco de disparar ações sem intenção.

## Recursos selecionados

| Prioridade | Referência e recurso | Implementação no Orbit |
| --- | --- | --- |
| 1 | [Codex](https://openai.com/index/introducing-the-codex-app/) reúne os resultados das automações numa fila de revisão. | Em **Atividades → Revisar**, resultados novos e falhas ficam visíveis até a pessoa marcá-los como vistos. O Início mantém as perguntas explícitas em primeiro plano. |
| 2 | [GitHub Copilot](https://docs.github.com/en/copilot/how-tos/copilot-in-your-ide/use-copilot-agents/use-cloud-agent-in-your-ide?tool=vscode) oferece filtros por agente e estado. [Superset](https://docs.superset.sh/recipes/parallel-workstreams) exibe o estado do agente na barra lateral. | Filtros combináveis por pasta, agente e estado, busca por respostas e arquivos, estado e número de arquivos por atividade. A participação dos subagentes também conta. |
| 3 | [GitHub](https://docs.github.com/en/pull-requests/how-tos/review-pull-requests/reviewing-proposed-changes-in-a-pull-request) permite marcar arquivos como vistos. [Conductor](https://www.conductor.build/docs/reference/diff-viewer) permite devolver comentários de revisão ao agente. | Alterações agrupadas por caminho, progresso por arquivo e filtro **Só pendentes**. **Pedir ajuste** acrescenta o caminho e o comentário ao rascunho. A pessoa confere e envia. |
| 4 | [cmux](https://cmux.com/docs/notifications) usa ⇧⌘U para ir à notificação mais recente ainda não lida. | O mesmo atalho percorre os resultados ainda não vistos. Depois dos itens fixados, as falhas têm prioridade. |
| 5 | [VS Code](https://code.visualstudio.com/docs/agents/run/sessions/organize-sessions) organiza sessões por importância e [permite escolher o agente de uma nova sessão](https://code.visualstudio.com/docs/agents/run/sessions/manage-sessions). | Fixar no topo, preservar rascunhos temporários separados e escolher Claude Code, Codex ou seleção automática. |
| 6 | [Superset](https://docs.superset.sh/recipes/race-agents) permite inspecionar separadamente os resultados de agentes trabalhando em paralelo. | Cada subtarefa tem um detalhe expansível com o pedido, estado e resposta. Uma síntese bem-sucedida não apaga a falha de uma subtarefa. |

## Decisões de produto

- **Duas filas.** Uma pergunta sem resposta e um resultado para conferir exigem ações diferentes. Marcar um resultado como visto não responde ao agente, não aprova código e não altera o checklist de arquivos.
- **Revisão por operação.** Se dois agentes editarem o mesmo arquivo, revisar somente o Claude Code não marca as alterações do Codex. Se o arquivo mudar novamente, volta a ficar pendente.
- **Privacidade.** Rascunhos sem envio ficam em memória. Fixação, estado de revisão e IDs das operações vistas acompanham a retenção da atividade. O Orbit não copia repositórios para montar essa lista.
- **Escopo.** As atividades novas são acompanhadas diretamente pelo Orbit. O app não inventa o resultado de sessões importadas nem atribui edições de Terminal sem evidência. O histórico anterior não entra em massa na fila de revisão.

## O que avaliar depois

Os [worktrees do Codex](https://openai.com/index/introducing-the-codex-app/) e os [ambientes separados do Superset](https://docs.superset.sh/recipes/race-agents) são uma boa opção para permitir edições simultâneas com isolamento. A versão 0.6 ainda usava a pasta escolhida. A [versão 0.7](macos/LEITURA-LOCAL.md#git-worktrees) introduziu cópias isoladas, comparação por agente, exportação de patches e remoção de cópias limpas.

O [enfileiramento de mensagens do Codex](https://developers.openai.com/blog/mastering-codex-remote-for-engineering) também é útil. Nesta versão o Orbit preserva os pedidos como rascunhos. O envio posterior automático exigiria definir o que fazer após cancelamento, falha, mudança de pasta ou troca de provedor.

## Como validar a experiência

Com três atividades e dois agentes, verificar se a pessoa encontra uma falha sem abrir todas as conversas, revisa uma edição por agente e prepara um pedido de correção sem copiar caminhos manualmente. Medir o tempo até localizar a falha, quantas conversas foram abertas e se alguma correção foi enviada antes da intenção do usuário. Essas métricas são propostas para uma sessão de teste. Não foi adicionada telemetria.

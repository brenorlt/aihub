# AIHub 0.11 para macOS

Use o app em um Mac com Apple Silicon e macOS 14 ou superior. As versões para Windows e Linux estão em desenvolvimento. Abra o [DMG da beta](https://aihub-livid.vercel.app/#download), arraste AIHub para Aplicativos e ejete o disco. A beta usa uma assinatura local. A Apple ainda não o notarizou e o macOS pode bloquear a abertura.

Para distribuição pública, consulte o [guia de lançamento](../LANCAMENTO.md).

## Gratuidade e café

Todos os recursos do AIHub são gratuitos. O uso de Claude Code e Codex continua sujeito às cotas e aos planos das suas contas.

Escolha **Pagar um café** na barra lateral, nos Ajustes ou na prévia do relatório. Quando o Pix estiver disponível, escaneie o QR Code ou clique em **Copiar código Pix** e use o Pix Copia e Cola. Escolha o valor e confira o destinatário no aplicativo do banco. A mensagem **Código copiado** confirma apenas a cópia. A contribuição é opcional e não altera o acesso ou os limites dos agentes.

## Primeiros passos

Abra **AIHub.app**. A demonstração usa projetos fictícios e mantém suas marcações separadas. Use **AIHub · Navegação → Conectar histórico local** para escolher fontes ou **Conectar meus chats** na demonstração para conectar as duas. Para voltar, abra **Fontes locais → Usar demonstração**. Se houver uma execução em curso, cancele ou aguarde seu término antes de mudar as fontes.

## Conversas e decisões

- **Início · ⌘0** destaca a pergunta mais recente identificada pelo agente sem resposta registrada. A prévia traz a pergunta e parte do seu último pedido. Um pedido pode ter várias perguntas. Em **Ver decisão**, clique em uma opção para copiá-la. A cópia não envia nada.
- **Adiar** pausa o item por uma hora ou até amanhã às 9h. **Dispensar** oculta o pedido no AIHub e oferece desfazer. Uma nova pergunta pode voltar à fila. Em **Possíveis pedidos**, confira perguntas identificadas pelo texto nos últimos sete dias. O histórico pode estar incompleto e não comprova que o processo está aguardando.
- **Conversas · ⌘1** mostra o histórico disponível. Use ⌘K para buscar títulos, trechos, pastas e IDs. Clique no ícone de marcador para guardar uma conversa em **Salvos · ⌘2**. Use **Projetos · ⌘3** ou o nome da fonte na barra lateral para filtrar.
- **Retomar** mostra o comando com o ID e a pasta. **Copiar e abrir Terminal** não o executa. Confira o destino antes de colar. É preciso ter o CLI instalado, autenticado e com acesso à sessão.
- **Resumo** agrupa perguntas ativas e respostas por pasta. Uma sessão com último pedido do usuário, uma pergunta adiada ou dispensada e um registro sem texto ficam fora das respostas. Os indicadores de teste interpretam o texto da última resposta. Não executam testes nem conferem os arquivos.
- O histórico é atualizado a cada 30 segundos com o app aberto. Use ⌘R para atualizar imediatamente. Em **Fontes locais**, desative fontes ou oculte pastas. Ocultar controla a exibição e a busca, sem excluir os originais. A leitura inicial ainda pode ser necessária para descobrir a pasta.

## Resumo de atividades · ⌘4

Abra **Resumo** pela barra lateral ou **Ver resumo** no Início. Escolha um dia de referência e um período de 1, 7 ou 30 dias, incluindo o dia escolhido. Filtre pelo projeto ou busque por título, nome de projeto ou agente principal. Clique em um indicador para filtrar a lista e em uma atividade para abrir sua conversa no AIHub.

- **Realizadas** conta atividades distintas com criação, mudança de estado ou alteração de arquivo registrada no período. Mensagens repetidas e subtarefas não multiplicam esse total. Uma atividade parada, sem novo registro, pode continuar pendente no Início.
- **Concluídas**, **Em andamento**, **Aguardando**, **Com falha** e **Canceladas** representam o último estado registrado de cada atividade até o fim do período. Uma nova rodada hoje não apaga uma conclusão de ontem. Em uma janela que abrange as duas datas, prevalece o último estado. Conclusão indica execução encerrada com sucesso ou marcação manual. A validação de testes e a integração no projeto são passos separados.
- **Para revisar** mostra os resultados do período que ainda não foram vistos. Arquivos são contados por caminho, projeto e worktree com base nos eventos que os agentes informaram. Um merge registrado pelo AIHub conta separadamente, mesmo que a tarefa tenha terminado antes. A contagem estruturada de merges começa na versão 0.9.
- **Decisões em aberto** e **Sessões com resposta** cobrem as conversas pela última atualização disponível no Mac. Abra um projeto para ver as sessões. O histórico importado não comprova a conclusão de tarefas e fica fora dos totais de execução.
- **Revisar e copiar** abre uma prévia do relatório. Os totais refletem o período, projeto e busca. O filtro de estado seleciona quais atividades entram na lista. Revise os títulos e perguntas antes de usar **Copiar Markdown** ou **Salvar**. A exportação não envia dados pela rede.

O resumo respeita a retenção, as fontes e pastas visíveis. Para atividades anteriores à versão 0.9, os estados históricos dependem dos eventos que o AIHub já tinha salvo. Na demonstração, os dois dias e estados são fictícios. Veja exemplos da página local nos modos [claro](Resumo-exemplo.png) e [escuro](Resumo-escuro.png).

## Disparos · ⌘5

**Disparos** é a tela inicial. Ela reúne as tarefas enviadas aos agentes, os planos que aguardam aprovação e os resultados a revisar.

1. Abra **Disparos**. O AIHub verifica o estado dos comandos instalados para as fontes habilitadas. Se necessário, clique em **Conectar** para iniciar a autenticação pelo Terminal.
2. Escolha uma pasta. No menu de agente principal, mantenha Automático ou escolha Claude Code ou Codex. A seleção manual indisponível impede o envio. Confira o agente exibido e envie com ⌘Return. O CLI pode enviar conteúdo ao provedor, consumir cota e modificar arquivos conforme suas permissões. Use uma pasta de teste na primeira vez.
3. **Subagentes** vem ligado. O agente principal propõe um plano com até oito subagentes. Nenhum subagente começa antes da sua aprovação. Cada cartão do plano tem agente, papel (implementar, revisar ou testar), objetivo, onde mexer e como saber que terminou. Em **Começa já**, escolha quais cartões anteriores precisam terminar antes. O subagente que espera recebe o resumo dos anteriores e o caminho das cópias deles, só para leitura. Em **por vez**, defina quantos subagentes rodam ao mesmo tempo (padrão 4, máximo 8); os outros esperam a vez. Cada subagente usa a cota da sua conta. Edite, remova ou adicione cartões e clique em **Disparar** (⌘Return). **Descartar** fecha o plano sem abrir subagentes. Linhas que comecem com `claude:` e `codex:` viram o plano direto, sem passar pelo agente principal. Desligue **Subagentes** para trabalhar com um agente só. Em pastas sem Git ou sem commit, o AIHub desliga a opção e a tarefa roda com um agente. Ao abrir uma atividade direta, a opção começa desligada para manter a mesma sessão.
   Depois de disparar, o quadro **Pistas** mostra cada subagente: rodando com o tempo decorrido, esperando outro (**Espera 01**), na fila ou concluído. Abaixo aparecem o passo atual (comando, teste, leitura ou edição), quantos comandos rodou, os testes que passaram ou falharam e os arquivos alterados. Clique na pista para ver os últimos passos e a resposta. Se um subagente falhar, os que dependem dele não começam.
4. Ao responder em uma atividade, o AIHub mantém o provedor original e usa o ID da sessão quando disponível. Se o CLI não informou um ID, um novo envio pode iniciar uma sessão nova. Ao reabrir o app, confira a sessão antes de reenviar uma execução interrompida.
5. Para ver capacidade restante de 5 horas e da semana, ative **Fontes locais → Consultar limites de uso**. Essa opção vem desligada. A cada três minutos, o AIHub pode consultar os provedores habilitados usando as credenciais de sessão locais. Para Claude, tenta primeiro a medição do app de desktop. Essa consulta não inclui conversas.

### Git Worktrees

Com os dois agentes conectados, escolha uma pasta de um repositório Git que já tenha pelo menos um commit. Com **Subagentes** ligado, envie um pedido com uma linha por agente. O plano aparece com um cartão por linha. Confira e clique em **Disparar**.

```text
claude: Adicione uma validação de e-mail no formulário de cadastro.
codex: Escreva testes para e-mail inválido no formulário de cadastro.
```

O AIHub prepara um worktree para o agente principal e outro para cada subtarefa. As subtarefas são executadas em paralelo. A síntese final é solicitada em texto ao principal. Para conversas independentes, crie duas atividades com **Worktree** marcado e escolha um agente em cada uma. Sem essas opções, a execução usa a pasta original. O AIHub bloqueia uma segunda execução direta no mesmo repositório enquanto a primeira estiver em curso.

- **Base.** O AIHub usa o commit de HEAD quando cria a primeira cópia. Mudanças locais sem commit, arquivos ignorados e dependências instaladas localmente ficam de fora. Se escolher uma subpasta, ela precisa existir no commit. A preparação preserva esse caminho relativo. Cada nova subtarefa parte da mesma base, sem as edições das outras cópias.
- **Continuação.** O principal reutiliza seu worktree ao responder. Ao ligar Subagentes em uma atividade direta, o AIHub inicia uma nova sessão do CLI em uma cópia isolada. A conversa anterior fica no histórico. Se a cópia desaparecer ou a branch mudar, a execução para. A pasta original nunca é usada como alternativa.
- **Comparação.** Abra **Worktrees** e escolha o participante. Atualize para ver as diferenças em relação ao commit inicial, inclusive commits da branch e alterações feitas pelo Terminal. O painel lista arquivos novos ainda sem rastreamento. Confira o conteúdo pelo Finder. Arquivos ignorados ficam fora do patch. A prévia do diff é limitada a 80 mil caracteres e as comparações e exportações a 32 MB por operação.
- **Exportação.** Use **Exportar patch** se quiser uma cópia das mudanças em arquivo. Marque a inclusão de arquivos novos apenas após revisá-los. Patches podem conter dados sensíveis.
- **Limpeza.** Cancelar ou excluir uma atividade e expirar o histórico preservam os worktrees e as branches. Antes de excluir o histórico, use **Remover cópia** para liberar espaço. A ação exige confirmação, preserva a branch e recusa cópias com alterações ou arquivos locais, inclusive ignorados. Remover a cópia principal encerra a possibilidade de responder nessa atividade. Use `git worktree list` no projeto para localizar as cópias mesmo depois da exclusão do histórico.
- **Permissões.** As cópias ficam em `~/.codex/worktrees/orbit-<agente>-<id>/<projeto>`, com branches `orbit/<agente>-<id>`. Elas separam diretórios e índices, mas compartilham os objetos e referências do Git. Um worktree não é uma sandbox. Os CLIs mantêm suas permissões de acesso a caminhos externos, rede, bancos de dados e outros recursos compartilhados. O AIHub não concede permissões extras.

### Merge pelo AIHub

Depois que a execução terminar, abra **Disparos → Worktrees**, escolha o agente e clique em **Revisar e integrar**. Confira a pasta, a branch que está aberta no projeto de origem e o commit mostrado no topo. O AIHub usa essa branch como destino. A seleção começa vazia.

1. Escolha um arquivo na lista. **Diff do agente** compara a versão do agente com a base da atividade. **Lado a lado** compara o arquivo que está no projeto agora com o do agente. **Editar resultado** permite ajustar o texto que será gravado.
2. Clique em **Aprovar arquivo**, **Aprovar exclusão** ou **Aprovar edição**. Pelo menu da lista, você também pode aprovar modificações sem conflitos em lote. Arquivos novos e exclusões exigem escolha individual. As ações de revisão na janela **Alterações** são independentes da aprovação para merge.
3. Se houver conflito, **Manter projeto** deixa o arquivo fora da seleção. **Usar arquivo do agente** substitui a versão inteira, incluindo edições locais. Para preservar as duas contribuições, abra **Editar resultado**. Escolha **Projeto**, **Agente** ou **Ambos** para o primeiro trecho indicado. Repita para os demais trechos, ajuste o texto e clique em **Aprovar edição**. Confira se o resultado faz sentido, especialmente ao combinar duas implementações. O AIHub bloqueia marcadores de conflito pendentes nos arquivos aprovados.
4. Clique em **Integrar seleção** e confirme. Somente os arquivos aprovados entram na operação. Os demais podem ser revisados depois. A seleção, os rascunhos e as decisões ainda não aplicadas ficam em memória até sair da revisão. Se os arquivos selecionados, a branch ou os commits mudarem durante a revisão, atualize e confira a nova versão.
5. Use **Revisar outro agente** para voltar à lista de worktrees. O AIHub compara a próxima contribuição com o estado atualizado do projeto. Uma mudança combinada manualmente pode voltar a aparecer como conflito se o resultado for diferente das duas versões.

**Sem commit**, o AIHub grava a seleção no diretório de trabalho e preserva o índice Git. A combinação toma como referência o arquivo atual do projeto, incluindo edições locais. Mudanças em trechos independentes podem ser combinadas pelo Git. Aprove o resultado apenas depois de conferi-lo.

**Criar commit local** reúne a seleção em um único commit com a identidade Git configurada no Mac. O AIHub prepara um índice temporário e avança a branch por fast-forward. Os arquivos selecionados precisam estar limpos no destino. Edições preparadas em outros arquivos ficam fora do commit. Os commits intermediários do agente não são incorporados como ancestrais. As operações Git do AIHub desativam hooks locais. Se o projeto depende desses hooks, deixe o commit desmarcado. O AIHub preserva os worktrees e não executa push.

**Limites.** A resolução guiada vale para conflitos detectados na comparação do AIHub. Uma operação Git externa ainda em andamento bloqueia o merge. O editor aceita texto UTF-8 de até 512 KiB por versão. Para binários, escolha qual arquivo manter. Links simbólicos, submódulos e arquivos acima de 8 MiB ficam fora da seleção. Renomeações aparecem como exclusão e criação. Aprove as duas partes para manter a renomeação. A revisão comporta 64 MiB somando as versões e diferenças, e a saída de cada comando Git tem limite de 32 MiB.

Veja o painel em [modo claro](Merge-exemplo.png) e [modo escuro](Merge-escuro.png).

### Organizar e revisar

- **Todas** lista as atividades mais recentes primeiro. Use o menu de contexto para fixar uma atividade. O menu de filtros combina estado, agente e pasta. A busca consulta mensagens, respostas das subtarefas e caminhos de arquivos. O filtro de agente inclui participantes da equipe.
- **Revisar** mostra os resultados novos, inclusive falhas. As atividades fixadas aparecem primeiro, seguidas pelas falhas e pelos demais resultados. O número na barra lateral conta resultados para revisar. Use ⇧⌘U para percorrê-los ou entre pelo botão **Revisar resultados** no Início. Perguntas dos chats continuam na fila do Início.
- **Marcar como visto** retira o resultado da fila. Clique em **Visto** para devolvê-lo. A próxima conclusão ou falha abre uma nova revisão. Cancelamentos e atividades antigas não entram automaticamente. As marcações não alteram o prazo de retenção.
- Em tarefas de equipe, expanda cada participante para ver o pedido e o resultado. Se uma subtarefa falhar, o estado final registra falha mesmo que o agente principal termine a síntese.
- Rascunhos não enviados ficam em memória e acompanham a atividade ao navegar. São perdidos ao encerrar o app, excluir a atividade ou voltar à demonstração. Ao começar uma nova atividade, confirme novamente pasta, agente e a opção Subagentes.

### Cancelar uma execução

Em **Disparos**, clique em **Cancelar** na conversa aberta ou use **Cancelar execução** no menu de contexto da lista. Também é possível cancelar na janela de alterações. O AIHub pede a parada do processo principal e das subtarefas dessa atividade. Após dois segundos, força a parada dos processos ainda em execução nos grupos que iniciou. O estado passa de **Cancelando** para **Cancelada** quando as execuções terminam. Não há nova delegação nem síntese final. Você pode enviar um novo pedido na mesma atividade.

A parada não desfaz edições, comandos já executados ou uso de cota. Uma operação externa, remota ou iniciada fora desses grupos pode continuar. Só é possível cancelar processos iniciados e acompanhados pelo AIHub, não sessões importadas ou disparadas em outro aplicativo.

### Acompanhar alterações

Clique em **Alterações** para ver operações da atividade, mais recentes primeiro. Filtre por Claude Code ou Codex. Cada linha mostra o caminho relativo, a ação, o horário, o agente e, no caso de uma subtarefa, sua função. Os botões copiam o caminho ou revelam o arquivo no Finder. Se o arquivo foi excluído, o AIHub tenta mostrar a pasta.

O AIHub registra os eventos de edição que o CLI informa como concluídos dentro da pasta. Para Claude Code, espera o resultado da ferramenta de edição correspondente. Para Codex, lê eventos de arquivo concluídos. O contador de Alterações considera arquivos distintos. O agrupamento usa o caminho e o worktree. O mesmo arquivo em duas cópias tem duas revisões independentes. A ausência de eventos não prova que a pasta está intacta. Comandos shell, alterações manuais e eventos não suportados podem ficar de fora. Não há reconstrução retroativa das edições anteriores à versão 0.5.

Marque cada arquivo após conferi-lo. A marca vale apenas para as operações do agente filtrado, ou para todos se o filtro estiver em **Todos**. Se o arquivo receber uma nova edição, ele volta a ficar pendente. A busca por caminho e **Só pendentes** ajudam a concluir a lista. A revisão do arquivo e a marcação da atividade como vista são independentes.

Em **Pedir ajuste**, descreva o que mudar. **Adicionar ao rascunho** inclui caminho e comentário na mensagem da atividade, preservando o texto existente. Você pode comentar vários arquivos. **Ver rascunho** volta à conversa. Revise o agente principal, a opção Subagentes e o texto antes de enviar. Nenhuma mensagem é enviada ao marcar um arquivo ou adicionar uma observação.

Quando o agente fornece o trecho alterado, **Ver trecho desta sessão** mostra uma prévia de até 6.000 caracteres. O registro persistente guarda os metadados e as contagens de linhas disponíveis, sem o conteúdo do trecho. As mensagens do próprio agente podem conter código.

## Histórico e privacidade

Abra **AIHub · Navegação → Histórico e privacidade**, **Fontes locais → Histórico e privacidade** ou o ícone de relógio em **Disparos**. Ajuste separadamente as atividades e as prévias importadas. A configuração inicial mantém o comportamento anterior, sem exclusão automática.

| Prazo | Efeito |
| --- | --- |
| Sem prazo | Mantém os dados disponíveis no AIHub até você removê-los. |
| 7, 30 ou 90 dias | Retira do disco atividades antigas fora de execução e prévias de chats sem atualização no período, conforme o prazo escolhido para cada grupo. |
| Só em memória | Remove a cópia em disco da categoria escolhida e mantém os dados temporários enquanto o modo local estiver aberto. Se reativar a gravação, os itens elegíveis ainda abertos podem ser salvos novamente. |

O prazo vale para a atividade inteira, incluindo suas mensagens e alterações. A limpeza acontece ao aplicar a política, na abertura do modo local e durante o uso. O app fechado não executa limpeza. As prévias usam a última atualização de cada conversa. Os chats continuam acessíveis nas fontes locais, mesmo se a prévia expirar.

A lixeira de uma atividade permite excluí-la após confirmação. **Excluir atividades** remove as atividades fora de execução, incluindo pastas ocultas e fontes desativadas. Executar essa limpeza não apaga favoritos, preferências, arquivos do projeto ou os históricos originais dos provedores.

## Cobertura e armazenamento

- Claude Code usa JSONL em `~/.claude/projects`. Os registros de subagentes são contados à parte.
- Codex consulta os índices locais `~/.codex/state_5.sqlite` e `thread_history_1.sqlite` em leitura e complementa com JSONL ou JSONL.ZST em `~/.codex/sessions`. Quando o índice está disponível, as sessões arquivadas são excluídas da lista. Os formatos podem mudar.
- **Só metadados** indica uma sessão indexada sem texto recuperável. O AIHub não busca o histórico web de Claude.ai ou ChatGPT. Não reconstrói anexos, raciocínio ou saídas gerais de ferramentas.
- Em `~/Library/Application Support/Orbit`, `board-v1.json` contém a prévia local e `activities-v1.json` guarda o histórico das atividades criadas no AIHub. São arquivos locais de texto que podem conter dados sensíveis. Ao voltar à demonstração, o app remove a prévia e preserva as atividades para a próxima conexão conforme o prazo selecionado. Preferências e IDs das marcações ficam em UserDefaults.
- Os ícones vêm dos apps instalados ou do conjunto Lobe Icons, com licença em Resources.

## Validação

Execute `./build.sh` na pasta macos. A primeira compilação prepara zstd 1.5.7 com SHA-256 verificado. Use `bash Tools/test.sh --all` para validar históricos e processos simulados, sem chamar os agentes reais. A opção separada `bash Tools/test.sh --local` lê os históricos do usuário atual para verificar cobertura e deduplicação e exige as duas fontes. A saída contém métricas agregadas.

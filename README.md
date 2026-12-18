# AIHub

A identidade usa Geist, Geist Mono, violeta e azul. A prioridade no produto é mostrar qual decisão humana permite retomar o trabalho. O site explica o benefício e oferece a demonstração.

## Aplicação para Mac

**AIHub 0.11** é gratuito. O aplicativo destaca as perguntas sem resposta registrada no Início e lê o histórico local do Claude Code e do Codex. Veja [como testar e quais são os limites](macos/LEITURA-LOCAL.md).

### Novidades

**Resumo · ⌘4** acompanha atividades realizadas, concluídas, em andamento, aguardando resposta, com falha e canceladas. Filtre pelo projeto ou período, abra uma tarefa e exporte o relatório em Markdown. As conversas importadas aparecem separadamente. Veja o [Resumo no Mac](macos/Resumo-exemplo.png).

**Worktrees → Revisar e integrar** permite aprovar arquivos de cada agente, comparar as versões lado a lado e resolver conflitos por trecho. Integre a seleção diretamente no projeto, com a opção de criar um commit local. Veja o [guia de merge](macos/LEITURA-LOCAL.md#merge-pelo-aihub) e a [tela de revisão](macos/Merge-exemplo.png).

**Disparos** trabalha com subagentes por padrão: Claude Code e Codex rodam em paralelo. O agente principal propõe um plano com objetivo, escopo e critério de pronto para cada subagente, e nada roda antes da sua aprovação. Depois de disparar, o quadro **Pistas** mostra o passo atual, os comandos, os testes e os arquivos de cada subagente, quem espera quem e quem está na fila. Escolha um projeto Git com pelo menos um commit. Cada participante trabalha em uma pasta e branch próprias. Abra **Worktrees** para revisar o resultado de cada um e exportar patches. Para trabalhar com um agente só, desligue **Subagentes**. Para duas atividades independentes nesse modo, marque **Worktree** em cada uma. Veja o [exemplo de execução](macos/LEITURA-LOCAL.md#git-worktrees).

A fila **Disparos → Revisar** separa resultados de execuções das perguntas do Início. Use ⇧⌘U para percorrer pendências. Em **Alterações**, confira o progresso por arquivo e use **Pedir ajuste** para preparar uma mensagem. Consulte a [comparação dos seis produtos e prioridades](PESQUISA-ORBIT-06.md).

### Modo local

Use **Início** para revisar perguntas e **Conversas** para explorar os históricos em modo de leitura. Em **Disparos**, escolha a pasta e confira o agente antes de enviar uma tarefa real. Acompanhe os arquivos por agente em **Alterações** e use **Cancelar** para parar a atividade e suas subtarefas. **Histórico e privacidade** permite definir prazos locais e excluir atividades. **Subagentes** vem ligado e pode ser desligado a cada tarefa. A consulta online de limites é opcional. Consulte a [revisão da versão](REVISAO.md) para ver as mudanças e limitações.

### Modo demonstração

Abra `macos/AIHub.app`. O app é nativo em SwiftUI e AppKit, compilado para Apple Silicon com alvo macOS 14. A demonstração usa registros fictícios em `macos/Resources/demo.json`. Não conecta contas nem lê o histórico real de agentes. O estado de uso fica em UserDefaults. O menu AIHub · Navegação permite reiniciar o cenário.

- Use ⌘1 a ⌘4 para Hoje, Decisões, Projetos e Resumo. ⌘K abre a pesquisa. Em Ajustes, escolha Sistema, Clara ou Escura.
- Abra a regra de reembolso, compare as duas sessões, adie ou marque a decisão como tratada. Use a seta na barra de ferramentas para desfazer.
- Nas entregas, confira a diferença entre uma declaração de conclusão, uma falha de teste e um resultado confirmado. O relatório oferece prévia antes de copiar o Markdown.
- Em Fontes simuladas, desligue um agente para testar a cobertura parcial.

Para recompilar com as ferramentas de linha de comando do Mac, execute `cd macos && ./build.sh`. O script também valida a assinatura local e executa os testes do modelo. Para testar o histórico e as atividades com processos simulados, execute `bash Tools/test.sh --all`. Somente quando decidir substituir o ZIP anterior pelo build novo, rode `./package-demo.sh` em uma sessão gráfica. Isso abre duas janelas temporárias do próprio AIHub.

## Landing page

A [beta pública gratuita](https://aihub-livid.vercel.app) oferece download direto do DMG para macOS 14 ou superior com Apple Silicon. A assinatura local pode gerar um bloqueio na primeira abertura. O site inclui guia de instalação, verificação local do SHA-256, informações de privacidade e suporte.

Para gerar a beta, use `./macos/package-beta.sh`. Para mudanças somente na página, use `python3 tools/prepare-site.py --beta`. Confira o [guia de lançamento](LANCAMENTO.md) e a [pasta de hospedagem](dist/beta-publica/index.html).

Para verificar o funil, entre em `prototipo`, instale as dependências com `npm ci` e o navegador com `npx playwright install chromium`. Execute `node test-landing.mjs`. O teste usa um diretório temporário e compara o download com o ZIP local antes de extraí-lo.

### Apoio voluntário

Todos os recursos estão disponíveis gratuitamente. Quem quiser pode escolher **Pagar um café** no app ou na landing page. Quando o Pix está disponível, escaneie o QR Code ou copie o código e escolha o valor no aplicativo do seu banco. Consulte o [modelo de apoio](MONETIZACAO.md).

## Referência e próximos marcos

O PRD e o protótipo React/HeroUI permanecem como referência de produto. Não participam da execução do aplicativo. O modo local é independente dos dados simulados. As versões para Windows e Linux estão em desenvolvimento.

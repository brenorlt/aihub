# Revisão do AIHub 0.11

A revisão priorizou o que pode expor dados, enviar trabalho ao agente errado ou levar a uma decisão incorreta. O pacote é destinado a testes internos em Mac com Apple Silicon.

## Pix estático na versão 0.11

A versão de distribuição usa o mesmo QR Code e o mesmo Pix Copia e Cola no site e no Mac. O [teste de apoio](prototipo/test-pix.mjs) gera uma amostra com domínio reservado, lê o QR Code e confere se o texto coincide. Também verifica a rejeição de cobranças com valor fixo, códigos de uso único e erros de integridade. A cópia no navegador usa uma área de transferência simulada. O download continua disponível sem o Pix. Veja [como configurar e conferir o destinatário](MONETIZACAO.md#ativação).

## Resumo na versão 0.9

O Resumo usa o histórico de eventos para distinguir execuções de respostas de chat. Os [testes do relatório](macos/Tools/SummaryTests.swift) cobrem virada do dia, reabertura, estados, deduplicação de arquivos, filtros, dados antigos e limites de visibilidade. O empacotamento gera imagens do Início e do Resumo com dados fictícios nas duas aparências. O teste da landing page confere as duas telas, o download e a assinatura local.

## Merge seletivo na versão 0.8

A [revisão por agente](macos/Merge-exemplo.png) compara a base da atividade com o projeto atual e a cópia do agente. A aprovação é por arquivo. O editor combina trechos em conflito e permite escrever o resultado. O Git verifica a seleção antes da aplicação. Um commit local consolidado é opcional.

A suíte em `macos/Tools/MergeTests.swift` usa repositórios temporários para verificar seleção parcial, conteúdo local, múltiplos conflitos, edição manual, arquivos binários, exclusões, permissões de execução, alterações externas, troca de branch e isolamento do índice. O [guia de uso](macos/LEITURA-LOCAL.md#merge-pelo-aihub) detalha os limites.

## Git Worktrees na versão 0.7

O modo Equipe prepara cópias separadas para o principal e para cada subtarefa. Atividades individuais também podem usar worktrees. O [painel de comparação](macos/Worktrees-exemplo.png) permite revisar as mudanças desde o commit inicial e exportar patches. Na versão 0.7, a integração exigia aplicação manual. O [guia de uso](macos/LEITURA-LOCAL.md#git-worktrees) explica a continuação da conversa e a limpeza das cópias.

A suíte cria um repositório Git temporário com alterações locais e executa dois CLIs simulados que editam o mesmo arquivo. Confere o conteúdo de cada cópia e da origem, a aplicação dos patches com `git apply --check`, o cancelamento e as recusas de remoção e retomada inseguras.

## Organização e revisão na versão 0.6

A [pesquisa de produtos semelhantes](PESQUISA-ORBIT-06.md) mostra a origem de cada recurso. A revisão cobre a seleção automática e manual de agentes, o estado de subtarefas, filtros, fixação, a fila de resultados, revisão por arquivo e rascunhos em memória. Veja a [lista de atividades](macos/Atividades-exemplo.png) e a [janela de revisão](macos/Alteracoes-exemplo.png) com dados simulados.

## Controles adicionados na versão 0.5

- Cancelamento por atividade, incluindo subtarefas, preservando as edições já feitas e permitindo novo envio.
- Prazos separados para as atividades e as prévias de conversas. A limpeza individual ou em lote exige confirmação.
- Registro por agente das operações de arquivo informadas pelos CLIs. Prévia temporária do trecho quando disponível. Consulte o [guia do app](macos/LEITURA-LOCAL.md) para os limites de cobertura.
- Testes adicionais simulam três processos simultâneos, resistência ao cancelamento, atribuição entre agentes, edições recusadas, expiração, remoção e reabertura do armazenamento temporário.

## Correções da versão 0.4

| Prioridade | Problema encontrado | Resultado |
| --- | --- | --- |
| Alta | A consulta de consumo usava sessões mesmo com a fonte desativada. O app podia abrir o login ao iniciar. | Consulta online opcional em Fontes locais. O login exige um clique em Atividades. A demonstração não consulta limites. |
| Alta | A pasta pessoal era selecionada por padrão e um pedido longo podia ir a dois agentes automaticamente. | Uma nova atividade exige escolha de pasta. Equipe começa desativada e explica o compartilhamento. Uma subtarefa indisponível não é redirecionada silenciosamente. |
| Alta | Duas sessões na mesma pasta podiam ser associadas à atividade errada. | O vínculo depende do ID do CLI. A sincronização também confere provedor e pasta. Atividades interrompidas não reenviam pedidos sozinhas. |
| Alta | A retomada do Codex usava a opção de pasta na posição errada. Partes de mensagens podiam se perder. | O comando define a pasta antes de resume. A entrada segue pelo stdin. A saída é remontada por linha antes de decodificar UTF-8, inclusive na última linha sem quebra. |
| Alta | Perguntas adiadas ou dispensadas e registros sem resposta entravam no resumo de avanços. | Início e Resumo compartilham o filtro de respostas. A interface indica cobertura parcial. O relatório separa projetos por caminho. |
| Média | Abrir um possível pedido não mostrava a pergunta. Perguntas estruturadas em registros JSONL do Codex podiam passar despercebidas. | O clique abre a decisão, com acesso à conversa e retomada. A leitura reconhece request_user_input e respostas ligadas pelo identificador da chamada. |
| Média | Um bloqueio de cota tinha data fixa. Contagens de zero falhas eram interpretadas como falha. | A disponibilidade respeita o prazo salvo e volta após a expiração. Indicadores de teste consideram contagens zero e o autor da última mensagem. |
| Média | O gráfico ocupava toda a largura com uma só barra. A prévia do histórico era regravada a cada atualização. | O gráfico cobre 24 horas. A disposição em colunas depende do espaço disponível. O cache é gravado em sequência quando a leitura muda e removido ao sair do modo local. |
| Média | O site apresentava uma versão anterior e não explicava quando os agentes podiam receber dados. | A landing usa telas com dados fictícios do build atual, exemplo de reembolso navegável, FAQ sobre privacidade e pacote 0.4 para teste. |

## Verificação

- Em macos, `bash Tools/test.sh --all` testa históricos sintéticos e executáveis simulados. Os cenários incluem pastas com espaço, retomada, conteúdo em português, falha, equipe e fonte desligada.
- Em macos, `./package-demo.sh` gera capturas em modo de exemplo, compila o aplicativo normal separadamente, roda os autotestes e verifica a assinatura local. Requer sessão gráfica.
- Em prototipo, `npm test` valida a referência React. `node test-landing.mjs` testa navegação, temas, menu móvel, FAQ, simulação, larguras de 320 a 1440 pixels, versão, download e assinatura do aplicativo extraído.

## Próximos pontos

1. Validar uma tarefa controlada por provedor com contas reais e uma pasta descartável. Os testes simulados não verificam autenticação, permissões reais nem consumo.
2. Antes da distribuição pública, assinar com Developer ID, notarizar e validar instalação em outro Mac.

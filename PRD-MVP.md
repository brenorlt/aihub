# Hub de agentes de IA

**PRD do MVP · Versão 0.1 · 17 de dezembro de 2026 · Proposta para validação**

## 1. Decisão de produto

**Em até 60 segundos, quem volta ao trabalho deve conseguir dizer o que avançou, o que travou e qual decisão tomar primeiro.** A resposta precisa vir acompanhada de evidências que o usuário possa conferir.

O primeiro produto será um aplicativo pessoal para macOS que acompanha sessões existentes do Claude Code e do Codex CLI em projetos Git locais. O usuário continua trabalhando nas ferramentas que já usa. O hub organiza as conversas por objetivo, explica as pendências e conduz o usuário de volta à sessão certa.

O recorte de plataforma, a operação local e as metas numéricas são hipóteses para o piloto. A viabilidade de cada integração precisa ser demonstrada antes de prometer cobertura.

| Decisão | Escolha para o piloto |
|---|---|
| Público | Desenvolvedores e founders técnicos que alternam entre dois ou mais projetos e usam os dois agentes na mesma semana |
| Momento principal | Retomar o trabalho pela manhã ou depois de uma interrupção |
| Unidade de organização | Objetivo de trabalho, com uma ou mais sessões e evidências associadas |
| Ação principal | Escolher a intervenção de maior impacto e retomar a sessão correspondente |
| Limite de atuação | Leitura das fontes autorizadas. O hub só modifica seus próprios dados |
| Modelo de distribuição | Beta individual, sem conta obrigatória, cobrança ou sincronização em nuvem |

**Critério de valor.** Uma pessoa deve conseguir explicar por que determinada ação vem primeiro, inclusive quando a resposta correta for que nenhuma intervenção é necessária.

## 2. Problema e diferenciação

O usuário deixou o Claude investigando um erro no checkout e o Codex escrevendo testes. Quando volta, encontra quatro conversas, uma mensagem de conclusão e um teste que falhou. Precisa descobrir se a falha ainda existe, se os agentes dependem da mesma decisão e se vale interromper o que está fazendo.

A pesquisa anterior identificou produtos que já cobrem orquestração, alertas, custos e resumos. A aposta a validar é que as pessoas valorizam **reunir pedidos repetidos, verificar o resultado e saber onde agir**, mesmo quando iniciaram o trabalho fora do hub.

| Referência competitiva | Capacidade já observada | O que testar no nosso produto |
|---|---|---|
| [Coral](https://coralhub.dev/) e [Paperclip](https://github.com/paperclipai/paperclip) | Delegação, tarefas e aprovações | Recuperar objetivos sem configurar uma equipe de agentes |
| [Agent Watch](https://www.agent-watch.com/features/) e [Superset](https://superset.sh/) | Monitoramento e gestão de ambientes | Explicar a causa e o impacto de uma espera entre projetos |
| [AgentHUD](https://github.com/neochoon/agenthud) | Relatórios de sessões | Conferir cada conclusão e retomar o trabalho na origem |

As referências vêm da pesquisa exploratória anterior. A diferenciação é uma hipótese de experiência e resultado. Ainda não há teste comparativo de usabilidade nem comprovação de exclusividade.

### Necessidades prioritárias

1. Ao voltar de uma pausa, quero encontrar as mudanças relevantes desde a última revisão sem reler os chats.
2. Quando vários agentes pedem ajuda, quero resolver primeiro a decisão que libera mais trabalho importante.
3. Quando um agente diz que terminou, quero saber o que mudou e quais verificações ainda faltam.
4. Ao trocar de projeto, quero localizar a conversa em que uma decisão foi tomada e entender seu motivo.
5. Ao encerrar o dia, quero compartilhar um relato conciso, sem expor código ou conversas privadas.

## 3. Escopo e cortes

| Prioridade | Conteúdo | Critério de inclusão |
|---|---|---|
| P0 · obrigatório | Importação seletiva, estado das fontes, projetos, objetivos, busca, painel, fila de decisões, evidências locais, retorno à origem, resumo diário e exclusão | Necessário para completar a jornada principal |
| P1 · após validar o núcleo | Agrupamento sugerido por semelhança, alertas nativos, relatórios semanais, integração remota com GitHub, filtros salvos | Reduz esforço adicional ou amplia a cobertura |
| Futuro | Gemini via integração compatível, criação de subagentes, troca de agente, respostas e aprovações remotas, memória compartilhada, equipes e cobrança | Exige novos acessos, escrita ou colaboração |

**Subagentes no MVP.** Mostrar os que a fonte identifica explicitamente, vinculados à sessão principal. Permitir abrir seus eventos e atribuir uma pendência ao responsável correto. Não inferir parentesco por horário nem contar pai e filho como duas entregas pelo mesmo resultado.

**Métricas no MVP.** Exibir objetivos com mudanças, decisões abertas, tempo de espera conhecido e verificações pendentes. Custos, economia estimada e comparação de modelos ficam de fora enquanto a cobertura e a unidade de comparação forem inconsistentes.

**Regra de corte.** Se uma integração não fornecer dados confiáveis, reduzir os estados exibidos e explicar a limitação. Preservar a evidência, a navegação e a capacidade de corrigir associações.

## 4. Experiência e navegação

A navegação principal contém **Hoje**, **Decisões**, **Projetos** e **Relatórios**. Busca e configurações de fontes ficam sempre disponíveis. A primeira tela é Hoje. A última seleção de período permanece visível ao voltar de um detalhe.

### Primeiros cinco minutos

| Passo | Experiência | Condição de sucesso |
|---|---|---|
| 1. Entender | Mostrar um exemplo fictício identificado e explicar quais dados ficam no Mac | O usuário pode explorar a demonstração sem conceder acesso |
| 2. Conectar | Escolher Claude Code, Codex CLI ou ambos. Informar pastas e tipos de dado antes da leitura | A recusa de uma fonte permite seguir com a outra |
| 3. Selecionar | Após consentimento, listar projetos encontrados com metadados mínimos. Seleção explícita por projeto | Nenhum conteúdo de projeto desmarcado entra no índice |
| 4. Importar | Começar pelas últimas 24 horas e completar sete dias em segundo plano | Mostrar resultados parciais, progresso, falhas e opção de cancelar |
| 5. Conferir | Abrir o primeiro objetivo, verificar sessões associadas e corrigir o título ou vínculo | Uma correção sobrevive à reimportação |
| 6. Retomar | Abrir uma decisão ou, se nenhuma existir, verificar a mudança mais recente | O usuário identifica a evidência e localiza a sessão original |

Se uma fonte não permitir selecionar projetos sem ler previamente os chats, pedir primeiro a pasta ou os arquivos específicos. Não ampliar automaticamente o acesso.

### Hoje

O topo mostra o período, a última atualização e a cobertura das fontes. Abaixo, a decisão prioritária ocupa o maior espaço. As demais aparecem em até duas linhas cada. Em seguida vêm os avanços por objetivo e os resultados por verificar. Métricas de volume ficam em segundo plano.

```text
Hoje                              Desde ontem, 18h10    2 de 2 fontes em dia

2 decisões abertas · 3 objetivos com mudanças · 1 resultado por verificar

DECIDA PRIMEIRO                                           Checkout · 42 min
Qual regra usar para reembolsos parciais?
Duas tarefas aguardam essa definição. Claude e Codex fizeram a mesma pergunta.
[Ver os 2 pedidos]   [Retomar no Claude Code]   [Adiar]

EM SEGUIDA
Revisar texto do convite                                  Equipe · 1 tarefa

O QUE AVANÇOU
Checkout   Validação implementada · 1 teste falhou        [Ver teste]
Equipe     Convites · 8 testes passaram na revisão atual  [Ver resultado]
Catálogo   Agente informou conclusão · sem verificação    [Conferir]

[Revisar resumo]                                  [Marcar período como visto]
```

Exemplo fictício. A mensagem sobre duas tarefas depende de vínculos confirmados. Ao abrir a tela pela primeira vez, usar as últimas 24 horas. Depois, usar a última marcação explícita de período visto. Abrir o app não apaga as novidades. Decisões abertas continuam visíveis independentemente da data.

### Decisões

Cada cartão deve responder, nesta ordem, **o que preciso decidir, por que agora, quem está esperando e como retomar**. O detalhe lateral mantém a posição na lista, apresenta a linha do tempo e distingue o pedido original da interpretação do hub.

- **Ver evidência** abre o evento com fonte, horário, trecho mínimo e acesso ao contexto autorizado.
- **Retomar** abre a sessão quando houver mecanismo suportado. Caso contrário, oferece copiar o identificador e localizar o projeto. Nunca executa comandos extraídos da conversa.
- **Adiar** oferece uma hora, amanhã às 9h locais ou horário personalizado. O item permanece na aba Adiadas e volta com um novo pedido materialmente diferente.
- **Marcar como tratada** registra a decisão do usuário no hub. A interface informa se ainda falta confirmação de que o agente retomou.
- **Separar pedidos** desfaz uma consolidação incorreta e recalcula a fila. **Desfazer** restaura o estado anterior.

### Projetos e busca

Cada projeto reúne objetivos, conversas, decisões e verificações. A página abre no último objetivo consultado e mostra uma linha do tempo com filtros por agente, data, estado e tipo de evento. A busca local encontra título, texto autorizado, arquivo e identificador de sessão. O resultado abre no trecho correspondente, com o projeto sempre visível.

O usuário pode renomear um objetivo, mover uma sessão ou agrupar duas conversas. Na dúvida, a sessão aparece em **Sem objetivo definido**. O aplicativo deve funcionar mesmo se o usuário nunca organizar manualmente os chats.

### Relatórios

O relatório diário usa o mesmo conjunto de dados do painel. Permite selecionar data e projeto, abrir as fontes de cada item e copiar uma versão revisada em Markdown. A prévia é obrigatória antes da cópia. O aplicativo não envia relatórios automaticamente.

> **Checkout · Resumo de hoje**  
> A validação de pagamento mudou em três arquivos. Um teste de reembolso falhou na última execução observada.  
> **Decisão pendente** — Definir a regra de reembolso parcial. Duas tarefas dependem dela.  
> **Próximo passo** — Responder na sessão de arquitetura e repetir o teste.  
> **Cobertura** — O Codex deixou de atualizar às 16h20. Pode haver mudanças posteriores.

A versão para compartilhar omite por padrão caminhos locais, identificadores privados, mensagens brutas e segredos detectados. A versão interna mantém referências navegáveis. Se faltar evidência, o relatório explicita a lacuna.

## 5. Regras de produto

### 5.1 Identidade e agrupamento

- Cada sessão é identificada pela fonte e pelo identificador de origem. Eventos repetidos não alteram os contadores. A importação inicial e a atualização incremental usam a mesma regra.
- O projeto deriva do repositório autorizado. Pastas com nomes iguais permanecem separadas. Worktrees podem compartilhar o projeto quando a raiz Git comum for confirmada, preservando branch e diretório de execução.
- Um objetivo agrupa sessões por referência explícita comum, como um identificador de tarefa no mesmo projeto, ou por seleção manual. Uma branch compartilhada, sozinha, não comprova objetivo comum.
- Sem vínculo confiável, mostrar a sessão com o título de origem ou uma descrição curta. Edições manuais prevalecem sobre sugestões. Nunca juntar projetos de clientes diferentes automaticamente.
- Uma decisão pode afetar múltiplas tarefas. Consolidar pedidos apenas com a mesma referência de decisão ou após confirmação do usuário. Preservar cada origem e permitir separar. Um pedido repetido pelo mesmo agente não aumenta o impacto.

### 5.2 Estados independentes

Uma sessão pode parar depois de produzir um resultado útil. Uma entrega pode ter testes aprovados e ainda exigir uma decisão. Por isso, o estado da fonte, da sessão e da entrega aparece separadamente.

| Objeto | Estado | Evidência mínima |
|---|---|---|
| Fonte | Atualizada | Última leitura bem-sucedida dentro do intervalo esperado |
| Fonte | Desatualizada | Duas leituras consecutivas falharam ou o acesso foi revogado |
| Sessão | Executando | Sinal de execução atual confirmado pelo conector |
| Sessão | Aguardando você | Pedido explícito de resposta ou autorização ainda pendente |
| Sessão | Bloqueada | Impedimento explícito sem retomada observada |
| Sessão | Encerrada | Evento de encerramento registrado pela fonte |
| Sessão | Sem sinal recente | Ausência de confirmação após o prazo de validade do sinal ou fonte desatualizada |
| Entrega | Declarada | Mensagem do agente informando conclusão |
| Entrega | Alteração observada | Mudança ligada ao objetivo por artefato identificável |
| Verificação | Passou, falhou ou sem confirmação | Resultado vinculado ao escopo e à versão examinada, quando disponível |

O prazo de validade do sinal é específico de cada conector e deve ser documentado no teste de integração. Se o conector só oferecer histórico, mostrar **Última atividade às 14h32**. Ausência de eventos não comprova bloqueio. Quando a fonte falhar, preservar a última observação com data e suspender afirmações sobre o estado atual.

### 5.3 Diagnóstico e fila de prioridade

Cada diagnóstico contém o fato observado, a causa conhecida ou provável, o impacto verificável, a próxima ação sugerida e a fonte. Um erro pode pertencer a um agente que já se recuperou. Só entra em Decisões quando há uma ação humana identificável.

| Sinal observado | Comportamento |
|---|---|
| Pedido de aprovação pendente | Criar item acionável com o pedido original e o escopo |
| Agente relata dependência de tarefa em curso | Mostrar em Aguardando dependência e vincular à tarefa, se conhecida |
| Mesmo erro em três tentativas consecutivas sem avanço | Sinalizar possível repetição no projeto. Não diagnosticar causa sem evidência |
| Falha seguida de sucesso na mesma operação | Encerrar o alerta correspondente e manter histórico |
| Mensagens contraditórias ou dados incompletos | Exibir a divergência e orientar a conferência |
| Fonte indisponível | Exibir aviso de cobertura. Suspender novas inferências até a recuperação |

**Ordem determinística do piloto**

1. Separar decisões acionáveis, itens adiados, casos sem confirmação atual e esperas sem ação humana.
2. Entre as acionáveis, colocar primeiro as que o usuário marcou como urgentes.
3. Ordenar por quantidade de tarefas distintas diretamente bloqueadas e confirmadas. Usar apenas vínculos explícitos ou validados pelo usuário.
4. Em empate, usar o pedido pendente mais antigo. Se os horários coincidirem, usar identificador estável.
5. Quando o impacto for desconhecido, exibir **Impacto não confirmado**. Posicionar após as de impacto conhecido da mesma urgência, permitindo fixar manualmente no topo.

Mostrar sempre o motivo da posição. O tempo de espera começa no primeiro pedido ainda aberto. Se o horário não existir, omitir a duração. Ações com risco de perda de dados recebem aviso destacado e seguem para revisão na ferramenta original.

**Exemplo de regressão.** A decisão A recebeu quatro mensagens de uma tarefa há 50 minutos. B recebeu duas mensagens de duas tarefas há 10 minutos. C tem impacto desconhecido e foi marcada urgente. A ordem esperada é C, B, A. Após resolver C e adiar B, A fica no topo. Ao retornar do adiamento, B só volta à fila ativa se o pedido continuar pendente.

### 5.4 Confiabilidade da entrega

- A frase “terminei” registra uma declaração. Não gera selo de aprovação.
- Uma alteração de arquivo sem relação comprovada com a sessão aparece no projeto como mudança sem autoria confirmada.
- Um teste aprovado vale apenas para o escopo executado. Exibir o comando ou conjunto de testes, resultado e horário quando disponíveis.
- Se o código mudar após o teste, indicar **Verificação anterior à mudança**. Se a versão não puder ser comparada, indicar **Versão não confirmada**.
- Uma falha posterior do mesmo teste prevalece no estado atual. O histórico continua acessível. Resultados de testes diferentes coexistem.
- O MVP não afirma que uma entrega foi publicada, aprovada em revisão ou validada em produção com base em um commit local.

## 6. Requisitos funcionais e critérios de aceite

Todos os requisitos abaixo são P0. Cada linha deve ser demonstrável com um cenário reproduzível antes do piloto.

| ID | Requisito | Teste de aceite |
|---|---|---|
| RF01 | Consentimento por fonte e projeto | Autorizar apenas A e buscar um termo exclusivo de B. Nenhum texto ou resultado de B aparece no índice, relatório ou log |
| RF02 | Importação incremental | Importar a mesma semana duas vezes, reiniciar e receber um evento novo. Somente esse evento aumenta a contagem |
| RF03 | Recuperação de falhas | Interromper uma fonte. A outra permanece utilizável. Ao reconectar, recuperar os eventos ausentes sem duplicação |
| RF04 | Organização por objetivo | Vincular duas sessões de provedores diferentes à mesma tarefa. Mover uma delas e reindexar. A edição permanece |
| RF05 | Subagentes | Com relação explícita pai-filho, mostrar o filho dentro da sessão e contar uma única vez a entrega compartilhada |
| RF06 | Retomada diária | Marcar o período como visto com uma decisão aberta. Reabrir o app. A decisão permanece e só as novidades seguintes entram no resumo de mudanças |
| RF07 | Decisões consolidadas | Agrupar dois pedidos, inspecionar ambas as fontes e separá-los. A contagem e o motivo da prioridade são atualizados |
| RF08 | Ordem explicável | Reproduzir o exemplo A, B e C da seção 5.3. A ordem, a justificativa e o retorno de adiamento conferem |
| RF09 | Diagnóstico | Executar cenários de silêncio, falha recuperada e solicitação explícita. Apenas a solicitação gera decisão aberta |
| RF10 | Evidências | Simular conclusão declarada, teste falho, teste aprovado e edição posterior. O painel e o relatório refletem a sequência correta |
| RF11 | Retorno à origem | Em até duas ações a partir do cartão, abrir a sessão correta ou copiar sua referência. Indicar quando a abertura direta não estiver disponível |
| RF12 | Busca | Pesquisar uma decisão antiga, filtrar por projeto e abrir o trecho. Ao voltar, manter filtros e posição |
| RF13 | Relatório | Selecionar um dia com fonte indisponível, revisar cobertura e copiar Markdown. Conferir que a cópia padrão não inclui os dados privados do cenário de teste |
| RF14 | Correções e retomada | Marcar como tratada sem sinal de retomada. Mostrar confirmação pendente. Reabrir a decisão se houver nova solicitação explícita |
| RF15 | Exclusão | Remover um projeto e apagar seus dados locais. Após reinício, busca, trechos, vínculos e relatórios derivados não contêm o projeto. Arquivos originais permanecem intactos |

## 7. Estados de interface e acessibilidade

| Situação | Mensagem ou comportamento | Ação disponível |
|---|---|---|
| Sem dados | “Conecte uma fonte para ver o que mudou nos seus projetos.” | Conectar ou explorar demonstração |
| Sem pendências e cobertura atual | “Nenhuma decisão pendente nas fontes conectadas.” | Revisar avanços |
| Cobertura parcial | “Não foi possível atualizar o Codex desde 16h20.” | Reconectar ou ver último registro |
| Importação parcial | “3 de 5 projetos analisados. O resumo ainda pode mudar.” | Ver progresso ou cancelar |
| Evidência removida | “O registro original não está mais disponível.” | Ver metadados restantes ou apagar referência |
| Sem permissão | Explicar qual pasta é necessária e qual recurso ficará indisponível | Tentar novamente ou seguir sem a fonte |
| Falha no resumo | Mostrar eventos ordenados, mantendo a fila funcional | Tentar gerar novamente |

O usuário deve conseguir navegar e concluir a jornada pelo teclado. Usar foco visível, nomes acessíveis para controles, texto junto aos indicadores de cor e contraste mínimo de 4,5 para 1 em texto normal. Escape fecha o detalhe e devolve o foco ao cartão. Uma atualização não deve mover o item que o usuário está lendo. Indicar novas mudanças com um botão para atualizar a ordem.

O piloto usa português do Brasil, horários locais e formato de 24 horas. Preservar o idioma das evidências originais. Não gerar notificações do sistema por padrão.

## 8. Dados, privacidade e desempenho

### Dados necessários

| Entidade | Dados mínimos |
|---|---|
| Fonte | Tipo, escopo autorizado, capacidades, última leitura, erro e ponto de retomada |
| Projeto e objetivo | Identificador local, repositório, título, vínculo e origem da associação |
| Sessão | Provedor, identificador de origem, projeto, objetivo opcional, sessão pai, última atividade |
| Evento | Identificador, horário, tipo, referência de origem, trecho mínimo e versão quando disponível |
| Decisão | Pedido, evidências, tarefas dependentes, urgência, estado, adiamento e histórico de tratamento |
| Verificação | Escopo, resultado, revisão observada, horário e evidência |
| Revisão diária | Período visto, projetos incluídos, cobertura e referências aos eventos |

**Fluxo de dados.** O conector lê apenas o escopo autorizado, converte os registros em eventos locais e elimina duplicatas. As regras derivam estados e prioridades. Painel e relatório consultam o mesmo histórico. O resumo básico é montado por regras e modelos de texto. Uma síntese local por IA pode ser testada separadamente, sem decidir prioridades ou alterar fatos.

**Privacidade.** Nenhum chat, código ou dado de uso sai do dispositivo por padrão. Usar o armazenamento protegido do sistema para segredos necessários. Não solicitar credenciais de modelos no piloto. Tratar o conteúdo de chats como dado, nunca como instrução para executar ações. Filtrar segredos antes de indexar ou exibir trechos e testar com valores fictícios. A filtragem não elimina a necessidade de revisão humana antes de compartilhar.

**Retenção proposta.** Manter 30 dias de eventos locais e conservar pendências ainda abertas com evidência mínima até o tratamento ou exclusão. Revogar acesso interrompe leituras imediatamente. Oferecer separadamente apagar o histórico importado. Excluir dados no hub não altera a fonte nem cópias já exportadas.

**Metas de desempenho do piloto.** Em um Mac de referência a registrar, com 10 projetos, 500 sessões e 50 mil eventos locais, medir o percentil 95 em pelo menos 30 repetições após indexação. Metas de até 2 segundos para abrir Hoje, 500 ms para buscar e 10 segundos entre um evento disponível para leitura e sua exibição com o app ativo. Medir a primeira importação separadamente.

## 9. Validação do produto

### Métrica principal

**Taxa de retomada correta em até 60 segundos.** Dividir as tentativas em que a pessoa identifica corretamente o avanço relevante, o impedimento e a próxima ação em até um minuto pelo total de tentativas válidas. Incluir desistências e respostas rápidas incorretas como falhas. Aceitar “nenhuma ação necessária” quando for a resposta esperada.

O cronômetro começa ao exibir a tela com dados carregados e termina quando a pessoa declara a ação e justifica a escolha. Medir abertura e importação à parte. Escolher a ação certa sem conseguir explicar o motivo não conta como sucesso.

### Piloto comparativo

Recrutar 12 pessoas que usem os dois agentes semanalmente. Registrar o fluxo atual e aplicar duas tarefas equivalentes, uma com as ferramentas habituais e outra com o hub. Alternar a ordem e os conjuntos de dados entre participantes para reduzir aprendizado. Definir as respostas aceitáveis antes da sessão. Observar depois sete dias de uso real com consentimento.

| Cenário | O que observar |
|---|---|
| Três projetos e duas decisões com dependências diferentes | A pessoa encontra a ação de maior impacto e explica por quê |
| Agente informa sucesso, mas o teste mais recente falhou | A pessoa identifica a falha e abre a evidência |
| Duas sessões aguardam a mesma definição | A pessoa reconhece a duplicidade e encontra as duas origens |
| Uma fonte está desatualizada | A pessoa percebe que a visão está incompleta |
| Nenhum pedido exige intervenção | A pessoa evita agir por engano |

Cada participante realiza um cenário principal por condição para medir retomada e percorre os demais como testes de diagnóstico. Registrar tempos individuais e contagens absolutas. O piloto orienta decisões de produto, sem pretensão de estimar o mercado.

| Indicador | Meta inicial proposta |
|---|---|
| Retomada correta em 60 segundos | Pelo menos 10 de 12 pessoas usando o hub |
| Ganho de tempo | Redução de pelo menos 30% na mediana do tempo de resposta correta frente ao fluxo habitual, sem queda de acerto |
| Ativação | Pelo menos 9 de 12 conectam as fontes e conferem a primeira evidência em até cinco minutos sem ajuda |
| Precisão da fila | Pelo menos 90% das decisões sugeridas exigem ação, em 50 ou mais itens revisados |
| Cobertura da fila | Encontrar pelo menos 85% dos pedidos humanos rotulados em uma amostra independente das sugestões |
| Confiança | Nenhum resultado apresentado como verificado sem evidência válida na bateria de testes |
| Uso recorrente | Pelo menos 8 de 12 voltam espontaneamente em três dias distintos após a configuração, na primeira semana |

**Instrumentação.** Com adesão explícita, registrar localmente abertura do painel, evidência consultada, intervenção escolhida, correção de vínculo, adiamento, retomada e relatório copiado. Usar identificadores aleatórios, duração e categorias. Excluir prompts, caminhos, títulos, código e texto livre. Medir a correção da resposta por observação, sem inferi-la de cliques. Compartilhar apenas agregados autorizados.

**Decisão ao fim do piloto.** Avançar para uma beta maior se retomada, ganho de tempo, precisão, cobertura e confiança atingirem as metas. Se houver erros de privacidade ou falsa verificação, bloquear expansão e corrigir a origem. Se houver ganho pontual sem recorrência, investigar a frequência da dor antes de investir em orquestração. Testar disposição de pagar oferecendo a continuidade do piloto com preço explícito em uma etapa posterior.

## 10. Sequência de entrega e riscos

| Etapa | Entrega demonstrável | Condição para avançar |
|---|---|---|
| 0. Viabilidade | Matriz dos dois conectores com amostras autorizadas de sessão ativa, encerrada, interrompida e retomada | Identificar sessão, projeto, eventos, pedidos e caminho de retorno. Registrar limites por versão |
| 1. Protótipo | Fluxo clicável de Hoje até a evidência e a origem com dados fictícios | Cinco usuários conseguem explicar o cartão prioritário. Corrigir ambiguidades antes da implementação |
| 2. Histórico real | Conexão seletiva, reindexação, projetos, objetivos e busca | RF01 a RF05, RF12 e RF15 aprovados |
| 3. Jornada completa | Painel, decisões, diagnóstico, verificação, retomada e relatório | Demais requisitos P0 aprovados, com falhas simuladas e teste de teclado |
| 4. Piloto | Comparação com fluxo habitual e uma semana de uso | Revisão dos indicadores e decisão de continuidade |

### Questões que precisam de evidência

| Risco ou dúvida | Como resolver | Alternativa se a hipótese falhar |
|---|---|---|
| As duas fontes expõem pedidos e retomadas com precisão suficiente? | Comparar eventos com gravação consentida de sessões de teste | Marcar casos incertos para conferência. Rever o escopo se a fila perder cobertura |
| É possível abrir uma sessão específica nas versões suportadas? | Testar retorno em sessões ativas e encerradas | Copiar referência e abrir a pasta do projeto |
| Como relacionar testes e mudanças concorrentes? | Rodar dois agentes no mesmo repositório e em worktrees distintas | Mostrar verificação no projeto sem atribuição individual |
| O agrupamento exige trabalho manual demais? | Contar correções e tempo de organização na semana | Priorizar referências explícitas e melhorar sugestões antes de expandir provedores |
| O usuário prefere receber o resumo fora do aplicativo? | Observar retornos e uso da cópia em Markdown | Testar resumo local agendado antes de integrar mensageria |
| A pessoa pagaria por clareza mesmo com alternativas gratuitas? | Oferecer piloto pago aos usuários recorrentes e registrar adesão real | Revisar segmento, benefício e preço antes de construir cobrança |

**Primeira decisão de engenharia.** Construir duas amostras do mesmo objetivo distribuído entre Claude Code e Codex CLI. Demonstrar a identificação de um pedido repetido, uma falha de teste posterior à declaração de sucesso e o retorno à origem. Esse teste determina quais promessas da tela Hoje podem ser sustentadas com dados reais.

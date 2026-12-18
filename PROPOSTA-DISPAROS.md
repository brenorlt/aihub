# Proposta · AIHub como central de disparo de subagentes

Rascunho para decisão. Nada no código mudou ainda.

## A ideia em uma frase

O AIHub deixa de ser um lugar para ver conversas e passa a ser onde você **dispara um time de agentes e entende, a qualquer momento, o que cada um está fazendo, o que entregou e o que falta**.

Ferramentas de disparo de agentes já existem. A diferença do AIHub é a **clareza**: cada subagente tem um contrato visível (o que foi pedido, onde pode mexer, como saber que terminou), e a tela sempre mostra **pedido × feito × provado**.

## O que já existe e dá para reaproveitar

Boa parte do motor já está pronta, mas fica escondida atrás das telas de leitura de histórico (Início, Conversas, Salvos, Projetos).

| Já existe | Onde está |
| --- | --- |
| Disparo de Claude Code e Codex pela linha de comando, com sessão retomável | Atividades (`Activity.swift`) |
| Divisão em até 4 subagentes, cada um no seu worktree e na sua branch | Subagentes + Worktrees |
| Papéis (implementar, revisar), escolha de agente pela cota restante | `HubPlan.organize` |
| Arquivos alterados por subagente, lidos dos eventos de cada CLI | Alterações (`Changes.swift`) |
| Cancelar um subagente e as subtarefas dele | `RunControl.swift` |
| Revisão lado a lado, conflitos por trecho e integração com commit | Revisar e integrar (`MergeReview.swift`) |
| Relatório do que foi feito no período | Resumo |

## O que falta para ser um disparador de verdade

1. **O plano não passa por você.** Hoje a divisão é automática: ou uma regra simples (pedido com 40+ caracteres vira "implementar + revisar"), ou linhas `claude:`/`codex:`, ou o próprio agente decide. Os subagentes começam a rodar na hora, sem você ver nem ajustar o plano.
2. **Falta contrato por subagente.** Cada um recebe só um texto. Não há escopo de arquivos, critério de pronto nem dependência ("o revisor espera o implementador").
3. **A execução mostra estado, não progresso.** Você vê "Em andamento", mas não o passo atual, os comandos rodados, os testes ou por que algo travou.
4. **A entrega não fecha o ciclo.** Não há uma checagem de "o que foi pedido foi feito e provado?" antes de integrar.
5. **Limite fixo de 4 subagentes e um só nível de divisão.**
6. **A tela inicial é o leitor de conversas**, não o disparo.

## Como ficaria

Um fluxo em quatro etapas, numa tela só:

**1. Missão.** Você escreve o objetivo e escolhe o projeto. Opcionalmente cola critérios ("os testes passam", "sem mudar a API pública").

**2. Plano (você aprova).** O AIHub pede ao agente principal um plano estruturado e mostra os subagentes como cartões editáveis:
- agente (Claude Code ou Codex) e papel;
- objetivo em uma frase;
- escopo: pastas ou arquivos onde pode mexer;
- critério de pronto: o que prova que terminou (teste, comando, arquivo);
- depende de: quais cartões precisam terminar antes.

Você ajusta, remove ou adiciona e clica em **Disparar**.

**3. Execução em pistas.** Uma faixa por subagente, com:
- fase e **passo atual em uma frase** ("rodando os testes de checkout");
- arquivos tocados e comandos rodados, em tempo real;
- tempo e cota consumida;
- quem está **esperando você** sobe para o topo, com a pergunta e as opções.

**4. Entrega.** Para cada subagente, lado a lado: o que foi pedido, o que ele diz que fez e o que foi **provado** (critério de pronto checado, testes, diff). Depois você integra o que foi aprovado (o merge guiado que já existe) e recebe a síntese final.

O histórico de conversas antigas vira uma aba secundária, ou sai do produto (decisão abaixo).

## Proposta de fases

Cada fase vira um PR testável.

**Situação:** Fase 1 implementada na branch `fase-1-plano-aprovavel`. Ela segue os padrões recomendados nas decisões abaixo (o agente principal propõe e você edita, histórico mantido como aba secundária, limite de 4 subagentes, nome "Disparos"). Subagentes vem ligado por padrão e pode ser desligado a cada tarefa (antes se chamava Equipe e começava desligado). Tudo isso pode mudar com as suas respostas.

| Fase | Entrega | Reaproveita |
| --- | --- | --- |
| 1 · Plano aprovável | Tela **Disparos** como inicial. Plano em cartões editáveis antes de rodar, com objetivo, escopo e critério de pronto. Fim da regra dos 40 caracteres. | Atividades, Subagentes, worktrees |
| 2 · Pistas ao vivo | Passo atual, comandos, testes e cota por subagente. Dependências simples. Limite de paralelismo configurável (acima de 4). | Alterações, cancelamento, consulta de cota |
| 3 · Entrega com prova | Checagem do critério de pronto, visão pedido × feito × provado, integração em lote e síntese. Landing e README atualizados para o novo posicionamento. | Revisar e integrar, Resumo |

## Decisões que preciso de você

1. **Histórico de conversas:** manter como aba secundária ou remover do produto?
2. **Quem monta o plano:** o agente principal propõe e você edita (recomendado), ou você monta do zero?
3. **Paralelismo:** qual o limite de subagentes rodando ao mesmo tempo? Mais agentes consomem a cota das suas contas mais rápido.
4. **Nome da tela:** "Disparos", "Missões" ou outro?
5. **Referências:** o que você gosta no grok-bot e no openbot? Um link ou uma descrição ajuda a não reinventar o que eles já fazem bem.

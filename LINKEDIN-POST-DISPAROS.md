# Post do LinkedIn · AIHub como disparador de subagentes

Rascunho. Não publicado.

> **Antes de publicar:** espere a beta 0.12 entrar no ar (PR da beta mergeado e a Vercel mostrando "AIHub 0.12" no site). A 0.11.1 não tem o plano, as pistas nem a fila.

## Post

A primeira versão do AIHub mostrava o que o Claude Code e o Codex já tinham feito. Eu queria saber o que eles iam fazer antes de começarem.

Então mudei a direção do app.

Agora você escreve a tarefa e o agente principal não sai executando. Ele devolve um plano em cartões, um por subagente: qual agente, qual papel, o objetivo, onde ele pode mexer e como saber que terminou.

Nada roda antes de você aprovar. Dá pra trocar o agente de um cartão, apagar outro, apertar o escopo ou dizer que o revisor só começa depois de quem implementou.

Quando você dispara, cada subagente ganha uma cópia própria do projeto (um git worktree) e uma pista na tela. Nela aparece o comando que ele está rodando agora, quantos testes passaram ou falharam, quais arquivos mexeu e há quanto tempo está nisso.

Também tem fila. Por padrão rodam 4 ao mesmo tempo, dá pra subir até 8. Cada subagente gasta a cota da sua conta, então achei melhor esse número ficar visível e na sua mão.

Pra mim o diferencial é esse: clareza sobre o que cada agente está fazendo enquanto ele faz.

Continua gratuito, em beta, só pra macOS com Apple Silicon por enquanto.

Se você já roda mais de um agente ao mesmo tempo: o que precisaria aparecer na tela pra você confiar no que eles entregam?

Link no primeiro comentário.

P.S.: quem baixou a primeira beta precisa baixar de novo. A versão nova já está no mesmo link.

#ClaudeCode #Codex

## Primeiro comentário

Download da beta gratuita (macOS 14+, Apple Silicon): https://aihub-livid.vercel.app

## Ganchos alternativos

Cada um parte de uma ideia diferente. Troque só a primeira linha (ou as duas primeiras) do post.

1. **Número primeiro (a fila):**
   > 4 subagentes rodando ao mesmo tempo, cada um na sua cópia do projeto, e uma tela que mostra o comando que cada um está rodando agora.
2. **A aprovação:**
   > No AIHub, nenhum agente começa a mexer no código antes de você aprovar o plano dele.

## Notas

- Fórmula: virada de direção (antes x agora). O contraste da abertura é o único do post.
- 1.400 caracteres, 22 frases, sem travessão. O gancho cabe antes do "ver mais".
- A pergunta do fim pede uma resposta concreta, não "o que vocês acham?".
- Postar de terça a quinta, entre 7h30 e 9h, costuma render mais.
- Um print das pistas ajuda bastante: `docs/fase-2/pistas-escuro.png`.

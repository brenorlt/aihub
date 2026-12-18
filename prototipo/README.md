# AIHub · protótipo do hub de agentes

Abra `dist/index.html` diretamente no navegador. O arquivo contém a aplicação, fontes e ícones. Não há backend, autenticação, acesso a pastas pessoais ou chamadas aos provedores.

A demonstração começa em Hoje. Explore a regra de reembolso, compare as duas conversas e adie ou trate a decisão. Em Entregas recentes, confira a falha no teste da última parcela. Em Relatórios, revise a prévia em Markdown antes de copiar. Na faixa de conexão no topo, simule uma falha de sincronização. O botão Demonstração oferece o fluxo de primeiro acesso e a opção de reiniciar.

As escolhas são armazenadas no localStorage do navegador quando disponível. A atividade é ilustrativa e usa 17/12/2026 como referência. Os adiamentos seguem o relógio real. Os botões de retomada abrem simulações de conversas.

## Desenvolvimento

Use Node.js e execute `npm ci`, depois `npm run dev`. Para recompilar o HTML, use `npm run build`. Para o teste de navegação, instale o Chromium com `npx playwright install chromium` e rode `npm test`.

- `src.jsx` reúne navegação, ações e regras da simulação.
- `data.js` contém os projetos e registros fictícios.
- `style.css` concentra os componentes e o layout responsivo.
- `Art.jsx` contém o símbolo vetorial.
- `test.mjs` percorre os fluxos principais e confere a largura em sete tamanhos.

## Identidade visual

A nova direção usa a [Seelo](https://seelo.com.br/) como referência visual. O botão de lua ou sol na navegação alterna entre claro e escuro. No primeiro acesso o AIHub segue a preferência do sistema. Escolhas manuais ficam salvas neste navegador. As fontes Geist e Geist Mono estão incorporadas no HTML. A paleta fica em `themes.css` e o controle de aparência em `Themes.jsx`.

Após a compilação, execute `node identities.mjs` para testar os modos, a persistência e os contrastes de componentes selecionados. A versão anterior com três temas foi preservada em `../AIHub-anterior.html`.

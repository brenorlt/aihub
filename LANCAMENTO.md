# AIHub 0.12 · Beta pública gratuita

[Landing page](https://aihub-livid.vercel.app) · [Download do DMG](https://aihub-livid.vercel.app/assets/AIHub-0.12.0-beta-macOS-arm64.dmg) · [SHA-256](https://aihub-livid.vercel.app/assets/AIHub-0.12.0-beta-macOS-arm64.dmg.sha256)

Compatível com macOS 14 ou superior em Apple Silicon. O DMG inclui o app e um atalho para Aplicativos. A assinatura é ad hoc, sem Developer ID ou notarização da Apple. O macOS pode bloquear a abertura. O [guia de instalação](https://aihub-livid.vercel.app/#install) explica a verificação do arquivo e os [avisos da Apple](https://support.apple.com/pt-br/102445). Windows e Linux estão em desenvolvimento.

## Novidades da 0.12

- **Disparos** é a tela inicial. Com **Subagentes** ligado (padrão), o agente principal propõe um plano em cartões e nada roda antes da sua aprovação.
- Cada cartão tem agente, papel, objetivo, onde mexer, critério de pronto e, se quiser, de quem ele depende.
- O quadro **Pistas** mostra cada subagente ao vivo: passo atual, comandos, testes, arquivos e tempo. A fila respeita o limite de subagentes ao mesmo tempo (padrão 4, até 8).

## Atualizar a beta

A partir da raiz do projeto, use as ferramentas de linha de comando do Mac, Python 3.9 ou superior e Node com Playwright instalado em prototipo. Para atualizar apenas o site, mantenha o DMG publicado e execute somente os dois últimos comandos.

```sh
bash macos/Tools/test.sh --all
./macos/package-beta.sh
python3 tools/prepare-site.py --beta
node prototipo/test-landing.mjs beta
```

- O empacotamento gera o DMG, verifica a imagem montada, copia o app, valida a assinatura local e executa o autoteste. O gerador atualiza o tamanho do arquivo e o SHA-256. Use um novo número de versão para cada nova distribuição do binário e atualize a versão e os links em `landing-page/index.html` junto com `macos/Info.plist`.
- A pasta [dist/beta-publica](dist/beta-publica/index.html) contém só os arquivos públicos. [dist/beta-publica.zip](dist/beta-publica.zip) é o pacote do site para hospedagem. O instalador é o DMG dentro de assets.
- O site está na Vercel (projeto `aihub`, conectado ao repositório público `brenorlt/aihub`). O [vercel.json](vercel.json) publica `dist/beta-publica/` sem build. Para uma nova publicação, gere a pasta com os comandos acima numa branch e abra um PR: a `main` só aceita mudanças por PR. Depois do merge, a Vercel publica sozinha. Retire arquivos de versões obsoletas antes do commit e confira o endereço sem login.
- Teste o site publicado com `ORBIT_TEST_URL=https://aihub-livid.vercel.app/ node prototipo/test-landing.mjs beta`. O teste compara o download com a versão local, verifica o SHA-256, monta o disco e testa o app copiado e o Pix. Para validar a primeira abertura com quarentena, use o Safari em outro Mac com as proteções ativas.
- O contato público para relatos é brenotolentino.dev@gmail.com. A meta de US$ 99 representa um ano do programa da Apple. O site não monitora contribuições nem informa um total recebido.

## Retirar temporariamente o download

Gere a versão sem instalador com `python3 tools/prepare-site.py` e execute `node prototipo/test-landing.mjs preview`. Troque o `outputDirectory` do [vercel.json](vercel.json) para `dist/pre-lancamento`, publique por PR, e verifique que os endereços diretos do DMG e do SHA-256 deixaram de responder.

## Versão futura com Developer ID e notarização

A beta usa o identificador `local.orbit.mac.beta`. A prévia interna usa `local.orbit.mac.preview`. Os dois compartilham o diretório de atividades, com preferências em domínios distintos. Feche uma versão antes de abrir a outra. Os procedimentos abaixo são para a futura edição notarizada, em ZIP.

1. Confira a participação no [Apple Developer Program](https://developer.apple.com/programs/enroll/). Instale o certificado [Developer ID Application](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/) e a chave privada correspondente no Chaves. Para identificar a assinatura, use `security find-identity -v -p codesigning`.
2. Escolha um identificador de pacote estável em formato de domínio invertido. A versão interna usa `local.orbit.mac.preview`. Com outro identificador, as preferências do macOS começam em outro domínio. O diretório dos históricos continua em `~/Library/Application Support/Orbit`. Evite executar a prévia e a versão pública simultaneamente.
3. Configure o perfil local de notarização pelo comando interativo `xcrun notarytool store-credentials orbit-notary`. Mantenha credenciais no Chaves. Configure as variáveis de ambiente abaixo na sessão que fará a distribuição.

| Variável | Valor |
| --- | --- |
| `ORBIT_SIGN_ID` | Hash da identidade Developer ID Application |
| `ORBIT_BUNDLE_ID` | Identificador público definitivo do app |
| `ORBIT_NOTARY_PROFILE` | Nome do perfil salvo, por exemplo `orbit-notary` |

### Verificações locais

```sh
bash macos/Tools/test.sh --all
node prototipo/test-landing.mjs
./macos/release.sh --check
```

O último comando verifica a disponibilidade das ferramentas, a identidade e as variáveis. Não envia arquivos. A autenticação na Apple é verificada durante a submissão.

### Envio para a Apple e geração do site final

Quando houver autorização para enviar o aplicativo à Apple, execute na raiz do projeto.

```sh
./macos/release.sh --submit
node prototipo/test-landing.mjs release
```

O script compila com otimização, assina com Hardened Runtime e carimbo de tempo, envia o ZIP à Apple, aguarda a aprovação e anexa o comprovante ao app. O gerador avalia o app antes e depois da compactação, testa o executável extraído e inclui na página o Pix do pacote. Em caso de erro, verifique a saída e a versão dos arquivos antes de publicar. Uma pasta de lançamento anterior pode continuar em disco. Consulte o [guia da Apple para distribuição direta](https://developer.apple.com/macos/distribution/).

## Validação final

- Disponibilize `dist/lancamento/` em ambiente de teste HTTPS. Baixe pelo Safari em outro Mac, de preferência um com macOS 14. Abra o ZIP, arraste o AIHub para Aplicativos e abra normalmente, com as proteções do sistema ativas.
- Comece pela demonstração. Teste Claude Code e Codex em uma pasta de teste, com as respectivas contas, antes de anunciar compatibilidade em produção. Os testes automatizados usam agentes simulados. Confira cancelamento, retomada, permissões, retenção e revisão de arquivos.
- Confira o ZIP e o arquivo SHA-256, a versão, o Pix e os links. Publique a pasta de lançamento no endereço definitivo. Se precisar retirar o download, restaure a pasta de pré-lançamento e retire o ZIP público e suas cópias de cache.

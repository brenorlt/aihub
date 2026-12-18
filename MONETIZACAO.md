# AIHub gratuito com apoio voluntário

Acesso gratuito ao aplicativo completo. Sem cobrança do AIHub por agente, projeto ou recurso. Claude Code e Codex continuam vinculados às contas do usuário. Quem quiser pode contribuir com o desenvolvimento pagando um café.

## Onde o convite aparece

A landing page separa o download da seção de apoio. No app, o convite fica na barra lateral, nos Ajustes e na prévia do relatório. Ele só abre quando o usuário escolhe **Pagar um café**. Não há lembretes automáticos, bloqueios ou pedidos de apoio dentro das conversas.

## Ativação

O AIHub usa um QR Code Pix estático sem valor definido. Quem apoia digita o valor no aplicativo do banco, conforme o [fluxo de pagamento do Banco Central](https://bcb.gov.br/content/estabilidadefinanceira/pix/Regulamento_Pix/IV_RequisitosMinimosparaExperienciadoUsuario.pdf#page=28). O fluxo dispensa servidor e credenciais.

1. No banco do recebedor, gere um QR Code Pix estático para múltiplos pagamentos e deixe o campo de valor em branco. Prefira uma chave aleatória. O código contém dados públicos do recebedor e ficará acessível no site e no pacote do Mac.
2. Cole o texto completo de **Pix Copia e Cola** em [macos/Pix.txt](macos/Pix.txt). Deixe o arquivo vazio para desabilitar o recebimento.
3. Na pasta `macos`, execute `./package-beta.sh`. O [gerador](macos/Tools/PixAssets.swift) verifica a estrutura, o CRC, o uso estático e a ausência de valor definido. Um código inválido interrompe a geração. O app inclui a imagem e o texto em `Resources/Pix.json`. O site recebe a mesma configuração em `landing-page/assets/offer.js`.
4. Antes de distribuir, escaneie o QR Code e teste o Pix Copia e Cola no banco. Confira o destinatário e o campo de valor livre. Cancele antes de confirmar. A validação local não verifica a titularidade da conta.

Para trocar ou remover a chave, gere e distribua outra versão do aplicativo e atualize o site. Cópias já instaladas mantêm o código anterior. O AIHub não recebe confirmação de pagamento nem armazena informações de quem contribuiu.

## O que avaliar no primeiro mês

O objetivo inicial é cobrir parte da manutenção e saber se alguém fora do círculo pessoal escolhe contribuir. Acompanhe as contribuições efetivamente recebidas no extrato da conta de recebimento. Registre quantidade, valor bruto, taxas e valor líquido por mês. Um café avulso não representa receita recorrente.

| Contribuições no mês | Valor médio ilustrativo | Total bruto |
| ---: | ---: | ---: |
| 0 | R$ 15 | R$ 0 |
| 5 | R$ 15 | R$ 75 |
| 20 | R$ 15 | R$ 300 |
| 50 | R$ 15 | R$ 750 |

Os valores são exemplos de cálculo. Ainda não temos dados de conversão do AIHub. Pergunte a quem voltou a usar o app qual tarefa ficou mais fácil e se a pessoa recomendaria o AIHub a outro desenvolvedor. O aplicativo não coleta telemetria para esse fim.

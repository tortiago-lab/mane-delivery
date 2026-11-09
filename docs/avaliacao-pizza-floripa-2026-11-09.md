# Avaliação da Pizza Floripa — 09/11/2026

**Conclusão:** há condições técnicas para um teste real acompanhado, mas ainda
não há evidência suficiente para considerar a operação validada para divulgação
ao público. O dono informou que ainda não concluiu um pedido com Pix pago e
confirmação do recebimento no painel.

## Verificações realizadas

| Item | Evidência | Resultado |
| --- | --- | --- |
| Endereço público da loja | `https://manedeliveryapp.com.br/restaurante/pizza-floripa` respondeu HTTP 200 com o bootstrap Flutter | Disponível |
| Loja ativa e aberta | Configuração pública `active=true`, `isOpen=true` | Habilitada |
| Cardápio cadastrado | Consulta pública retornou 13 produtos: 8 em Pizza e 5 em Bebidas | Todos com preço numérico válido e URL de imagem; não foi confirmado o carregamento de cada foto |
| Recebedor Mercado Pago | `/mercadopago/connection` retornou `production_credentials_verified` para o recebedor configurado | Credenciais verificadas; chave pública e segredo do webhook configurados |
| Cobranças reais | Diagnóstico informou `selectedMode=production`, `newChargesEnabled=true` | Habilitadas |
| Disponibilidade por loja | `/mercadopago/availability?restaurantId=pizza-floripa` retornou `available=true`, `mode=production` | Disponível para a Pizza Floripa |
| WhatsApp automático | `/whatsapp/health` retornou `enabled=false`, `configured=false` | Não ativo; os avisos devem ser acompanhados no painel |
| Testes do cliente | Suíte Flutter antes do ajuste visual da sugestão | 106 testes passaram |
| Testes do servidor | Suíte Node com serviços externos simulados | 137 testes passaram |
| Testes do painel | Suíte Flutter | 15 testes passaram |

Os testes automáticos não substituem a compra real: eles não comprovaram que um
pagamento realizado no aplicativo do banco foi recebido e confirmado na operação
do restaurante.

## Pontos ainda sem validação completa

1. **Compra Pix até o painel:** criar um pedido, pagar, verificar a atualização
   automática da tela e conferir o mesmo pedido como pago no painel, com valor,
   produtos e endereço corretos. Também conferir o recebimento na conta certa.
2. **Cadastro no celular:** validar o Google após o erro relatado anteriormente e
   conferir a alternativa de cadastro manual. Os testes simulados passaram, mas
   não houve entrada em uma conta Google real nesta avaliação.
3. **Operação do restaurante:** conferir alerta de novo pedido, mudança das etapas
   e conclusão da entrega em uma sessão autenticada do painel. Não havia uma
   sessão administrativa disponível para reproduzir esse fluxo.
4. **Publicação:** não houve confirmação de `Deploy complete!` após a correção da
   duplicação local. As melhorias mais recentes precisam ser publicadas antes da
   conferência final no celular.
5. **Informações de atendimento:** o horário público está como `seg a sex`, sem
   horas. Confirmar os horários efetivos, bairros atendidos, taxas e prazo antes
   de divulgar o link.

## Limite do teste de navegador

Foi tentada a abertura real no Chromium em tela de celular. O ambiente de
avaliação bloqueou as conexões ao CDN `www.gstatic.com` que fornece o CanvasKit e
a `fonts.gstatic.com`; por isso a interface Flutter não pôde ser inspecionada
completamente neste ambiente. Isso é uma limitação da rede de teste e não foi
classificado como falha da loja para os clientes.

Não foram criados pedidos, realizadas cobranças, enviados avisos de WhatsApp nem
alteradas configurações de produção nesta avaliação.

A conexão automática de novas contas Mercado Pago é uma preparação separada,
ainda sem ativação. Ela não é necessária para a Pizza Floripa usar a conta já
configurada.

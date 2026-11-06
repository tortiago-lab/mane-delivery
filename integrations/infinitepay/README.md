# Mané Delivery — InfinitePay (implementação em andamento)

**Status:** módulo inicial de validação pronto; integração de pagamentos **NÃO está ativa**.
Nenhum arquivo de checkout, regra de produção ou credencial foi alterado.

## Descobertas no código atual

- App Flutter Web usa Firebase Auth (login anônimo) e Firestore.
- Coleção de pedidos: `pedidos`; campos atuais incluem `total`, `paymentMethod`, `paymentStatus`, `status`.
- As regras atuais permitem que cliente crie pedidos com total enviado pelo navegador.
- As regras permitem ao restaurante modificar `paymentStatus`. Isso **não pode**
  ser utilizado para autorizar pagamentos InfinitePay.
- O painel do estabelecimento está em outro repositório.

## Arquitetura prevista

1. O cliente autenticado solicita checkout ao Cloudflare Worker.
2. O Worker verifica Firebase ID Token e vínculo do pedido com o cliente.
3. O Worker obtém preços, extras, frete e descontos de fontes confiáveis
   (a modelagem efetiva deve ser inspecionada antes da implementação).
4. O Worker cria tentativa de pagamento imutável, com `order_nsu` único,
   `restaurantId`, InfiniteTag validada, `amountCents` e estado pendente.
5. O Worker chama `POST https://api.checkout.infinitepay.io/links`, guarda
   a URL da cobrança e retorna o checkout ao app.
6. A InfinitePay chama o webhook público. **Não há assinatura no webhook.**
   O webhook é apenas um sinal para iniciar verificação, nunca prova de pagamento.
7. O backend encontra uma cobrança existente usando o `order_nsu` do evento
   e verifica que `transaction_nsu` e `invoice_slug` estão presentes.
8. O backend chama `POST https://api.checkout.infinitepay.io/payment_check`
   com handle vinculado à loja, `order_nsu`, `transaction_nsu` e `slug`.
9. Verifica `success=true`, `paid=true`, `amount` exato em centavos e
   vínculo entre tentativa, loja e pedido, antes de alterar pagamento.
10. Uma transação atômica no Firestore marca pagamento como pago apenas uma vez,
    salvando identificador da transação. Webhooks repetidos não duplicam efeitos.
11. Retorno do navegador jamais marca pedido como pago; apenas consulta estado.
12. Reconciliar notificações perdidas com um mecanismo seguro de consulta.

## Segurança obrigatória antes de publicar

- Proibir escritas de cliente/restaurante nos campos de pagamento verificado.
  Criar campo separado para mera declaração manual do Pix antigo, se necessário.
- Não aceitar `amountCents`, InfiniteTag ou destino financeiro como parâmetros
  autoritativos enviados pelo navegador.
- Impedir alteração de carrinho, preços ou frete depois da criação da tentativa.
- Considerar que a API não oferece split. Uma conta InfinitePay validada por loja.
- Guardar chaves somente no servidor, preferindo `single_payment` e
  `valid_until` quando API Key estiver disponível.
- Lidar com cancelamentos e estornos; definir política de pedidos em processamento.
- Configurar Firestore REST com conta de serviço de privilégio mínimo no Worker.
- Não publicar secrets nem credenciais em GitHub.
- Testar pagamentos reais de valor baixo; InfinitePay não oferece sandbox.
- **Nunca fazer deploy automaticamente.**

## Testes locais do validador

```sh
node --test integrations/infinitepay/verify-payment.test.mjs
```

O verificador puro nesta pasta é apenas uma peça da integração segura. Ele não
deve ser chamado com dados de confirmação vindos diretamente do navegador.

Documentação: https://www.infinitepay.io/checkout-documentacao

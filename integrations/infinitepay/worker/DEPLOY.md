# Worker InfinitePay — preparação para deploy

## Status
Backend de recepção/validação de webhook **parcial**, checkout desativado intencionalmente. **Não usar para pagamentos em produção** até implementar validação independente de preço e ativação do fluxo.

## Publicação do servidor de testes

1. Instale Node.js e execute `npm install` dentro desta pasta.
2. Faça login com `npx wrangler login`.
3. Edite `FIREBASE_PROJECT_ID` no arquivo `wrangler.toml` para o projeto Firebase **correto**.
4. Crie conta de serviço com permissões mínimas em projeto Firebase dedicado a teste. Armazene o JSON **somente no Secret** da Cloudflare: `npx wrangler secret put FIREBASE_SERVICE_ACCOUNT_JSON`.
5. Rode `npm run deploy`.
6. Verifique `https://mane-delivery-pagamentos.<seu-subdominio>.workers.dev/health`.

## Segurança / próximas alterações obrigatórias

- O endpoint `/checkout` retorna 503 por design. A cobrança só poderá ser ativada quando o Worker recalcular o carrinho com dados confiáveis, incluindo adicionais, descontos e frete, e verificar a titularidade da InfiniteTag.
- O webhook só confirma tentativas previamente autorizadas pelo servidor em `infinitepay_payments/{order_nsu}`; essa criação ainda não foi implementada.
- As regras Firestore de produção precisam impedir o lojista de declarar InfinitePay como pago. A regra atual permite editar `paymentStatus`.
- O tratamento de webhook de estorno/cancelamento ainda falta. Não ativar cobrança sem ele.
- No primeiro deploy, use credenciais/projeto de teste e não crie cobranças reais.
- Não coloque secrets no GitHub nem neste chat.
- Para integração automática em produção, exigir testes de concorrência, idempotência, chargebacks, controle de contas e totais de pedidos.

Documentação: https://www.infinitepay.io/checkout-documentacao

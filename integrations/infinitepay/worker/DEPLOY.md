# Deploy controlado — Mané Delivery / InfinitePay

## Situação atual
Este Worker **AINDA NÃO DEVE RECEBER PAGAMENTOS REAIS**. O objetivo do
primeiro deploy é confirmar que a infraestrutura consegue executar o Worker.
O endpoint `POST /checkout` retorna **503**, intencionalmente.

O webhook contém uma verificação preliminar com a API InfinitePay,
mas ainda faltam criação autorizada de tentativas, preços de extras,
validação de conta recebedora, tratamento de estorno e
garantias completas de idempotência.

## Código no GitHub
- Repositório privado: `tortiago-lab/mane-delivery`
- Branch: `feature/infinitepay-confirmacao-segura`
- Pasta do Worker: `integrations/infinitepay/worker`
- **Não faça merge em main** antes de finalizar a integração.

## Deploy inicial pelo terminal do seu computador
1. Instale Node.js 22+ e Git.
2. Abra terminal e execute:

```sh
git clone -b feature/infinitepay-confirmacao-segura https://github.com/tortiago-lab/mane-delivery.git
cd mane-delivery/integrations/infinitepay/worker
npm install
npx wrangler login
```

3. No `wrangler.toml`, substitua `CONFIGURE_FIREBASE_PROJECT_ID`
   pelo **Project ID** exato do Firebase. Não altere o projeto Firebase
   nem a versão publicada do app.

4. Antes de dar acesso real ao Firestore, publicar apenas o /health
   sem cadastrar `FIREBASE_SERVICE_ACCOUNT_JSON`:

```sh
npm run deploy
```

5. Acesse:

```text
https://mane-delivery-pagamentos.<seu-subdominio>.workers.dev/health
```

Resposta esperada:

```json
{"service":"mane-delivery-pagamentos","status":"online","livePaymentsEnabled":false}
```

**Não execute testes financeiros nem cadastre credenciais de produção agora.**
É esperado que `POST /checkout` retorne 503.

## Se preferir interface gráfica do Cloudflare
Workers & Pages → Worker `mane-delivery-pagamentos` →
Settings → Build → Git repository, se disponível.
Conecte o repositório privado e selecione a branch de desenvolvimento.
Defina a raiz do projeto como `integrations/infinitepay/worker`
(se a interface permitir diretório raiz) e configure a implantação com
Wrangler; revise se a interface exibida oferece esse fluxo.
**Não conecte a branch main nem ative deploy automático de produção.**

## Configuração posterior de credenciais
O Worker usa `FIREBASE_PROJECT_ID` como variável não secreta.
Para obter acesso ao Firestore, posteriormente teremos que criar
uma conta de serviço dedicada com as permissões mínimas adequadas e
armazenar o JSON usando o secret:

```sh
npx wrangler secret put FIREBASE_SERVICE_ACCOUNT_JSON
```

**NÃO** cole o JSON no chat, no GitHub, no Flutter ou no wrangler.toml.
No primeiro deploy esse secret não é necessário para testar /health.

## Checklist obrigatório antes da primeira cobrança
- [ ] Firebase Auth: verificar ID Token de cada cliente e vínculo do pedido
- [ ] Gerar a tentativa autorizada no servidor e criar checkout /links
- [ ] Recalcular produtos, adicionais, grupos de opções, taxas e descontos
- [ ] Validar InfiniteTag do recebedor e aprovar a loja antes de habilitar
- [ ] Preservar pedido/tentativa com idempotência mesmo após timeout/reload
- [ ] Garantir single_payment / validade conforme API Key da conta da loja
- [ ] Confirmar via payment_check, nunca por redirect ou webhook isolado
- [ ] Tratar cancelamento, reembolso, repetição e eventos fora de ordem
- [ ] Bloquear alterações do status financeiro via clientes e painel
- [ ] Testar o checkout real com pelo menos um restaurante autorizado
- [ ] Conferir alertas e logs sem vazamento de dados sensíveis

## Testes de código (não são testes reais de pagamento)

```sh
node --test ../verify-payment.test.mjs src/pricing.test.mjs
node --check src/index.js
```

Fonte: https://www.infinitepay.io/checkout-documentacao

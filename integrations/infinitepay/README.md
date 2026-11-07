# Mané Delivery — InfinitePay (código integrado, sem publicação automática)

O checkout, as regras e o Worker foram integrados ao código do projeto. Veja **[PRONTO-PARA-PUBLICAR.md](PRONTO-PARA-PUBLICAR.md)** para o roteiro atual. A configuração versionada mantém cobranças desativadas; o estado de produção precisa ser confirmado na Cloudflare. Testes locais não comprovam recebimento real.

## Cadastro simplificado de restaurantes

O painel de cada restaurante inclui o campo **InfiniteTag** (opcional). O responsável poderá preenchê-lo quando quiser. Isso apenas registra um pedido de habilitação; **nunca libera cobranças automaticamente**.

O administrador verifica que a InfiniteTag é da conta do restaurante e aprova no Firestore, no documento `restaurantes/{restaurantId}`, marcando:

- `infinitePayVerifiedHandle`: a InfiniteTag validada, idêntica a `infinitePayHandle`, sem `$`;
- `infinitePayEnabled`: `true`.

O Worker consulta esses valores a cada tentativa. Mudar a InfiniteTag invalida a aprovação anterior. Isso permite adicionar novos restaurantes **sem publicar código novo nem guardar segredo por estabelecimento**. Uma API Key é opcional e fica apenas na Cloudflare, quando houver necessidade dos recursos avançados.

## Métodos e segurança

- O cliente escolhe InfinitePay e paga com **cartão de crédito ou Pix** no checkout da InfinitePay.
- O pedido fica `paymentMethod: 'InfinitePay'` e `paymentStatus: 'Aguardando pagamento'` até a confirmação do servidor.
- O Worker autentica o usuário Firebase, recalcula carrinho, extras e frete e cria a tentativa vinculada ao pedido.
- O webhook não é autenticado criptograficamente: **nunca** marca pedido como pago por si só. O Worker confirma `success`, `paid`, valor e identificadores com `/payment_check`, grava o meio usado `infinitePayCaptureMethod` e atualiza o Firestore com pré-condições de atualização.
- As regras do Firestore impedem o cliente e o estabelecimento de forjar confirmação de pagamentos InfinitePay. Lembre-se: conta de serviço de servidor contorna regras; precisa de IAM restrito.
- A InfinitePay **não oferece split** e cada loja recebe na conta indicada por sua InfiniteTag/chave.
- **Sem API Key, o link pode ser reutilizado e não expira.** O Worker exige liberação adicional `INFINITEPAY_ALLOW_HANDLE_ONLY=true`, atualmente `false`. A flag `INFINITEPAY_ENABLE_CHECKOUT` também está `false`.
- Com API Key por loja, o Worker aplica `single_payment=true` e validade curta.

## Testes e implantação

Veja o guia atualizado **[worker/DEPLOY.md](worker/DEPLOY.md)**, com variáveis, aprovação de lojas, fluxo, riscos, testes e orientação para preservar a versão local.

```bash
node --test integrations/infinitepay/verify-payment.test.mjs integrations/infinitepay/worker/src/pricing.test.mjs integrations/infinitepay/worker/src/legacy-cart.test.mjs integrations/infinitepay/worker/src/merchant-config.test.mjs
```

Código no GitHub **não é publicação no Firebase ou Cloudflare**. O app local em `mane_delivery_v2` tem mudanças próprias: não substituir checkout, `firestore.rules` ou `firebase.json` sem merge e revisão. A InfinitePay não tem sandbox; cobranças de teste são reais. Não habilitar cobranças reais antes de testes de ponta a ponta e estratégia de estornos/reconciliação.

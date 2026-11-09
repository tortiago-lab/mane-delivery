# Mercado Pago — Checkout Transparente

O perfil de produção foi habilitado para Pizza Floripa, na conta verificada. Consulte
[Preparação de produção](PRODUCAO.md) para configurações e limites.

## Ambiente de teste

Esta entrega prepara a API Pagamentos e o Payment Brick para uma única conta
recebedora de teste. **Não está habilitada para pagamentos reais nem conecta
contas de restaurantes por OAuth.** Pix manual e pagamento na entrega continuam.
A InfinitePay permanece OFF.

## Configuração necessária

Use a aplicação Checkout Transparente / API Pagamentos criada pelo responsável.
Nunca coloque Access Token ou segredo de webhook no Flutter, no Git ou no chat.
No Worker existente `mane-delivery-pagamentos`, em Settings → Variables and Secrets:

| Nome | Tipo | Conteúdo |
| --- | --- | --- |
| `MERCADOPAGO_ACCESS_TOKEN_TEST` | Secret | Access Token de teste, texto simples, sem JSON |
| `MERCADOPAGO_PUBLIC_KEY_TEST` | Variable | Public Key correspondente ao mesmo ambiente e vendedor de teste |
| `MERCADOPAGO_TESTER_UIDS` | Variable | UID Firebase dos usuários autorizados a simular, separados por vírgula |
| `MERCADOPAGO_WEBHOOK_SECRET_TEST` | Secret | Segredo de assinatura da configuração de Webhooks de teste |

Preservar os segredos Firebase existentes. O código aceita credenciais `TEST-`
ou uma conta explicitamente identificada como `test_user` pela API. Mesmo assim,
recusa confirmar respostas com `live_mode=true`. Não teste com cartão real.
Use comprador/vendedor e cartões de teste conforme o painel do Mercado Pago.

Na configuração de Webhooks de **teste** do Mercado Pago, selecione pagamentos e:

```
https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev/mercadopago/webhook
```

O backend valida a assinatura `x-signature` e consulta a API oficial. O aviso e
os dados do navegador não são prova de pagamento. São conferidos recebedor,
valor, moeda BRL, pedido, ambiente e identificador da tentativa.

## Publicação de teste após configurar os campos

Cloudflare Builds: manter branch `main`, raiz `integrations/infinitepay/worker`
e build `npm ci`. Somente para habilitar as simulações, usar o comando de deploy:

```
npm run deploy:mercadopago-test
```

O perfil preserva as variáveis do Dashboard (`keep_vars=true`), mas nunca
habilita InfinitePay. O comando anterior `npm run deploy:pizza-floripa` mantém
Mercado Pago OFF. Não alterar essas flags para liberar cobranças reais.

No cliente local, aplicar somente os arquivos revisados com o instalador:

```powershell
git fetch origin main
cmd /c "git show FETCH_HEAD:scripts/aplicar-mercadopago-producao-local.mjs > aplicar-mercadopago-producao-local.mjs"
node .\aplicar-mercadopago-producao-local.mjs
```

Interromper se qualquer comando falhar. O instalador recusa edições locais
não reconhecidas antes de escrever; não cria backup, commit, build ou deploy.

Depois:

```powershell
$env:MERCADOPAGO_TEST_CHECKOUT = "true"
$env:INFINITEPAY_WORKER_URL = " "
firebase deploy --project pede-ai-floripa --only "firestore:rules,hosting:cliente"
```

O hook de build preserva a flag de teste. Sem ela a opção permanece oculta.
A disponibilidade também é consultada no servidor e restrita ao UID autorizado.

## Comportamento e limites

A opção **Mercado Pago (teste)** abre o formulário dentro do Mané Web. Dados de
cartão são tokenizados pelo SDK oficial. O Worker recebe apenas os campos
permitidos e usa os preços do catálogo e o bairro do perfil lidos no servidor.
O e-mail/documento do comprador de teste ainda pode ser solicitado pelo Brick;
a experiência com as credenciais e exigências efetivas do provedor precisa ser
validada, sem prometer eliminar verificações de segurança.

As simulações ficam em `mercadopago_test_orders` e `mercadopago_test_payments`.
Nunca entram em `pedidos`, notificações do restaurante ou estatísticas de vendas.
O cliente não pode marcar as simulações como pagas, nem editar os registros
financeiros. São reutilizadas a tentativa e a chave de idempotência do pedido;
após timeout, a consulta recupera a tentativa pelo identificador externo.
Não recriar cobranças enquanto o resultado anterior estiver incerto.

Uma aprovação aparece como **Pago (teste)**, sem liberação de produção.
O modo de teste não habilita recebimentos reais. A preparação de produção e
estorno integral está em PRODUCAO.md; conexão multi-restaurante/OAuth e
aplicativos móveis nativos permanecem fora do escopo. Cada uma dessas
etapas precisa de implementação/validação própria antes de liberar recebimentos.

## Verificações realizadas sem credenciais reais

- Testes do Worker: autenticação, valores do servidor, recebedor, ambiente,
  assinatura, idempotência e recuperação após timeout.
- Regras Firestore em emulador DEMO, incluindo isolamento das simulações.
- Formulário em Chromium com SDK e API simulados: Pix e confirmação consultada.
- Compilação Flutter Web com a flag de teste.

Ainda não houve pagamento ou teste autenticado contra a API real do Mercado Pago.

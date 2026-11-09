# Mercado Pago — preparação para recebimentos reais

O fluxo de produção está implementado para Mané Web e uma conta recebedora
explicitamente vinculada a um restaurante. **O perfil de produção está habilitado
para Pizza Floripa, recebedor 246001518.**
Nada nesta entrega conecta automaticamente uma conta ou comprova que o Mercado
Pago aprovou Pix/cartão. O teste autenticado com as credenciais da aplicação e a
validação final do fluxo continuam necessários antes da liberação aos clientes.

## O que está preparado

- Payment Brick dentro do Mané, Pix com QR/copia e cola e cartão tokenizado.
- Disponibilidade de produção visível antes do login, com consulta apenas aos
  campos públicos de aprovação da loja. Criar cobrança ou consultar um pedido
  continua exigindo autenticação e validação de propriedade no servidor.
- Preenchimento de nome/e-mail disponíveis no cadastro; validações de CPF,
  contato, antifraude ou emissor ainda podem ser exigidas pelo Mercado Pago.
- Pedido criado como `Aguardando pagamento`, com conta, preços, adicionais,
  frete e totais conferidos no servidor.
- Tentativa e bloqueio do pedido gravados atomicamente antes de cobrar;
  idempotência e recuperação de timeout sem gerar uma segunda cobrança.
- Confirmação por consulta oficial: recebedor, ambiente, pedido, moeda e valor.
  O aviso do webhook ou navegador sozinho nunca confirma um pagamento.
- Notificação assinada, atualização do pedido em `pedidos`, acompanhamento,
  retomada e transições do painel liberadas apenas após pagamento verificado.
- Cancelamento de cobrança pendente e estorno **integral** pelo restaurante,
  com autorização do usuário do painel e conferência oficial antes de cancelar
  o pedido. Uma resposta incerta mantém o pedido para reconciliação.
- Pagamento após cancelamento, estorno externo ou contestação são sinalizados
  para conferência, sem reabrir preparo ou apagar a história financeira.
- Repetir uma aprovação não volta um pedido de `Preparando` para o início.
- Testes e produção têm registros, credenciais e endpoints separados.
  Pausar novas cobranças preserva a conferência das tentativas anteriores.

Cupons ainda usam as outras formas de pagamento. OAuth/múltiplas contas
recebedoras simultâneas, estorno parcial, conciliação bancária automatizada e
checkout nativo Android/iOS não fazem parte desta entrega. O painel recebe os
pedidos por seu stream Firestore; o envio de Web Push continua dependente do
serviço de push existente, sem ser condição para confirmar o pagamento.

## Configuração que falta para ativar

Usar **credenciais de produção da mesma aplicação e da conta recebedora correta**.
Nunca gravar Access Token/segredo de assinatura no Git, Flutter ou conversa.

No Worker `mane-delivery-pagamentos`:

| Campo | Tipo | Conteúdo |
| --- | --- | --- |
| `MERCADOPAGO_ACCESS_TOKEN` | Secret | Access Token produtivo, texto simples |
| `MERCADOPAGO_WEBHOOK_SECRET` | Secret | Assinatura Webhooks de produção |
| `MERCADOPAGO_PUBLIC_KEY` | Variable | Public Key produtiva correspondente |
| `MERCADOPAGO_COLLECTOR_ID` | Variable | ID numérico da conta recebedora, como texto |
| `MERCADOPAGO_RESTAURANT_ID` | Variable | ID do restaurante que deve receber nessa conta |

O servidor consulta `/users/me` e recusa uma conta diferente do collector
configurado, conta fora do Brasil, credenciais `TEST-` ou vendedor marcado como `test_user` em produção.
Não mudar recebedor/credenciais enquanto houver tentativas a conciliar.
Os segredos Firebase já existentes devem ser mantidos.

No documento `restaurantes/{ID}` do Firestore, um administrador deve aprovar:

```
mercadoPagoEnabled: true                   (boolean)
mercadoPagoCollectorId: "ID_CONFIRMADO"    (string)
```

O restaurante não pode modificar essa identidade financeira por conta própria.
O código não aprova automaticamente a conta pessoal do responsável para uma
loja sem essa vinculação explícita.

Na aplicação Mercado Pago, configurar Webhooks **de produção**, evento pagamentos:

```
https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev/mercadopago/webhook/production
```

O backend também envia essa URL na criação da cobrança. Para teste, o endpoint
é `/mercadopago/webhook/test`, com segredo e credenciais de teste próprios.

## Perfil de produção ativado

Perfil: `integrations/infinitepay/worker/wrangler.mercadopago-production.toml`.
Ele usa `keep_vars=true`, preserva as credenciais do Dashboard e mantém:

```
MERCADOPAGO_MODE = "production"
MERCADOPAGO_ENABLED = "true"
MERCADOPAGO_RESTAURANT_ID = "pizza-floripa"
MERCADOPAGO_COLLECTOR_ID = "246001518"
```

Os comandos `npm run deploy:mercadopago-production` e o alias
`npm run deploy:pizza-floripa` publicam esse perfil. O cliente, as regras e o
painel foram publicados pelo responsável; o vínculo no Firestore e a credencial
produtiva foram conferidos antes da ativação. Ainda é necessário validar uma
compra real antes de declarar o fluxo integralmente comprovado.

Para pausar novas cobranças, mudar somente `MERCADOPAGO_ENABLED` para `false`
nesse perfil e publicar, preservando credenciais e identidade para consultas,
webhooks e estornos de pagamentos anteriores. O perfil de teste continua isolado
e nunca habilita InfinitePay.

No cliente, o instalador revisado é `scripts/aplicar-mercadopago-producao-local.mjs`.
Ele aplica apenas os arquivos do checkout, admite as versões anteriores
conhecidas e recusa mudanças locais desconhecidas antes de escrever.
Não cria backup, commit, build ou deploy.

Build de produção do cliente (sem segredos):

```powershell
$env:MERCADOPAGO_TEST_CHECKOUT = "false"
$env:MERCADOPAGO_CHECKOUT = "true"
$env:INFINITEPAY_WORKER_URL = " "
firebase deploy --project pede-ai-floripa --only "firestore:rules,hosting:cliente"
```

Não habilitar as duas flags de build juntas. A opção continua oculta se o
servidor, o recebedor ou a aprovação do restaurante não estiverem disponíveis.
O painel tem o instalador próprio `scripts/aplicar-mercadopago-painel-local.mjs`
no repositório do restaurante; alterações locais são preservadas por merge em
três vias, e conflitos interrompem toda a aplicação.

## Validação antes de liberar

Os testes locais usam chaves fictícias, API/SDK simulados e emulador DEMO. Eles
verificam valores, isolamento, assinatura, cancelamento, estorno e replay.
As compilações web do cliente e painel são verificadas separadamente.

Ainda falta executar a aplicação com a conta real habilitada pelo Mercado Pago,
conferir as exigências do Payment Brick e a recepção/estorno/notificação efetivos.
Não declarar recebimentos reais funcionando apenas pelo sucesso do build.

A conta `246001518` foi conferida pela API `/users/me` com a credencial
produtiva salva no Worker. O perfil de produção fixa esse recebedor à
`pizza-floripa`; a aprovação no Firestore foi conferida e a liberação global foi
autorizada após a publicação do cliente e do painel. O diagnóstico `/mercadopago/connection` não cria cobranças
e não retorna tokens, nome, e-mail ou dados bancários.

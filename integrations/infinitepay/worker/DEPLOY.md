## InfinitePay retirada do checkout a pedido do responsável

O perfil de produção da Pizza Floripa está OFF e sem restaurantes autorizados
a iniciar cobranças. O build do cliente usa URL vazia por padrão para ocultar
a opção InfinitePay. No computador de publicação, qualquer valor explícito de
`INFINITEPAY_WORKER_URL` também deve ser removido ou definido como vazio.
Webhooks, retorno e registros anteriores permanecem para conferir pagamentos
já iniciados. O desligamento não cancela automaticamente links já emitidos.

## Configuração histórica pelo GitHub da Cloudflare — Pizza Floripa

O perfil de produção `wrangler.pizza-floripa.toml` habilita exclusivamente
`pizza-floripa`, permite a modalidade InfiniteTag escolhida pelo responsável e
mantém o domínio `https://manedeliveryapp.com.br`. Uma API Key válida já configurada
no segredo continua tendo preferência. Nenhum segredo é gravado no Git.

Na configuração de Builds do Worker existente:

- Repositório: `tortiago-lab/mane-delivery`.
- Branch de produção: `main`.
- Diretório raiz: `integrations/infinitepay/worker`.
- Comando de build: `npm ci`.
- Comando de deploy: `npm run deploy:pizza-floripa`.

Após salvar a branch `main`, um novo push neste diretório deve iniciar um build.
Em Deployments, conferir a branch e o commit do novo build. Repetir um build
antigo da branch `feature/infinitepay-confirmacao-segura` publica novamente o
código antigo. Entradas `Updated variable` indicam mudanças de configuração e
não comprovam a implantação do código atual.

Manter os segredos existentes do Worker. Confirmar aprovação da tag
`tiago-duarte-hx0` em `restaurantes/pizza-floripa` antes de receber pagamentos.
O status de build publicado não comprova recebimento bancário.

Novos links recebem `customer` e os campos disponíveis de `address` a partir
do perfil lido no servidor; o e-mail também pode vir do token Firebase validado.
Com API Key, `options.require_delivery_address=false` evita pedir novamente o
endereço já registrado no Mané. Sem chave, esse parâmetro não é enviado.
Não há preenchimento com CEP ou e-mail inventado, nem dados pessoais em URLs
ou logs. Links já criados são reutilizados sem substituição e mantêm suas opções.
Segundo a [documentação oficial](https://www.infinitepay.io/checkout-documentacao),
contato e verificação por código não podem ser pulados.

O perfil da Pizza Floripa também aceita uma API Key simples no segredo
`INFINITEPAY_MERCHANTS_JSON`. Nesse formato, a chave fica restrita ao restaurante
e à tag definidos por `INFINITEPAY_API_KEY_RESTAURANT_ID` e
`INFINITEPAY_API_KEY_HANDLE`. O mapa JSON por restaurante continua suportado.
`FIREBASE_SERVICE_ACCOUNT_JSON` continua exigindo o JSON da conta de serviço
Firebase, nunca uma chave InfinitePay. Erros de formato não registram o segredo.

O perfil padrão `wrangler.toml` continua OFF para preparação/rollback.
Usar o comando padrão de deploy depois de ativar produção pausa as cobranças.

---

# Mané Delivery + InfinitePay — preparação e implantação CONTROLADA

**Situação:** integração preparada apenas em branches de desenvolvimento e NÃO liberada para receber pagamentos reais. O Worker publicado não muda automaticamente quando um arquivo é alterado no GitHub. A versão de produção continua com `INFINITEPAY_ENABLE_CHECKOUT=false`.

## URLs para Checkout Integrado da InfinitePay

- **Site do cliente / domínio de redirecionamento:** `manedeliveryapp.com.br`.
- **Webhook previsto no Worker:** `https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev/webhook/infinitepay`.
- **Retorno configurado automaticamente ao criar o link:** `https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev/retorno`.
- **Verificação de saúde:** `https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev/health`.

A API da InfinitePay aceita `webhook_url` (URL simples) e `webhook: {url, events}` (formato por eventos). Esta integração usa o objeto `webhook` e solicita `paid`, `refunded` e `canceled` no `POST /links`. **Não é preciso cadastrar manualmente a URL do webhook no painel da InfinitePay para cada link;** é enviada pelo Worker junto com a cobrança. O campo do painel pode ficar vazio quando for opcional.

**Atenção:** essas são URLs *previstas pelo código*, não confirmação de que a versão correspondente foi implantada na Cloudflare. Antes do uso, validar `/health`, credenciais do Worker, regras Firestore, conta receptora e um teste real controlado. A implantação existente permanece com `INFINITEPAY_ENABLE_CHECKOUT=false` e `INFINITEPAY_ALLOW_HANDLE_ONLY=false`. A documentação oficial informa que não existe sandbox: criar link pela API gera cobrança real.

No Worker, `POST /webhook/infinitepay` aceita notificações `paid` apenas como gatilho para consultar `/payment_check` e verificar o registro da tentativa no Firestore. Eventos `created`, `settled` e `payment_failed` não confirmam pedidos; `refunded` e `canceled` exigem reconciliação operacional. Mesmo que o navegador retorne com parâmetros de pagamento, ele não pode marcar um pedido como pago.

Executar os testes do evento:

```sh
node --test integrations/infinitepay/worker/src/webhook-event.test.mjs
```

## Arquitetura

- Flutter Web cria um pedido pendente com `paymentMethod: InfinitePay`, valor e itens.
- O Worker Cloudflare `mane-delivery-pagamentos` usa Firebase Auth ID token para identificar o comprador, lê o pedido, produto e perfil no Firestore e recalcula valores do catálogo, extras e taxa de entrega. Ele rejeita dados não verificáveis (inclusive descontos ainda não suportados).
- O restaurante solicita a InfiniteTag pelo seu painel (`restaurantes/{id}.infinitePayHandle`). **Só salvar a tag NÃO habilita cobrança.**
- O administrador confirma a titularidade da conta InfinitePay e autoriza **os dois campos protegidos** no documento do restaurante: `infinitePayVerifiedHandle` (exatamente igual à tag cadastrada, sem `$`) e `infinitePayEnabled: true`. O cliente e o próprio Worker comparam os três campos. Mudar a tag exige nova aprovação.
- Se aprovada, o Worker cria uma tentativa `infinitepay_payments/mane_<pedidoId>` no Firestore e solicita um link na API da InfinitePay. O dinheiro vai para a conta identificada pela tag / chave autorizada daquele restaurante — a plataforma **não realiza split**.
- O webhook da InfinitePay **não tem assinatura**. Ele só provoca verificação via `POST /payment_check` com `order_nsu`, `transaction_nsu`, `slug` e a InfiniteTag da tentativa. Apenas a confirmação verificada permite que o Worker marque `paymentStatus=Pago` e registre `infinitePayCaptureMethod=credit_card|pix`. O retorno no navegador não autoriza pagamento por si só.

## Cadastro de lojas novas SEM mexer no código

1. O restaurante entra no seu painel e, em **Ajustes > Receber com InfinitePay**, informa somente a InfiniteTag. Pode deixar em branco até querer usar.
2. O administrador confere que a InfiniteTag pertence àquele estabelecimento, que o Checkout Integrado está habilitado na conta e que os termos comerciais da cobrança estão claros.
3. O administrador altera **apenas os campos protegidos** do restaurante no Firestore: `infinitePayVerifiedHandle: "tag-sem-cifrao"` e `infinitePayEnabled: true`. É uma ação de aprovação financeira, **não** um cadastro automático com base na tag informada.
4. O cliente só verá a opção de InfinitePay se o app foi compilado com a URL pública do Worker e o restaurante estiver aprovado. O Worker confere novamente tudo a cada tentativa.

**A InfiniteTag é um identificador público, não a API Key; nenhuma chave privada pode ser inserida no painel.**

## Modo InfiniteTag simples x API Key opcional

A documentação oficial permite criar links e confirmar pagamentos com somente a InfiniteTag:

https://www.infinitepay.io/checkout-documentacao

**Sem API Key:** o Worker envia `handle`, `items`, `order_nsu`, `redirect_url` e `webhook`, **sem** `options`. Atenção: não se pode definir `single_payment` ou `valid_until`, portanto o link pode ser pago mais de uma vez e continuar válido indefinidamente. A InfinitePay não tem API para cancelar esse link; pagamentos extras exigirão reconciliação/estorno operacional. Antes de liberar produção, avalie se este risco é aceitável ou exija chave API por loja.

**Com API Key do próprio restaurante:** é possível manter uma configuração opcional, **exclusivamente no secret do Worker**, em `INFINITEPAY_MERCHANTS_JSON`:

```json
{
  "id-real-documento-restaurante": {
    "handle": "tag-aprovada",
    "apiKey": "inchk_EXEMPLO_NAO_VALIDO",
    "enabled": true
  }
}
```

Se houver registro nessa lista, a tag precisa coincidir com a aprovada no Firestore; uma lista sem aquele restaurante não o bloqueia, permitindo que novas lojas aprovadas usem InfiniteTag simples. A API Key é restrita ao servidor, usa `X-Api-Key` e habilita `single_payment: true` e `valid_until` de 20 minutos. Nunca publicar tokens em GitHub, Flutter, WhatsApp, logs ou chat.

## Controles de segurança: todos DESATIVADOS até validação

O arquivo `wrangler.toml` mantém:

```toml
INFINITEPAY_ENABLE_CHECKOUT = "false"
INFINITEPAY_ALLOW_HANDLE_ONLY = "false"
```

- A primeira chave impede qualquer criação de cobrança, mesmo para contas aprovadas.
- A segunda exige uma decisão explícita para permitir cobrança **sem** API Key, por causa de links sem expiração/uso único. A modalidade com API Key não precisa dessa segunda liberação.
- Não mudar nenhuma dessas chaves antes de teste e revisão de segurança e operação; nunca fazer deploy de Worker com pagamentos habilitados automaticamente.
- `FIREBASE_SERVICE_ACCOUNT_JSON` já deve estar gravado como **secret** da Cloudflare para a conta de serviço dedicada; o endpoint `/health` confirmar online NÃO comprova o acesso ao Firestore ou à InfinitePay.
- `FIREBASE_PROJECT_ID = "pede-ai-floripa"` e `ALLOWED_ORIGINS` são variáveis públicas; segredos nunca vão para `wrangler.toml`.
- O papel `roles/datastore.user` pode atingir muitos documentos do banco. O Worker precisa validar autorização em cada rota. Serviço com acesso via REST **ignora Firestore Security Rules**: mantenha a chave protegida e avalie IAM restrito / revisão de privilégios.

## Verificações e testes

```sh
node --test integrations/infinitepay/verify-payment.test.mjs integrations/infinitepay/worker/src/pricing.test.mjs integrations/infinitepay/worker/src/legacy-cart.test.mjs integrations/infinitepay/worker/src/merchant-config.test.mjs
```

Os GitHub Actions da branch testam cálculo, configuração por lojista, sintaxe do Worker, bundle e compilação Flutter. A suíte local não substitui testes com Firebase/InfinitePay reais.

**Pendências antes do dinheiro real:** emulador do Firestore e revisão de regras; simulação de falha/timeout no link; prevenção e reconciliação de pagamentos duplicados (especialmente tag sem chave); webhooks e retornos perdidos; estornos/cancelamentos; fretes/cuponagem; confirmação do recebimento na conta correta; transação real controlada de valor baixo. A InfinitePay **não tem sandbox**: um teste na API cria uma cobrança real.

## Preservação do projeto existente

O app principal de desenvolvimento local está em `C:\Users\tiago\Projetos\mane_delivery_v2` com alterações próprias não presentes na branch remota. **Não sobrescrever checkout, regras Firestore ou `firebase.json` às cegas.** Integrar com merge revisado de 3 vias, backup, `git diff`, análise Flutter, testes, revisão de regras e só depois publicar.

O Worker e o app são partes diferentes: atualizar GitHub **não publica** código na Cloudflare nem no Firebase. O painel de restaurantes tem outra branch/repo (`feature/infinitepay-configuracao-por-loja`) e também exige publicação separada após testes.

**Nunca copiar a chave JSON para o repositório.**

## Confirmação da situação atual

Saída esperada do endpoint `GET /health` enquanto se prepara:

```json
{"service":"mane-delivery-pagamentos","status":"online","livePaymentsEnabled":false}
```

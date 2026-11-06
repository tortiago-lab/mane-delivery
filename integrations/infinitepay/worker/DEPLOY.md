# InfinitePay + Mané Delivery — deploy controlado

> **Situação:** o backend e o checkout Flutter estão implementados na branch
> `feature/infinitepay-confirmacao-segura`, mas pagamentos ficam **desativados
> por padrão** e não foram verificados com uma transação real. Mantenha esta
> branch isolada de `main` até validar o projeto de ponta a ponta.

## 1. Worker existente na sua conta

O Worker `mane-delivery-pagamentos` deve existir na conta Cloudflare.
O Worker antigo de notificações **não deve ser editado**.

```bash
git clone -b feature/infinitepay-confirmacao-segura https://github.com/tortiago-lab/mane-delivery.git
cd mane-delivery/integrations/infinitepay/worker
npm install
npx wrangler login
```

O `wrangler.toml` já tem o projeto Firebase confirmado: `pede-ai-floripa`. Mantenha
`name = "mane-delivery-pagamentos"`. Faça deploy de infraestrutura
sem credenciais financeiras:

```bash
npm run deploy
```

Verifique `https://<worker>.<seu-subdominio>.workers.dev/health`.

Resposta esperada:
```json
{"service":"mane-delivery-pagamentos","status":"online","livePaymentsEnabled":false}
```

## 2. Configuração segura para testes reais — quando autorizar

A Cloudflare precisa dos seguintes dados (NUNCA no GitHub ou chat):

- `FIREBASE_SERVICE_ACCOUNT_JSON` (secret): JSON da conta de serviço
  **dedicada** ao acesso mínimo ao Firestore do projeto.
- `INFINITEPAY_MERCHANTS_JSON` (secret): mapa autorizado de restaurantes.
  Exemplo de **formato fictício**, sem credenciais reais:

```json
{
  "id-do-restaurante": {
    "handle": "infinite-tag-sem-cifrao",
    "apiKey": "inchk_EXEMPLO_NAO_VALIDO",
    "enabled": true
  }
}
```

As chaves são individuais por estabelecimento. Cada lojista deve
fornecer a chave por um canal administrativo seguro, e a plataforma
deve verificar a titularidade da InfiniteTag antes de autorizar a loja.
O campo `infinitePayHandle` do painel é **somente uma solicitação de
configuração**, não autorização financeira.

Para gravar secrets pelo terminal (evite arquivos de texto):
```bash
npx wrangler secret put FIREBASE_SERVICE_ACCOUNT_JSON
npx wrangler secret put INFINITEPAY_MERCHANTS_JSON
```

- `FIREBASE_PROJECT_ID`: variável não secreta em `wrangler.toml`.
- `ALLOWED_ORIGINS`: variável (lista de origens completas separadas por
  vírgula; padrão `https://manedeliveryapp.com.br`).
- `INFINITEPAY_ENABLE_CHECKOUT`: precisa ser explicitamente
  `"true"` para criar cobranças. **Deixe ausente/desativada enquanto
  o teste real não tiver sido autorizado e revisado**.

O Worker exige API Key por loja, porque cria links com
`single_payment=true` e `valid_until` (20 minutos). Na documentação
InfinitePay, essas opções não funcionam apenas com InfiniteTag.

## 3. Habilitar UI Flutter SOMENTE na loja autorizada

O app Flutter traz a opção de pagamento escondida por padrão.
Para compilar e publicar o app apontando para o Worker sem perder a
configuração no predeploy do Firebase Hosting:

**PowerShell (Windows):**
```powershell
$env:INFINITEPAY_WORKER_URL="https://mane-delivery-pagamentos.<subdominio>.workers.dev"
firebase deploy --only hosting:cliente --project pede-ai-floripa
```

**Bash (Linux/macOS):**
```bash
export INFINITEPAY_WORKER_URL="https://mane-delivery-pagamentos.<subdominio>.workers.dev"
firebase deploy --only hosting:cliente --project pede-ai-floripa
```

O arquivo `firebase.json` agora executa `scripts/build-web.mjs`,
que incorpora a variável pública do Worker no build. Se ela estiver
ausente, a opção InfinitePay continua oculta no Flutter.

**Atenção:** a branch também contém regras Firestore alteradas, que
precisam ser revisadas e publicadas separadamente:

```bash
firebase deploy --only firestore:rules --project pede-ai-floripa
```


A opção aparece somente para lojas com `infinitePayEnabled: true`
e `infinitePayHandle` preenchido em `restaurantes/{restaurantId}`.
**Nunca habilite `infinitePayEnabled` até aprovar as credenciais e
validar que a InfiniteTag pertence à loja**. As regras Firestore do
repositório devem ser publicadas **antes** de habilitar pagamentos.

Regras alteradas no código protegem `infinitepay_payments` e impedem
clientes/restaurantes de alterarem `paymentStatus` de pedidos vinculados
à InfinitePay. Teste as regras no Firebase Emulator e confira alterações
antes de publicar. Não substitua regras da produção sem revisar diffs.

## 4. Fluxo

1. Flutter cria o pedido pendente, preservando fluxo legada Pix;
2. Cliente autenticado chama `POST /checkout` com ID do pedido;
3. Worker autentica o token Firebase, relê pedido, preços, extras,
   desconto e frete a partir do Firestore;
4. Worker valida InfiniteTag contra a lista aprovada no secret;
5. Registra tentativa única no banco, marca provedor InfinitePay,
   cria link com API Key e devolve URL ao aplicativo;
6. Cliente paga no site oficial da InfinitePay;
7. Webhook informa possível pagamento, e Worker confirma
   `paid=true`, `success=true` e `amount` em `/payment_check`;
8. Worker atualiza `paymentStatus` e `status` do pedido no Firestore.

## 5. Limitações e pendências importantes

- O webhook ainda não implementa reconciliação financeira confiável
  para reembolso, cancelamento, eventos perdidos ou tentativa interrompida
  entre o pedido e a gravação da URL. **NÃO habilitar recebimentos
  de produção** antes de completar esse tratamento e validá-lo.
- A precificação é restritiva: rejeita descontos não aprovados,
  produtos indefinidos e combinações inconsistentes, em vez de cobrar
  valor potencialmente errado.
- A resposta do checkout precisa ser verificada com uma **compra real
  mínima de R$ 1,00**. A InfinitePay não oferece sandbox.
- `POST /checkout` retorna 503 até ativar explicitamente o
  `INFINITEPAY_ENABLE_CHECKOUT`. A configuração inicial é segura.
- GitHub Actions valida sintaxe do Worker, testes unitários e
  compilação Flutter. Isso não substitui testes integrados reais.

Fonte oficial: https://www.infinitepay.io/checkout-documentacao

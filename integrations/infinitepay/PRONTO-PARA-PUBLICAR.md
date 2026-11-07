# Checkout InfinitePay integrado — roteiro de publicação

O checkout do cliente, as regras de pagamento, o Worker e a configuração da
InfiniteTag no painel foram reunidos nos projetos. Isso não publica serviços e
não habilita cobranças no Worker.

## O que o cliente verá

InfinitePay aparece na seleção de pagamento. Sem aprovação da loja, apresenta o
motivo e permanece desabilitada. Após aprovação, o app consulta `/health` e só
permite abrir o checkout se o Worker informar pagamentos ativos. Isso é apenas
uma checagem de disponibilidade: autenticação, loja autorizada, preço e confirmação
continuam sendo conferidos pelo servidor a cada operação.

A URL padrão é `https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev`.
Tanto `flutter build web` quanto o hook `node scripts/build-web.mjs` incluem esse
destino. `INFINITEPAY_WORKER_URL` permite um destino HTTPS alternativo no hook;
valor explicitamente vazio desliga a integração nessa compilação. Não é uma chave
secreta e não habilita pagamentos por conta própria.

## Publicar o código do cliente e as regras

Na pasta local do **mane-delivery** (não do painel), com suas alterações preservadas
e a versão integrada já recebida do GitHub, execute um comando por vez, interrompendo
se houver erro:

```powershell
flutter pub get --enforce-lockfile
flutter test
firebase deploy --project pede-ai-floripa --only firestore:rules,hosting:cliente
```

O hook de Hosting recompila o app com a URL correta. Os comandos acima são
instruções para execução posterior; não foram executados contra produção aqui.
Se o Git indicar branches divergentes, não use reset/force: faça merge revisado
preservando seus commits e mudanças locais.

## Publicar o painel

Na pasta local do **mane-delivery-painel-restaurante**:

```powershell
flutter pub get --enforce-lockfile
flutter test
flutter build web --no-pub
firebase deploy --project pede-ai-floripa --only hosting:painel
```

Em Ajustes > Receber com InfinitePay, o responsável cadastra a InfiniteTag. Isso
solicita habilitação; não aprova a conta nem movimenta dinheiro.

## Pré-requisitos externos antes de receber pagamentos

1. Confirmar o Worker de pagamentos na Cloudflare (separado do de notificações).
   `GET /health` é somente uma verificação de disponibilidade.
2. Configurar `FIREBASE_SERVICE_ACCOUNT_JSON` como secret no Worker, pelo painel
   seguro da Cloudflare; nunca no Git, Flutter, Firestore ou chat. O projeto deve
   corresponder a `pede-ai-floripa`. Verificar os privilégios da conta de serviço.
3. Confirmar que a conta InfinitePay realmente pertence ao restaurante. Depois,
   o administrador aprova no Firestore: `infinitePayEnabled: true` e
   `infinitePayVerifiedHandle` idêntico a `infinitePayHandle`.
4. Configurar a lista `INFINITEPAY_ENABLED_RESTAURANTS` com os IDs efetivamente
   autorizados. Manter `ALLOWED_ORIGINS` com o domínio do cliente usado em produção.
5. Escolher a modalidade: API Key do lojista em secret `INFINITEPAY_MERCHANTS_JSON`,
   ou InfiniteTag sem chave. A segunda modalidade exige aceitação explícita de
   links reutilizáveis/sem expiração e a flag `INFINITEPAY_ALLOW_HANDLE_ONLY`.
6. Só depois de verificar credenciais, regras e conta recebedora, habilitar
   `INFINITEPAY_ENABLE_CHECKOUT` na publicação controlada do Worker. O arquivo
   versionado permanece com cobranças OFF e lista vazia; novo deploy com esse
   arquivo restaura o estado desativado.
7. Validar criação do link, pagamento, webhook, confirmação e recebimento na conta
   correta com autorização do titular. Não criar cobranças para testar sem essa
   autorização. Os testes automatizados usam serviços simulados e emulador DEMO.

Estas configurações externas não foram aplicadas nem confirmadas nesta tarefa.

## Limitações preservadas

- Cupons/descontos ainda não suportados na verificação de preços InfinitePay;
  o checkout informa isso antes de criar o pedido/link. Pix manual continua disponível.
- Se uma tentativa foi iniciada e a criação/gravação do link falhou, o app não
  cria outra cobrança automaticamente: mostra aviso para conferência. Reconciliar
  o pedido e a tentativa no servidor antes de liberar novo pagamento.
- Estornos/cancelamentos exigem reconciliação operacional. A confirmação de uma
  venda exige consulta ao provedor; retorno do navegador não é comprovante.

## Validação realizada nesta preparação

- Cliente Flutter: 12 testes passaram, incluindo seleção InfinitePay habilitada,
  bloqueio com motivo visível e preservação do Pix manual.
- Painel Flutter: 9 testes passaram, inclusive layout em 360 e 1440 pixels.
- Backend/configuração de build: 53 testes Node passaram com provedor simulado.
- Regras Firestore: 13 testes passaram no emulador DEMO, sem banco de produção.
- Build web do cliente pelo hook e build web do painel concluídos.
- Bundle do Worker compilado com `wrangler deploy --dry-run`, sem deploy.

Não foi realizado teste de transação real nem confirmado o estado dos serviços
publicados. Aprovação de recebedor, habilitação e publicação são etapas separadas.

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

## Revisão do fluxo real de compra

- `/health` agora permite leitura pelo domínio autorizado no navegador (CORS).
- O retorno da InfinitePay leva ao pedido, sem confiar em `paid` ou `status` da
  URL. O aplicativo consulta o Firestore no servidor e exige o mesmo cliente.
- O acompanhamento diferencia InfinitePay de Pix manual e permite retomar
  somente o mesmo pedido autenticado, sem clique duplo ou confirmação no cliente.
- A referência local da tentativa sobrevive a recarregamento do navegador.
  Quando a situação no servidor é desconhecida, não cria automaticamente outro
  pedido. É uma recuperação local; não substitui as verificações do servidor.
- Links com validade registrada são bloqueados depois de vencidos, sem substituição
  automática. Notificações de estorno/cancelamento ficam em registros protegidos,
  identificadas como não verificadas, para conferência operacional.

## Validação realizada nesta preparação

- Cliente Flutter: 36 testes passaram, incluindo retorno, titularidade,
  persistência/retomada, bloqueios de repetição e preservação do Pix manual.
- Painel Flutter: 9 testes passaram, inclusive layout em 360 e 1440 pixels.
- Backend/configuração de build: 68 testes Node passaram com provedor simulado.
- Regras Firestore: 14 testes passaram no emulador DEMO, sem banco de produção.
- Build web do cliente e build web do painel concluídos.
- Bundle do Worker compilado com `wrangler deploy --dry-run`, sem deploy.

Não foi realizado teste de transação real nem confirmado o estado dos serviços
publicados. Aprovação de recebedor, habilitação e publicação são etapas separadas.

## Situação externa confirmada nesta sessão

O responsável confirmou a Pizza Floripa como única loja a habilitar e a
InfiniteTag `tiago-duarte-hx0` como conta recebedora. A modalidade informada é
somente InfiniteTag, sem API Key. Não habilitar outros restaurantes. Essa
confirmação ainda não aplica os campos de aprovação no Firestore.

Neste ambiente, `wrangler whoami` não encontrou sessão autenticada; o Firebase CLI
não listou contas autorizadas; a credencial Google fornecida ao SDK também não
produziu um token válido. O acesso HTTP ao Worker/documentação foi bloqueado pela
política de rede. Os requisitos de rede e autenticação Cloudflare foram salvos
no rascunho do ambiente, mas salvar esse rascunho não configura contas nem publica
aplicativos. Não fornecer chaves ou credenciais pelo chat.

A modalidade somente InfiniteTag foi escolhida pelo responsável após a
explicação sobre links reutilizáveis e sem a validade solicitada no modo com
chave. Usar `-PermitirSomenteTag` na ativação assistida, depois de resolver os
acessos e conferir o recebedor em produção. Isso não foi executado aqui.

## Ativação assistida somente da Pizza Floripa

O script `scripts/ativar-pizza-floripa-infinitepay.ps1` foi corrigido para preparar
uma cópia do commit atual, sem worktree, sem misturar branches antigas e sem
sobrescrever arquivos locais. Ele recusa alterações relevantes sem commit.
O modo padrão prepara/verifica; não publica. Os helpers foram testados com
PowerShell oficial, fixtures Git descartáveis e arquivos LF/CRLF.

Com contas autenticadas, modalidade e recebedor conferidos, o responsável pode
usar `-Publicar` para a ativação assistida. A modalidade sem API Key exige também
`-PermitirSomenteTag`, que não deve ser usada por engano. O fluxo exige conferência
do pagamento real antes da publicação final do cardápio e tenta desligar
cobranças se a ativação não for concluída. Não foi executado com `-Publicar`
nesta tarefa. Não substituir configuração do Worker pelo arquivo OFF após a
ativação, a menos que a intenção seja pausar cobranças.

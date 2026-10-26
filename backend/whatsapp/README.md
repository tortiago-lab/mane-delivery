# Webhook WhatsApp — Mané Delivery

Backend Express independente, Node.js 24, sem Firebase Admin, credenciais de
Firestore ou conexão com pedidos. O cliente Flutter inicializa Firebase e o
painel acompanha `pedidos`; a função FCM existente no painel permanece intacta.
Este serviço não envia WhatsApp, não modifica pedidos e não armazena tokens no
Flutter ou Firestore. Não é necessário access token da WhatsApp API nesta etapa.

## Desenvolvimento

Execute na pasta `backend/whatsapp` do repositório `mane-delivery`:

```sh
npm ci --cache /workspace/.npm-cache
npm test
cp -n .env.example .env
# Preencha os dois valores de .env em editor seguro, sem os enviar ao chat.
npm start
```

`META_VERIFY_TOKEN`: valor aleatório privado escolhido por você, igual ao campo
Verificar token da Meta. `META_APP_SECRET`: App Secret do aplicativo
**Mane Delivery Notificacoes**, disponível nas configurações básicas da Meta.
São valores distintos. `.env` está ignorado pelo Git. Em produção, use os campos
secretos da hospedagem; não envie o arquivo. `PORT` é opcional localmente e
fornecido pela hospedagem. A inicialização recusa segredos ausentes.

`GET /healthz` retorna `{"status":"ok"}`. Os testes usam valores fictícios e
exercitam HTTP real, verificação GET, bytes originais, HMAC, eventos e erros.

## Implantar somente este backend no Render

1. Envie a nova pasta e seu lockfile ao repositório GitHub por seu fluxo normal
   de revisão. Nenhum deploy Firebase é necessário. O plano Spark não bloqueia
   esta hospedagem externa. Não execute `firebase deploy`; Cloud Functions só
   deve ser considerada depois de confirmar o plano Firebase.
2. No Render, crie um **Web Service**, conecte `tortiago-lab/mane-delivery` e
   selecione o branch com este backend. Root Directory: `backend/whatsapp`.
   Runtime: Node. Build Command: `npm ci && npm test`. Start Command: `npm start`.
   Configure `NODE_VERSION=24.19.0` e Health Check Path `/healthz`.
3. Cadastre `META_VERIFY_TOKEN` e `META_APP_SECRET` como variáveis secretas no
   Render. Desative Auto-Deploy para manter as publicações manuais. Selecione
   um plano adequado: instâncias gratuitas podem dormir e atrasar webhooks;
   produção deve usar um serviço sempre ativo. Revise os custos no provedor.
4. Implante apenas esse serviço. Alternativamente, use um Blueprint indicando
   o arquivo `backend/whatsapp/render.yaml`; revise o plano antes da criação.
   O HTTPS é terminado pelo Render; o Express escuta HTTP na porta interna
   `PORT`. Não configure Firebase Hosting, domínios dos aplicativos ou rewrites.
5. Copie a URL HTTPS realmente atribuída pelo Render. Abra `/healthz` e confirme
   o status `ok`. O callback será essa origem seguida de `/webhooks/whatsapp`.
   A URL só existe após a implantação; não use um domínio de exemplo na Meta.

Não há conta/provedor conectado nesta máquina para realizar essa implantação.
O arquivo de configuração está preparado; a disponibilidade pública ainda
precisa ser verificada depois da publicação no provedor.

## Preencher a Meta

- **URL de callback**: a URL HTTPS real do serviço + `/webhooks/whatsapp`.
- **Verificar token**: exatamente o `META_VERIFY_TOKEN` salvo na hospedagem;
  não use o App Secret nem o access token nesse campo.
- Clique em verificar/salvar. A Meta envia `hub.mode=subscribe`, token e
  `hub.challenge`; a resposta deve ser 200 com o challenge em texto puro.
- Assine o campo **messages** da conta WhatsApp Business para mensagens e
  atualizações de status. Use o teste da Meta e depois uma mensagem real;
  confirme os contadores no log. Caso a WABA ainda não esteja inscrita no app,
  conclua essa associação no fluxo oficial da Meta com as permissões exigidas.
- Um POST sem assinatura deve receber 403. Eventos de teste válidos devem
  receber 200. Se a assinatura falhar, confira o App Secret desse mesmo app e
  se algum proxy alterou/descompactou o corpo; nunca desative a verificação.

## Contrato e próxima etapa

O GET rejeita modo/token/challenge inválidos com 403. O POST limita o corpo a
1 MiB, recusa compressão, valida `X-Hub-Signature-256` por HMAC-SHA256 e comparação
em tempo constante antes de interpretar JSON. JSON inválido assinado recebe
400; assinatura inválida recebe 403. Eventos desconhecidos recebem 200.

`createApp` oferece callbacks assíncronos `onMessage(message, metadata)` e
`onStatus(status, metadata)`. Nesta etapa ambos são vazios: os eventos são
reconhecidos e contabilizados, mas **descartados após a resposta**. Logs contêm
apenas contadores e códigos fixos; não há logs de corpo, telefone, token,
assinatura ou query string. Configure também a hospedagem para não registrar
query strings do GET de verificação.

Antes de adicionar efeitos de negócio, implemente fila durável, deduplicação
por evento/ID e tratamento de retentativas. A Meta pode reenviar eventos e
status fora de ordem. Um callback que falha retorna 500 para permitir retry;
não há garantia de entrega exatamente uma vez. Envio de notificações, templates,
access tokens e integração com pedidos ficam para uma próxima etapa autorizada.

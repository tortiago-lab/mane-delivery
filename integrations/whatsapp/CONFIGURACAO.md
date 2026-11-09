# Avisos de pedidos para o restaurante pelo WhatsApp

A integração usa a API oficial WhatsApp Cloud API, um número remetente do Mané
Delivery e um modelo de utilidade aprovado pela Meta. O WhatsApp Business do
celular não fornece, sozinho, as credenciais da API. A possibilidade de manter
o mesmo número no celular depende do processo de cadastro/coexistência da Meta.
Não desconecte ou exclua a conta atual antes de confirmar esse processo.

O código está desativado por padrão. Sem `WHATSAPP_NOTIFICATIONS_ENABLED=true`,
o cron não lê pedidos nem faz chamadas ao WhatsApp. Não há envio de teste real
nos testes automatizados. Custos e aprovação do número/modelo são definidos
pela Meta; não se trata de um serviço de disparo gratuito.

## Comportamento

- A cada minuto, o Worker já existente verifica pedidos atualizados no servidor.
  O cliente pode fechar o navegador; o aviso não depende do app aberto.
- Dinheiro e cartão na entrega: pedido registrado, ainda aberto, pode gerar aviso.
- Mercado Pago (Pix ou crédito): exige `Pago` e o registro privado de produção
  aprovado, com mesmo pedido, restaurante, cliente, ID e valor. Aguardando Pix,
  pagamento informado pelo cliente, revisão/contestação e simulações não enviam.
- Pedido anterior à data de ativação global ou à ativação do restaurante não envia.
- Somente restaurantes ativos e números autorizados explicitamente pela
  administração do Mané recebem. O telefone não vem do corpo de uma requisição
  pública nem de dados enviados pelo cliente.
- A mensagem mostra número do pedido, restaurante, total, forma de pagamento e
  resumo dos itens. Endereço e telefone do comprador ficam no painel autenticado.
- O cartão de sugestões, o login e o pagamento do cliente não mudam.

O envio tem proteção por documento único e precondições do Firestore. Um timeout
pode significar que a Meta aceitou a mensagem: nesse caso o registro fica
`uncertain` e **não é reenviado automaticamente**. Isso evita duplicação, mas
exige conferir os eventos da Meta se o resultado continuar desconhecido.
Apenas respostas explícitas de limite (429) são repetidas após pelo menos 1 min.
Uma mensagem aceita pela API não é considerada entregue; o webhook assinado
registra os estados enviado, entregue, lido ou falha.

O piloto é limitado a 10 restaurantes configurados e até 5 avaliações de avisos
por execução. A fila é percorrida em ordem por `updatedAt` e ID. Aumentar o volume
exige revisar limites do Worker/Firestore e considerar uma fila dedicada.
O corte e o cursor usam timestamps do servidor; datas futuras são ignoradas.

## Configurar o número e o modelo na Meta

1. Criar/configurar uma conta empresarial e um aplicativo com o produto WhatsApp:
   <https://developers.facebook.com/apps/>.
2. Habilitar o número remetente do Mané na Cloud API e obter o Phone Number ID,
   um token de servidor com permissão de mensagens e o App Secret. Guardá-los
   diretamente como Secrets no Cloudflare, nunca no Flutter ou no Git.
3. Criar e aprovar um modelo de utilidade em português (Brasil), por exemplo
   `mane_novo_pedido_restaurante`. A Meta determina a categoria/aprovação final.

Texto do corpo, com **cinco parâmetros nesta ordem**:

```text
Novo pedido no Mané Delivery: {{1}}
Restaurante: {{2}}
Total: {{3}}
Pagamento: {{4}}
Itens: {{5}}
Confira os detalhes no painel do restaurante.
```

Adicionar no modelo um botão de URL **estática**:

- Texto: `Abrir painel`
- URL: `https://mane-painel-restaurante.web.app`

O botão está definido no modelo da Meta e não exige um parâmetro dinâmico.
Os valores não contêm senha, token, dados bancários ou cartão do comprador.

## Cloudflare — Worker `mane-delivery-pagamentos`

Manter todas as configurações atuais de pagamento e Firebase. Adicionar em
Settings → Variables and Secrets, no ambiente Production:

| Nome | Tipo | Valor |
| --- | --- | --- |
| `WHATSAPP_ACCESS_TOKEN` | Secret | Token de servidor emitido pela Meta |
| `WHATSAPP_APP_SECRET` | Secret | App Secret do aplicativo Meta |
| `WHATSAPP_WEBHOOK_VERIFY_TOKEN` | Secret | Um valor privado escolhido para validar o webhook |
| `WHATSAPP_RESTAURANTS_JSON` | Secret | Cadastro privado dos destinatários autorizados, formato abaixo |
| `WHATSAPP_PHONE_NUMBER_ID` | Variable | ID do número remetente, não o telefone com DDD |
| `WHATSAPP_GRAPH_VERSION` | Variable | Versão suportada mostrada no aplicativo Meta, como `vXX.0` |
| `WHATSAPP_TEMPLATE_NAME` | Variable | Nome exato do modelo aprovado |
| `WHATSAPP_START_AT` | Variable | Data/hora UTC real da ativação em ISO 8601 |
| `WHATSAPP_NOTIFICATIONS_ENABLED` | Variable | Manter `false` até concluir a conexão e aprovar o destinatário |

Formato ilustrativo do cadastro privado (substituir **telefone e data** antes de
usar; não ativar com placeholders). Cada destinatário deve ter autorizado avisos:

```json
{
  "pizza-floripa": {
    "to": "55DDNUMEROWHATSAPP",
    "consented": true,
    "enabledFrom": "DATA_UTC_DA_ATIVACAO"
  }
}
```

Para gerar uma data de ativação atual em PowerShell:

```powershell
(Get-Date).ToUniversalTime().ToString("o")
```

Usar o mesmo instante em `WHATSAPP_START_AT` e no `enabledFrom` do primeiro
restaurante. Novos restaurantes têm sua própria data. Não retroceder essas datas
para tentar reenviar histórico.

## Webhook da Meta

URL de callback:

```text
https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev/whatsapp/webhook
```

Usar o mesmo token de verificação definido em `WHATSAPP_WEBHOOK_VERIFY_TOKEN`.
Assinar o campo `messages` do número/conta. A verificação GET pode ocorrer antes
de habilitar os envios. Os eventos POST só são processados com HMAC válido do App
Secret e com o Phone Number ID correspondente. Eventos não alteram o pedido nem
seu pagamento: alteram somente o registro privado do aviso.

## Publicação e ativação

O perfil de produção do Worker inclui um cron de minuto em minuto. A conexão Git
já usa `npm ci` e `npm run deploy:pizza-floripa` no diretório
`integrations/infinitepay/worker`. A publicação manual equivalente é:

```text
npm ci
npm run deploy:pizza-floripa
```

**Essa integração não exige republicar o app do cliente nem trocar o plano do
Firebase para instalar Cloud Functions.** Usa o Firestore e o Worker existentes;
consumo de leitura/escrita e limites dos serviços continuam aplicáveis.

Depois de publicar, `/whatsapp/health` informa somente `enabled` e `configured`.
`configured` valida a presença/formato dos parâmetros, **não comprova que o token,
o modelo ou o número já foram aprovados na Meta**. Confirmar esses itens antes
de habilitar `WHATSAPP_NOTIFICATIONS_ENABLED=true`.

Sem conta Meta, número habilitado e modelo aprovado, deixar os envios desligados.
Depois de conectados, validar com um restaurante/telefone autorizado e um pedido
novo. Um teste que gere mensagem real deve ser combinado antes com o responsável.

## Operação

Registros privados do servidor:

- `whatsapp_order_notifications/{orderId}`: proteção de duplicidade, ID Meta,
  aceitação, confirmação de entrega e falhas. `accepted` não significa entregue.
- `whatsapp_dispatch_state/main`: cursor do cron. Empates de horário usam o ID do
  documento, para não perder pedidos escritos no mesmo instante.

As regras atuais do projeto negam acesso de apps a coleções não liberadas.
**Manter as duas coleções privadas.** Nunca liberar escrita do cliente nesses
registros. A conta de serviço do Worker acessa por IAM, sem abrir regras públicas.

Não apagar `accepted`, `sent`, `delivered`, `read` ou `uncertain` para forçar novo
aviso. Em falha explícita (`failed`), conferir o código da Meta e corrigir a conta,
o modelo ou o destinatário; o histórico não é reenviado por simples reinício.

Se um envio fica `sending` após interrupção, o próximo ciclo aguarda até 2 min e
marca `uncertain`, sem repetir. Webhooks posteriores ainda podem reconciliá-lo.
A ausência de confirmação não autoriza gerar outro pedido ou cobrar novamente.

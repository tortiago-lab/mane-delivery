# Conexão de contas Mercado Pago — preparação para revisão

## Situação atual

O módulo de autorização está implementado isoladamente em
`integrations/infinitepay/worker/src/mercadopago-accounts.mjs`, com testes usando
contas fictícias e rede inteiramente simulada. Não está importado pelo Worker
nem conectado às cobranças. O painel tem um componente independente de conexão,
ainda fora da tela de Ajustes. Nenhum restaurante, segredo ou recebimento real
foi modificado nesta preparação.

A revisão automática recusou a alteração direta das rotas de pagamento de
produção por risco de afetar recebimentos reais. A próxima etapa depende de
aprovação explícita dessa adaptação e revisão dos vínculos de cada cobrança.

## Experiência preparada

1. Dono autenticado e aprovado clica em **Conectar Mercado Pago**.
2. Autoriza sua conta diretamente no Mercado Pago.
3. Retorna ao painel e confere o nome e a identificação da conta recebedora.
4. Confirma o vínculo. A identidade Firebase precisa ser a mesma que iniciou
   a autorização. A autorização do navegador, sozinha, não conecta a conta.
5. Depois da integração com as cobranças, os novos pedidos usarão a conta
   autorizada daquele restaurante.

O dono não fornece senha do Mercado Pago ao Mané. A configuração do aplicativo
OAuth é feita uma vez pelo administrador da plataforma.

## Garantias implementadas no módulo isolado

- Estado aleatório, armazenado como hash, válido por dez minutos e de uso único.
- PKCE S256 e código de autorização trocado apenas no servidor.
- Identidade e aprovação do restaurante verificadas no início e no retorno.
- Confirmação adicional, com ticket válido por cinco minutos, devolvido apenas
  ao navegador que autorizou. Consultar o status não revela esse ticket.
- Verificação do recebedor brasileiro, produção e ausência de conta de teste.
- Credenciais criptografadas com AES-GCM, com contexto do recebedor, em coleções
  privadas. Status e prévia não retornam tokens.
- Vínculo imutável entre restaurante e recebedor; credenciais compartilhadas
  por recebedor para permitir várias lojas da mesma conta.
- Renovação serializada de tokens. Falha de renovação exige reconexão e não
  provoca repetição automática da troca de um refresh token.
- Desconexão bloqueia novos vínculos de cobrança; preserva as credenciais
  necessárias a cobranças anteriores.
- As coleções privadas ficam cobertas pelo bloqueio geral das regras Firestore.
- `deleteAfter` é timestamp para configurar TTL das autorizações e confirmações
  temporárias; a validade é conferida mesmo antes da remoção pelo TTL.

## Adaptação ainda não aplicada às cobranças

As rotas existentes continuam usando a conta verificada da Pizza Floripa.
A adaptação proposta precisa:

- Selecionar a conta pelo restaurante consultado no pedido do servidor.
- Gravar o identificador imutável do vínculo na primeira tentativa de pagamento.
- Consultar, confirmar e estornar usando esse mesmo vínculo, inclusive quando
  o dono trocar ou desconectar a conta posteriormente.
- Validar valor, moeda, pedido, recebedor e modo de produção antes de confirmar.
- Acrescentar webhook da aplicação OAuth, validando assinatura e vínculo.
- Manter as tentativas antigas da Pizza Floripa na configuração original.
- Continuar usando o preço calculado pelo servidor, a idempotência atual e
  pagamento em uma vez. O navegador não escolhe o recebedor da cobrança.
- Retornar ao painel com `mp_connect`, remover esse parâmetro do endereço após
  consumi-lo e abrir Ajustes para a confirmação do dono.

## Configuração necessária depois da revisão

Não colocar segredos no chat ou no código do cliente. No servidor:

| Nome | Tipo | Finalidade |
| --- | --- | --- |
| `MERCADOPAGO_CONNECT_ENABLED` | Variable | Manter ausente ou `false` nesta etapa |
| `MERCADOPAGO_CLIENT_ID` | Variable | Identificação da aplicação OAuth da plataforma |
| `MERCADOPAGO_CLIENT_SECRET` | Secret | Segredo da aplicação OAuth |
| `MERCADOPAGO_REDIRECT_URI` | Variable | URL HTTPS exata terminando em `/mercadopago/oauth/callback` |
| `MERCADOPAGO_PANEL_RETURN_URL` | Variable | URL HTTPS fixa do painel, sem parâmetros |
| `MERCADOPAGO_OAUTH_WEBHOOK_SECRET` | Secret | Assinatura da aplicação OAuth |
| `MERCADOPAGO_TOKEN_ENCRYPTION_KEY` | Secret | 32 bytes aleatórios em base64url; conservar para ler os vínculos anteriores |

O identificador e o segredo da aplicação são diferentes do Access Token e da
Public Key usados atualmente no checkout. É necessário cadastrar a URL de
retorno no aplicativo Mercado Pago e validar as permissões para conectar contas
de outros vendedores. As chaves atuais da Pizza Floripa devem ser preservadas.

A estrutura das respostas e das trocas de autorização foi conferida no SDK
oficial `mercadopago` 3.6.1 distribuído pelo npm, incluindo `oAuth/create`,
`oAuth/refresh` e `oAuth/commonTypes`. Ainda falta testar a autorização com a
aplicação real e suas permissões; os testes desta etapa são simulados.

## Validação desta preparação

```sh
node --test integrations/infinitepay/worker/src/mercadopago-accounts.test.mjs
```

No repositório do painel:

```sh
flutter test test/mercadopago_connection_test.dart
```

Estes testes não fazem cobranças nem usam contas reais. Nenhum comando de
publicação ou habilitação é incluído nesta preparação.

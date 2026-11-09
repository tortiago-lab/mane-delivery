# Google na identificação do checkout

O cardápio e o carrinho continuam livres. Ao continuar o carrinho, clientes
anônimos veem a identificação. Clientes autenticados passam direto. A alternativa
“Continuar com meus dados” mantém o cadastro manual existente. O popup é aberto
pelo clique no botão, sem redirecionar a página nem perder o carrinho em memória.

O primeiro login vincula o Google ao UID anônimo, preservando seus dados. Se a
conta Google já existe, entra na conta existente e usa o perfil dela; pedidos de
outro UID não são migrados. Nome e e-mail existentes não são sobrescritos. Campos
vazios do perfil são preenchidos com o nome e e-mail da conta Google. WhatsApp,
e-mail obrigatório salvo e endereço continuam validados antes da compra.

## Configuração necessária no Firebase

Projeto: `pede-ai-floripa`.

1. Authentication → Sign-in method → Google: habilitar o provedor e configurar o
   e-mail de suporte solicitado pelo Firebase.
2. Authentication → Settings → Authorized domains: adicionar
   `manedeliveryapp.com.br` e `mane-delivery-cliente.web.app`, sem `https://` nem
   caminhos. Manter os domínios que já estavam autorizados.
3. Publicar o cliente. Em uma aba anônima, montar o carrinho e continuar o pedido.
   Conferir login, cancelamento do popup, nome/e-mail preenchidos e manutenção
   dos itens. Essa checagem não exige criar uma cobrança.

A consulta pública feita durante o desenvolvimento não listava esses dois
domínios. Não foi possível alterar as configurações de Authentication deste
ambiente, que não possui uma sessão administrativa do Firebase.

Os testes automatizados usam autenticação simulada. Um login Google real deve
ser validado depois de habilitar o provedor e autorizar os domínios. O botão de
Google usa Firebase Auth para web; nas plataformas nativas a entrada manual
continua disponível.

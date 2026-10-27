# fami_ai_v2

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Push para o restaurante no Firebase Spark

O cliente avisa o Cloudflare Worker depois de salvar o pedido no Firestore.
O endpoint padrão é
`https://mane-restaurant-push.mane-delivery-tiago.workers.dev/notify-order`.
`RESTAURANT_PUSH_ENDPOINT` continua disponível como override de compilação;
passar uma string vazia desativa o envio. Não coloque credenciais nesse parâmetro.

Para publicar o cliente web no projeto configurado:

```sh
firebase deploy --only hosting:cliente --project pede-ai-floripa
```

O predeploy instala as dependências com lockfile, compila o web e gera os previews
de restaurantes. O endpoint padrão também funciona nessa recompilação, sem
precisar repetir um `--dart-define`. Para APK, recompile e reinstale o cliente.

O Worker e a configuração de D1/secret estão no repositório do painel, na pasta
`push-worker`. O painel precisa registrar o token do aparelho e as regras do
Firestore devem permitir essa gravação. A confirmação de publicação do Worker
não confirma envio real: faça um novo pedido pelo cliente atualizado e confira
a notificação em um aparelho de teste. O envio é best-effort e depende de o
cliente conseguir avisar o Worker; não reverte um pedido já salvo.

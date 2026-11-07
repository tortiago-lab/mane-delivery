# Testes locais das regras da InfinitePay

Executar da raiz do aplicativo no **PowerShell**:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/infinitepay-tests/executar-testes.ps1
```

Requisitos: Node.js/npm e Java 21+ instalados. O script instala os pacotes apenas na pasta de testes e inicia o Firestore Emulator com o projeto fictício `demo-mane-infinitepay-security`.

Cenários: pedido Pix/InfinitePay pendente, tentativa de fraude do cliente, isolamento entre restaurantes, proibição de alterar recebedor verificado, bloqueio da coleção de registros financeiros e manutenção de Pix/dinheiro/cartão na entrega.

**Não faz deploy** e **não ativa cobrança no Worker**. A compilação com `firebase deploy --dry-run` não substitui esses testes. Antes da publicação, confira no Firebase Console se as regras implantadas continuam iguais à versão-base, e se o arquivo local contém apenas as alterações revisadas.

Estes testes cobrem políticas do Firestore, não garantem o funcionamento ou a segurança de toda a integração de pagamentos. Validação de webhook, credenciais, valores, idempotência e notificações exige testes separados do Worker.

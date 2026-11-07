# Pizza Floripa — preparação do recebedor InfinitePay

- Projeto Firebase: `pede-ai-floripa`
- Documento: `restaurantes/pizza-floripa`
- Identificador público InfinitePay (sem o prefixo `$`): `tiago-duarte-hx0`
- Referência: `merchant-drafts/pizza-floripa.json`

**Status: preparação, não integração ativa.** O arquivo JSON é um rascunho auditável no GitHub, não uma configuração aplicada ao Firestore. Nenhuma chave privada deve ser enviada ao GitHub.

## Antes de gravar qualquer dado

1. No Firebase Console, confirme que o documento `restaurantes/pizza-floripa` é de fato o restaurante esperado e salve uma cópia dos campos atuais.
2. Confirme pelo app/painel InfinitePay a titularidade da tag e a habilitação de checkout integrado. A tag pública, sozinha, **não é** verificação suficiente para aprovar pagamentos.
3. Confira que as regras Firestore revisadas foram implantadas e que seus testes não quebraram operações existentes.
4. Verifique no Cloudflare se `FIREBASE_SERVICE_ACCOUNT_JSON` existe (sem compartilhar o conteúdo). Configure qualquer API Key exclusivamente como **secret** do Worker, nunca em arquivo Git ou Firestore.
5. Somente então, por administração autenticada, defina `infinitePayHandle = "tiago-duarte-hx0"` no documento do restaurante. **Deixe** `infinitePayEnabled = false` e não defina `infinitePayVerifiedHandle` antes de concluir a verificação.
6. Execute teste controlado de link, pagamento, `/payment_check`, idempotência e reconciliação; mantenha as flags do Worker `INFINITEPAY_ENABLE_CHECKOUT = "false"` e `INFINITEPAY_ALLOW_HANDLE_ONLY = "false"` até autorização explícita de ativação.

**Observação:** As regras em uso em produção inicialmente não continham as proteções InfinitePay. O teste local e o CI não publicam essas regras. Não dê acesso para o restaurante mudar os campos financeiros de aprovação.

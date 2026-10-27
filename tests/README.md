# Testes das regras de push

Requer Node.js 24, Java 21 e acesso ao download oficial do emulador em
`storage.googleapis.com`. Execute a partir da raiz de `mane-delivery`:

```bash
npm install --prefix /tmp/mane-rules-tests @firebase/rules-unit-testing firebase firebase-tools
mkdir -p /tmp/mane-rules-tests/config /tmp/mane-rules-tests/emulators
XDG_CONFIG_HOME=/tmp/mane-rules-tests/config \
FIREBASE_EMULATORS_PATH=/tmp/mane-rules-tests/emulators \
NODE_PATH=/tmp/mane-rules-tests/node_modules \
/tmp/mane-rules-tests/node_modules/.bin/firebase emulators:exec \
  --project demo-push-rules --only firestore \
  'node --test tests/firestore_push_rules.test.cjs'
```

O projeto `demo-push-rules` não acessa o Firebase de produção. Os testes cobrem
registro, atualização e desativação de push, isolamento por UID, bloqueio de
criação de vínculos, validação dos campos, aceite de termos e acesso administrativo.

A atualização de push exige um vínculo existente com `role: restaurant` e
`restaurantId` não vazio. Somente `fcmTokens`, `fcmTokenUpdatedAt` e
`notificationsEnabled` podem mudar. São permitidos até 20 tokens não vazios,
de até 4096 caracteres cada; `fcmTokenUpdatedAt` deve usar `serverTimestamp()`.
O vínculo legado por `termsAcceptedUid` continua válido para o aceite de termos,
mas não autoriza gravar tokens no documento de outro UID.

Estas regras precisam ser publicadas separadamente para afetar produção.

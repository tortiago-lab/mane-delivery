# Testes seguros das regras InfinitePay — Mané Delivery

Estes testes usam **somente** o Firestore Emulator (projeto fictício `demo-mane-infinitepay`).
Nenhum teste acessa ou altera o Firestore de produção `pede-ai-floripa`, nem faz deploy,
nem habilita cobranças no Cloudflare Worker.

## Pré-requisitos
- Node.js instalado (22 ou 24)
- Java JDK 21 (`java -version`)
- Terminal do VS Code aberto em `C:\Users\tiago\Projetos\mane_delivery_v2`

## Puxar apenas os testes do GitHub, sem trocar de branch

No PowerShell:

```powershell
cd C:\Users\tiago\Projetos\mane_delivery_v2
git fetch origin
git restore --source=origin/feature/infinitepay-checkout-instalacao-segura-20261107 --worktree -- tests/infinitepay firebase.emulator.infinitepay.json
npm install --prefix .\tests\infinitepay --no-audit --no-fund
npm run test:rules --prefix .\tests\infinitepay
```

O primeiro `npm install` pode baixar o emulador. O comando seguinte inicializa o
emulador local automaticamente, executa os testes e encerra o emulador. A porta
Firestore utilizada no computador é `127.0.0.1:8086`. Se já estiver ocupada,
encerre o outro processo antes de executar novamente.

**Não execute** `git checkout`, `git reset --hard` ou `firebase deploy` neste
procedimento. O `git restore` acima atua somente em `tests/infinitepay` e no arquivo isolado `firebase.emulator.infinitepay.json`.

## O que é testado

- Cliente autenticado pode criar pedido InfinitePay **somente** aguardando pagamento
- Cliente não pode forjar aprovação ou campos de transação financeira
- Cliente não pode alterar o próprio pedido para Pago
- Cliente sem login ou outro cliente não cria pedidos em nome alheio
- Pix convencional continua podendo informar pagamento manual
- Pagamento na entrega continua permitido
- Lojista vê apenas seus pedidos e não confirma InfinitePay antes do pagamento
- Lojista pode avançar status de pedido já pago, mas não alterar o status financeiro
- Lojista pode atualizar dados comuns, mas não ativar InfinitePay nem verificar sua própria tag
- Administrador pode aprovar identidade e ativação financeira
- `infinitepay_payments` é inacessível para todos os clientes SDK, inclusive admin autenticado

## Interpretação

`pass` para todos os testes + processo encerrando com sucesso = regras aprovadas
**no emulador**. Isso **não garante**, por si só, a segurança do Worker e webhook,
nem comprova que o arquivo local coincide com o publicado no Firebase. O deploy
de regras deve ser uma etapa separada, após revisão de permissões no projeto real.

Se aparecer `java not found`, instale JDK 21 e reabra o terminal.
Se aparecer `ECONNREFUSED 127.0.0.1:8086`, verifique se o Firebase Emulator iniciou.

# Aplicar a identidade do cardápio em uma cópia local divergente

Use este atualizador quando `git pull` estiver bloqueado por alterações locais.
Ele aplica apenas a funcionalidade de identidade visual dos restaurantes,
comparando os arquivos com os commits revisados da funcionalidade. Sua branch,
o índice Git e os arquivos fora da lista permanecem como estão.

No PowerShell, dentro da pasta do cliente **ou** do painel:

```powershell
git fetch origin main
if ($LASTEXITCODE -ne 0) { throw "Falha ao buscar a atualizacao." }

$atualizador = Join-Path $env:TEMP "mane-identidade-cardapio-local.mjs"
node -e "require('node:fs').writeFileSync(process.argv[1], require('node:child_process').execFileSync('git', ['show', 'origin/main:scripts/aplicar-identidade-cardapio-local.mjs']))" "$atualizador"
if ($LASTEXITCODE -ne 0) { throw "Falha ao carregar o atualizador." }

node "$atualizador"
if ($LASTEXITCODE -ne 0) { throw "Atualizacao interrompida. Confira a mensagem acima." }
```

O projeto é identificado pelo `origin`. O mesmo comando serve para as duas pastas.
Não execute `git pull` antes deste procedimento se ele estiver bloqueado.

O atualizador prepara todos os arquivos antes da primeira escrita. Alterações
locais independentes são preservadas. Conflitos no mesmo trecho interrompem a
aplicação e informam os caminhos envolvidos, sem deixar marcadores no código.
Arquivos novos diferentes, exclusões locais, links simbólicos e codificações
incompatíveis também interrompem a aplicação.

Não cria backups persistentes, não troca de branch, não faz commits ou staging,
não instala dependências e não executa build ou deploy. Arquivos temporários de
comparação são removidos. Em caso de erro de escrita, tenta restaurar somente
as próprias escritas, sem sobrescrever alterações posteriores de um editor.

No cliente, pode corrigir a expectativa antiga de 1000 px do teste de imagens
exatamente fornecido pelo usuário. Isso exige reconhecer a URL, a expressão
antiga e o limite de 1600 px já existente na função local. Outros testes locais
são preservados, e a função de imagens não é modificada.

Depois da aplicação, execute os testes Flutter e use a configuração de build e
pagamento habitual. No painel publicado, a cor fica em **Ajustes → Identidade
visual → Cor do cardápio**. Uma combinação sem conflitos não substitui a
validação de execução na versão local do Flutter.

Para verificar somente a compatibilidade, sem escrever:

```powershell
node "$atualizador" --dry-run
```

O comportamento de aplicação é verificado com fixtures Git isoladas:

```sh
node --test scripts/menu-identity-local-update.test.mjs
```

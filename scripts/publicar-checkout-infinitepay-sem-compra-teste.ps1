# Publica somente checkout Flutter, preservando modificacoes existentes.
# Exige Worker ativo e restrito a pizza-floripa. Sem compra de teste.
# Uma publicacao sem transacao de validacao nao comprova recebimento bancario.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repo = (git rev-parse --show-toplevel).Trim()
if ($LASTEXITCODE -ne 0 -or !(Test-Path (Join-Path $repo 'firebase.json'))) {
    throw 'Abra o PowerShell dentro da pasta do projeto Mané Delivery.'
}
Push-Location $repo
$patch = Join-Path $env:TEMP ('mane-infinitepay-checkout-' + [guid]::NewGuid() + '.patch')
try {
    $health = Invoke-RestMethod 'https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev/health' -TimeoutSec 20
    if ($health.service -ne 'mane-delivery-pagamentos' -or $health.livePaymentsEnabled -ne $true) {
        throw 'Worker nao esta ativo para cobrancas. Nenhum arquivo foi alterado ou publicado.'
    }
    & git fetch origin
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao buscar correcoes do GitHub.' }
    $path = 'lib/screens/checkout/checkout_screen.dart'
    if (!(Test-Path $path)) { throw 'Checkout Flutter nao encontrado.' }
    $source = Get-Content $path -Raw
    if (!$source.Contains('_infinitePayAvailabilityMessage')) {
        # Gerar patch por CMD para preservar bytes e caracteres acentuados.
        $command = 'git diff --binary origin/feature/infinitepay-pizza-floripa-go-live-20261107 origin/feature/infinitepay-checkout-visibilidade-20261107 -- lib/screens/checkout/checkout_screen.dart > "' + $patch + '"'
        & cmd.exe /d /s /c $command
        if ($LASTEXITCODE -ne 0 -or !(Test-Path $patch) -or (Get-Item $patch).Length -eq 0) {
            throw 'Nao foi possivel obter o patch de checkout.'
        }
        & git apply --check $patch
        if ($LASTEXITCODE -ne 0) {
            throw 'Seu checkout local difere da versao esperada. Nada foi modificado. Nao force a substituicao.'
        }
        $backup = Join-Path $env:TEMP ('mane-checkout-backup-' + [guid]::NewGuid() + '.dart')
        Copy-Item -LiteralPath $path -Destination $backup
        Write-Host "Backup de seguranca salvo em: $backup"
        & git apply $patch
        if ($LASTEXITCODE -ne 0) { throw 'Nao foi possivel aplicar correcao com seguranca.' }
        Write-Host 'Correcao da InfinitePay aplicada sem substituir o restante do checkout.' -ForegroundColor Green
    } else {
        Write-Host 'Checkout ja contem a correcao; nao aplicarei duas vezes.'
    }
    $env:INFINITEPAY_WORKER_URL = 'https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev'
    # Compilacao tecnica sem nenhuma transacao, webhook ou cobranca.
    & flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao preparar Flutter.' }
    & node scripts/build-web.mjs
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao compilar cardapio. Nada publicado.' }
    Write-Host 'ATENCAO: nao houve compra de validacao. A primeira venda real requer acompanhamento.' -ForegroundColor Yellow
    & firebase deploy --only hosting:cliente --project pede-ai-floripa
    if ($LASTEXITCODE -ne 0) { throw 'Falha na publicacao; verifique o terminal.' }
    Write-Host 'Cardapio publicado. InfinitePay sera mostrada se Firebase autorizar a Pizza Floripa.' -ForegroundColor Green
    Write-Host 'Se surgir qualquer falha na primeira venda, pause cobrancas do Worker.'
}
finally {
    Remove-Item $patch -ErrorAction SilentlyContinue
    Pop-Location
}

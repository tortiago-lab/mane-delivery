# Botao de emergencia: pausa cobrancas InfinitePay no Worker inteiro.
# Nao altera Firestore, Pix, cardapio ou pedidos ja realizados.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = (& git rev-parse --show-toplevel).Trim()
if ($LASTEXITCODE -ne 0 -or !$root) { throw 'Execute dentro do repositorio Mané Delivery.' }
$branch = 'feature/infinitepay-pizza-floripa-go-live-20261107'
$release = Join-Path $env:TEMP ('mane-infinitepay-pausa-' + [guid]::NewGuid().ToString('N'))
$atWorker = $false
try {
    & git -C $root fetch origin
    if ($LASTEXITCODE -ne 0) { throw 'git fetch falhou.' }
    & git -C $root worktree add --detach $release ("origin/" + $branch)
    if ($LASTEXITCODE -ne 0) { throw 'Nao foi possivel preparar Worker auditado.' }
    $workerDir = Join-Path $release 'integrations/infinitepay/worker'
    $vars = Get-Content (Join-Path $workerDir 'wrangler.toml') -Raw
    foreach ($setting in @('INFINITEPAY_ENABLE_CHECKOUT = "false"', 'INFINITEPAY_ENABLED_RESTAURANTS = ""', 'INFINITEPAY_ALLOW_HANDLE_ONLY = "false"')) {
        if (!$vars.Contains($setting)) { throw 'Configuração de bloqueio incompleta: ' + $setting }
    }
    Push-Location $workerDir
    $atWorker = $true
    & npm.cmd install --ignore-scripts --no-audit --no-fund
    if ($LASTEXITCODE -ne 0) { throw 'npm install falhou.' }
    Write-Host 'PAUSANDO pagamentos InfinitePay na Cloudflare...' -ForegroundColor Yellow
    & npx.cmd --no-install wrangler deploy
    if ($LASTEXITCODE -ne 0) { throw 'Falha no deploy de desativacao: bloqueie no painel Cloudflare.' }
    $health = Invoke-RestMethod 'https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev/health' -TimeoutSec 20
    if ($health.livePaymentsEnabled -ne $false) {
        throw 'ALERTA: /health nao confirma bloqueio de pagamentos.'
    }
    Write-Host 'OK: novas cobrancas InfinitePay DESATIVADAS. Pix e outros recursos inalterados.' -ForegroundColor Green
    Write-Host 'Transacoes ja pagas precisam de reconciliacao no painel InfinitePay.'
}
finally {
    if ($atWorker) { Pop-Location }
    if (Test-Path $release) {
        try { & git -C $root worktree remove --force $release 2>$null } catch { }
    }
}

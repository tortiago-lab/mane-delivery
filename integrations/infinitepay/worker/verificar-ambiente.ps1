# Auditoria somente-leitura do ambiente de pagamentos.
# Nao cria segredos, nao faz deploy, nao ativa cobranças.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..\..')
Push-Location (Join-Path $root 'integrations\infinitepay\worker')
try {
    if (!(Get-Command npx.cmd -ErrorAction SilentlyContinue)) {
        throw 'Node.js/npm nao encontrado.'
    }
    if (!(Test-Path '.\node_modules\.bin\wrangler.cmd')) {
        Write-Host 'Instalando dependencias locais do Worker...'
        & npm.cmd install --ignore-scripts --no-audit --no-fund
        if ($LASTEXITCODE -ne 0) { throw 'Falha ao instalar dependencias.' }
    }
    Write-Host '=== Conta Cloudflare (sem tokens) ==='
    & npx.cmd --no-install wrangler whoami
    if ($LASTEXITCODE -ne 0) {
        throw 'Faca login com npx wrangler login e repita.'
    }

    Write-Host '=== Segredos exigidos (somente presenca, valores nunca sao exibidos) ==='
    $raw = (& npx.cmd --no-install wrangler secret list --format json 2>&1)
    if ($LASTEXITCODE -ne 0) { throw 'Nao foi possivel listar segredos do Worker.' }
    $secrets = ($raw | Out-String | ConvertFrom-Json)
    $names = @($secrets | ForEach-Object { $_.name })
    foreach ($key in @('FIREBASE_SERVICE_ACCOUNT_JSON')) {
        if ($names -contains $key) {
            Write-Host "OK: $key configurado"
        } else {
            Write-Host "PENDENTE: $key ausente"
        }
    }
    if ($names -contains 'INFINITEPAY_MERCHANTS_JSON') {
        Write-Host 'INFO: configuracao opcional por restaurante existe (conteudo nao verificado)'
    } else {
        Write-Host 'INFO: INFINITEPAY_MERCHANTS_JSON ausente (configuracao opcional conforme o tipo de conta)'
    }
    Write-Host '=== Saude do Worker publicado ==='
    $health = Invoke-RestMethod -Uri 'https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev/health' -Method Get -TimeoutSec 20
    if ($health.service -ne 'mane-delivery-pagamentos' -or $health.status -ne 'online') {
        throw 'A resposta /health nao corresponde ao Worker esperado.'
    }
    if ($health.livePaymentsEnabled -ne $false) {
        throw 'ALERTA: COBRANCAS ATIVAS. Interrompa os testes e revise Cloudflare.'
    }
    Write-Host 'OK: Worker online e cobrancas DESATIVADAS'
    Write-Host '=== Codigo de cobranca no GitHub ==='
    if (Test-Path '.\wrangler.toml') {
        $config = Get-Content '.\wrangler.toml' -Raw
        if ($config -notmatch 'INFINITEPAY_ENABLE_CHECKOUT\s*=\s*"false"') {
            throw 'Alerta: configuracao local nao desativa cobrancas.'
        }
        if ($config -notmatch 'INFINITEPAY_ALLOW_HANDLE_ONLY\s*=\s*"false"') {
            throw 'Alerta: configuracao local permite handle-only.'
        }
        Write-Host 'OK: flags locais de pagamentos seguem bloqueadas'
    }
    Write-Host 'AUDITORIA SOMENTE-LEITURA CONCLUIDA. NAO PUBLICOU NADA.'
} finally {
    Pop-Location
}

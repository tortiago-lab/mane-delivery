# Publicação inicial do Worker de pagamentos — sem ativar cobranças.
# Execute no PowerShell, dentro de integrations/infinitepay/worker:
# powershell -ExecutionPolicy Bypass -File .\deploy-seguro.ps1
$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

Push-Location $PSScriptRoot
try {
    if (!(Test-Path ".\wrangler.toml") -or !(Test-Path ".\package.json") -or !(Test-Path ".\src\index.js")) {
        throw "A pasta do Worker está incompleta."
    }
    if (!(Get-Command node -ErrorAction SilentlyContinue) -or !(Get-Command npm.cmd -ErrorAction SilentlyContinue)) {
        throw "Instale o Node.js LTS antes de publicar: https://nodejs.org"
    }
    Write-Host "Preparando Mané Delivery - Cloudflare Worker" -ForegroundColor Cyan
    & npm.cmd install
    if ($LASTEXITCODE -ne 0) { throw "npm install falhou." }

    # A Cloudflare faz a autorização pelo navegador, se ainda não houver sessão.
    & npx.cmd wrangler whoami
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Faça login na conta Cloudflare que contém mane-delivery-pagamentos." -ForegroundColor Yellow
        & npx.cmd wrangler login
        if ($LASTEXITCODE -ne 0) { throw "Login Cloudflare falhou." }
    }

    Write-Host "Empacotando o Worker localmente, sem publicar..." -ForegroundColor Cyan
    & npx.cmd wrangler deploy --dry-run --outdir .wrangler-preview
    if ($LASTEXITCODE -ne 0) { throw "Empacotamento do Worker falhou." }

    Write-Host "Publicando somente o Worker mane-delivery-pagamentos..." -ForegroundColor Cyan
    & npx.cmd wrangler deploy
    if ($LASTEXITCODE -ne 0) { throw "Deploy Cloudflare falhou." }

    $url = "https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev/health"
    Write-Host "Testando $url" -ForegroundColor Cyan
    $response = Invoke-RestMethod -Uri $url -Method Get -TimeoutSec 20
    if ($response.service -ne "mane-delivery-pagamentos" -or $response.status -ne "online") {
        throw "A resposta do Worker não corresponde ao servidor esperado. Não ative pagamentos."
    }
    if ($response.livePaymentsEnabled -ne $false) {
        throw "ALERTA: cobranças aparecem habilitadas. Desative INFINITEPAY_ENABLE_CHECKOUT na Cloudflare imediatamente."
    }
    Write-Host "SUCESSO: Worker publicado e rota /health acessível. Pagamentos continuam DESATIVADOS." -ForegroundColor Green
}
finally {
    Pop-Location
}

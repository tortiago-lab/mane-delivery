# Firestore Rules: teste isolado, sem acesso ao projeto real.
# Executar da raiz Flutter: powershell -NoProfile -ExecutionPolicy Bypass -File scripts/infinitepay-tests/executar-testes.ps1
$ErrorActionPreference = "Stop"
$repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
Set-Location $repo
if (-not (Test-Path "firestore.rules")) { throw "Arquivo firestore.rules nao encontrado." }
Write-Host "Instalando apenas dependencias dos testes de seguranca..." -ForegroundColor Cyan
npm install --prefix scripts/infinitepay-tests --ignore-scripts --no-audit --no-fund
if ($LASTEXITCODE -ne 0) { throw "npm install falhou." }
$firebase = Join-Path $PSScriptRoot "node_modules\.bin\firebase.cmd"
if (-not (Test-Path $firebase)) { throw "Emulador nao instalado." }
Write-Host "Iniciando SOMENTE Firestore Emulator; projeto DEMO, sem deploy..." -ForegroundColor Cyan
& $firebase emulators:exec --only firestore --project demo-mane-infinitepay-security --config scripts/infinitepay-tests/firebase-emulator.json "node --test scripts/infinitepay-tests/firestore-rules.test.mjs"
if ($LASTEXITCODE -ne 0) { throw "Testes de seguranca FALHARAM. NAO publicar regras." }
Write-Host "TESTES DE SEGURANCA APROVADOS. NENHUM DEPLOY REALIZADO." -ForegroundColor Green

# Versao assistida: audita, prepara release isolado e opcionalmente publica.
# Nao le nem grava a API Key; ela deve estar num secret do Worker.
# Exemplos:
# powershell -ExecutionPolicy Bypass -File .\scripts\ativar-pizza-floripa-infinitepay.ps1
# powershell -ExecutionPolicy Bypass -File .\scripts\ativar-pizza-floripa-infinitepay.ps1 -Publicar
param([switch]$Publicar, [switch]$PermitirSomenteTag)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$reviewedRulesHash = '30f9ba6bb9167006c7b2426226ac7620e7015411'
$project = 'pede-ai-floripa'
$workerUrl = 'https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev'
$restaurant = 'pizza-floripa'
$tag = 'tiago-duarte-hx0'
$releaseRoot = Join-Path ([IO.Path]::GetTempPath()) ('mane-pizza-release-' + [guid]::NewGuid().ToString('N'))
$workerPublished = $false
$oldWorkerUrl = [Environment]::GetEnvironmentVariable('INFINITEPAY_WORKER_URL', 'Process')
$atRoot = $false
$atRelease = $false
$atWorker = $false

function RunChecked([string]$title, [scriptblock]$action) {
    Write-Host "==> $title" -ForegroundColor Cyan
    & $action
    if ($LASTEXITCODE -ne 0) { throw "Falha: $title (codigo $LASTEXITCODE)." }
}
function MustContain([string]$file, [string]$pattern, [string]$message) {
    if (!(Test-Path $file) -or !(Select-String -Path $file -Pattern $pattern -Quiet)) {
        throw $message
    }
}
function NewCommittedRelease([string]$repositoryRoot, [string]$destination) {
    # Build the reviewed commit only; never include a partial local integration.
    $relevantPaths = @('lib', 'web', 'assets', 'test', 'pubspec.yaml', 'pubspec.lock',
        'firebase.json', '.firebaserc', 'firestore.rules', 'integrations/infinitepay', 'scripts')
    $dirty = @(& git -C $repositoryRoot status --porcelain --untracked-files=all -- @relevantPaths)
    if ($LASTEXITCODE -ne 0) { throw 'Nao foi possivel conferir as alteracoes locais.' }
    if ($dirty.Count -gt 0) {
        throw ('Ha arquivos da release sem commit. Revise e faca commit antes de preparar: ' + ($dirty -join '; '))
    }
    $commit = (& git -C $repositoryRoot rev-parse --verify HEAD).Trim()
    if ($LASTEXITCODE -ne 0) { throw 'Nao foi possivel identificar o commit atual.' }
    if (Test-Path -LiteralPath $destination) { throw 'A pasta temporaria da release ja existe.' }
    New-Item -ItemType Directory -Path $destination | Out-Null
    $archive = Join-Path $destination '.source-release.tar'
    try {
        RunChecked 'Exportar o commit atual para release temporaria (sem alterar seu projeto)' {
            & git -C $repositoryRoot archive --format=tar ("--output=" + $archive) $commit
        }
        RunChecked 'Extrair a release temporaria' { & tar -xf $archive -C $destination }
    } finally {
        if (Test-Path -LiteralPath $archive) { Remove-Item -LiteralPath $archive -Force }
    }
    return $commit
}
function UpdateReleaseFlag([string]$file, [string]$name, [string]$value) {
    if (!(Test-Path -LiteralPath $file)) { throw "Arquivo wrangler.toml nao encontrado: $file" }
    # Evita regex em arquivo inteiro: git no Windows pode usar CRLF ou LF.
    # Cada variavel de ambiente deve existir UMA unica vez como linha normal.
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    $lines = [IO.File]::ReadAllLines($file)
    $found = 0
    for ($i = 0; $i -lt $lines.Length; $i++) {
        $line = $lines[$i].Trim().TrimStart([char]0xFEFF)
        if ($line.StartsWith($name + ' ', [StringComparison]::Ordinal) -or
            $line.StartsWith($name + '=', [StringComparison]::Ordinal)) {
            $parts = $line.Split('=', 2)
            if ($parts.Length -ne 2 -or $parts[0].Trim() -cne $name) {
                throw "Formato inesperado de $name em $file (linha $($i+1))."
            }
            if ($parts[1].Trim() -notmatch '^"[^"]*"$') {
                throw "Valor inesperado de $name em $file (linha $($i+1))."
            }
            $lines[$i] = $name + ' = "' + $value + '"'
            $found++
        }
    }
    if ($found -ne 1) {
        $present = ($lines | Where-Object { $_ -like '*INFINITEPAY*' -or $_ -like '*ALLOWED_ORIGINS*' }) -join '; '
        throw "Variavel $name encontrada $found vezes em wrangler.toml. Configuracao: $present"
    }
    [IO.File]::WriteAllLines($file, $lines, $utf8)
    $check = [IO.File]::ReadAllText($file)
    if (!$check.Contains($name + ' = "' + $value + '"')) {
        throw "Nao foi possivel verificar a gravacao de $name em wrangler.toml."
    }
}

function WorkerDeploy([string]$title) {
    Write-Host "==> $title" -ForegroundColor Cyan
    & npx.cmd --no-install wrangler deploy
    if ($LASTEXITCODE -ne 0) { throw "Deploy Cloudflare falhou: $title" }
}

try {
    foreach ($cmd in @('git', 'tar', 'node', 'npm.cmd', 'npx.cmd', 'flutter', 'firebase')) {
        if (!(Get-Command $cmd -ErrorAction SilentlyContinue)) { throw "Comando ausente: $cmd" }
    }
    $root = (& git rev-parse --show-toplevel).Trim()
    if ($LASTEXITCODE -ne 0 -or !(Test-Path (Join-Path $root 'firebase.json'))) {
        throw 'Abra o PowerShell dentro do projeto Mané Delivery.'
    }
    Push-Location $root
    $atRoot = $true

    $releaseCommit = NewCommittedRelease $root $releaseRoot
    Write-Host "Release baseada no commit: $releaseCommit"
    Push-Location $releaseRoot
    $atRelease = $true

    $rules = Join-Path $releaseRoot 'firestore.rules'
    MustContain $rules 'match /infinitepay_payments/' 'Regras locais nao contêm colecao financeira protegida.'
    MustContain $rules "paymentMethod == 'InfinitePay'" 'Regras locais nao autorizam pedido pendente InfinitePay.'
    MustContain $rules 'infinitePayVerifiedHandle' 'Regras locais nao protegem identidade financeira.'
    MustContain (Join-Path $releaseRoot 'lib/screens/checkout/checkout_screen.dart') 'InfinitePayCheckoutService' 'Checkout da release ainda nao tem integracao Flutter.'
    MustContain (Join-Path $releaseRoot 'lib/services/infinitepay_checkout_service.dart') 'INFINITEPAY_WORKER_URL' 'Servico de checkout nao aceita a URL segura do Worker.'
    MustContain (Join-Path $releaseRoot 'lib/services/firebase_order_service.dart') 'InfinitePay' 'Servico de pedidos da release nao reconhece InfinitePay.'

    $localRulesHash = (& git -C $root hash-object $rules).Trim()
    if ($LASTEXITCODE -ne 0 -or $localRulesHash -cne $reviewedRulesHash) {
        throw "As regras locais mudaram desde a revisao. SHA atual: $localRulesHash. Nao publicar sem nova revisao."
    }
    RunChecked 'Compilar regras do Firestore SEM publicar' {
        & firebase deploy --only firestore:rules --project $project --dry-run
    }

    $workerDir = Join-Path $releaseRoot 'integrations/infinitepay/worker'
    $toml = Join-Path $workerDir 'wrangler.toml'
    MustContain $toml 'INFINITEPAY_ENABLED_RESTAURANTS = ""' 'Worker sem allowlist de seguranca.'
    MustContain $toml 'INFINITEPAY_ENABLE_CHECKOUT = "false"' 'Worker da release nao esta bloqueado por padrao.'
    MustContain $toml 'INFINITEPAY_ALLOW_HANDLE_ONLY = "false"' 'Worker da release permite chave ausente.'
    MustContain (Join-Path $workerDir 'src/checkout.mjs') 'restaurantCheckoutAllowed' 'Worker nao restringe restaurante.'
    Push-Location $workerDir
    $atWorker = $true

    RunChecked 'Instalar dependencias apenas na release temporaria' {
        & npm.cmd ci --ignore-scripts --no-audit --no-fund
    }
    RunChecked 'Testar simulacoes de webhook e seguranca do Worker' {
        $workerTests = @(Get-ChildItem -LiteralPath src -Filter '*.test.mjs' | ForEach-Object { $_.FullName })
        if ($workerTests.Count -eq 0) { throw 'Nenhum teste do Worker encontrado na release.' }
        & node --test @workerTests
    }
    RunChecked 'Empacotar Worker SEM publicar' {
        & npx.cmd --no-install wrangler deploy --dry-run --outdir .wrangler-preview
    }
    Write-Host '==> Conferir apenas NOMES dos segredos Cloudflare' -ForegroundColor Cyan
    $secretsText = & npx.cmd --no-install wrangler secret list --format json
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao listar secrets do Worker.' }
    $secrets = ($secretsText | Out-String | ConvertFrom-Json)
    $secretNames = @($secrets | ForEach-Object { $_.name })
    $requiredSecrets = @('FIREBASE_SERVICE_ACCOUNT_JSON')
    if (!$PermitirSomenteTag) { $requiredSecrets += 'INFINITEPAY_MERCHANTS_JSON' }
    foreach ($name in $requiredSecrets) {
        if ($secretNames -notcontains $name) {
            throw "Falta secret $name. Nao continuar."
        }
        Write-Host "OK secret presente: $name"
    }
    $health = Invoke-RestMethod -Uri ($workerUrl + '/health') -Method Get -TimeoutSec 20
    if ($health.service -ne 'mane-delivery-pagamentos' -or $health.status -ne 'online') {
        throw 'O Worker publicado nao passou no health check.'
    }
    if ($health.livePaymentsEnabled -ne $false) {
        throw 'Cobranças ja estao habilitadas no Worker. Nao prosseguir sem investigar.'
    }

    Pop-Location
    $atWorker = $false

    # Todos os auxiliares e dependencias vem do mesmo commit, sem copiar arquivos
    # para o projeto local nem misturar versoes antigas e novas.
    $releaseScriptsDir = Join-Path $releaseRoot 'scripts'
    foreach ($helper in @('build-web.mjs', 'infinitepay-build-config.mjs', 'restaurant-previews.mjs')) {
        if (!(Test-Path -LiteralPath (Join-Path $releaseScriptsDir $helper))) {
            throw "Script de compilacao $helper nao existe na release auditada."
        }
    }
    MustContain (Join-Path $releaseScriptsDir 'build-web.mjs') 'infinitepay-build-config.mjs' 'O build-web.mjs nao carrega sua configuracao de checkout.'
    MustContain (Join-Path $releaseScriptsDir 'infinitepay-build-config.mjs') 'INFINITEPAY_WORKER_URL' 'A configuracao de compilacao nao aceita a URL segura do Worker.'
    RunChecked 'Testar configuracao de compilacao do checkout' { & node --test scripts/infinitepay-build-config.test.mjs }
    $env:INFINITEPAY_WORKER_URL = $workerUrl
    RunChecked 'Preparar dependencias Flutter' { & flutter pub get --enforce-lockfile }
    RunChecked 'Compilar cardapio Web com URL do Worker (SEM publicar)' {
        & node scripts/build-web.mjs
    }
    Write-Host 'RELEASE PRONTA PARA PUBLICACAO. Nenhuma cobranca ativada.' -ForegroundColor Green
    if (!$Publicar) {
        Write-Host 'Antes de publicar: titularidade da tag confirmada; regras revisadas;'
        Write-Host 'Firestore restaurantes/pizza-floripa: infinitePayHandle = tiago-duarte-hx0,'
        Write-Host 'infinitePayVerifiedHandle = tiago-duarte-hx0, infinitePayEnabled = true'
        Write-Host 'atualizados pela conta administradora.'
        if ($PermitirSomenteTag) {
            Write-Host 'Modo somente tag solicitado: links nao tem garantia de uso unico ou expiracao.' -ForegroundColor Yellow
        } else {
            Write-Host 'Confirme a API Key da mesma conta no secret Cloudflare.'
        }
        Write-Host 'Depois execute o mesmo script com -Publicar, SOMENTE quando estiver validado.'
        return
    }

    Write-Host ''
    Write-Host 'ATENCAO: VOCE ESTA PRESTES A HABILITAR COBRANCAS REAIS NA PIZZA FLORIPA.' -ForegroundColor Yellow
    Write-Host 'Valide que voce tem autorizacao para receber valores da Pizza Floripa'
    Write-Host 'na InfiniteTag informada.'
    if ($PermitirSomenteTag) {
        Write-Host 'SEM CHAVE: o link pode aceitar pagamentos repetidos e nao expira no provedor.' -ForegroundColor Yellow
    } else {
        Write-Host 'A API Key deve pertencer a MESMA conta.'
    }
    Write-Host 'No Firestore, os campos administrativos devem estar aprovados,'
    Write-Host 'incluindo infinitePayVerifiedHandle e infinitePayEnabled=true.'
    Write-Host 'A documentacao InfinitePay NAO possui sandbox; cada compra gera dinheiro real.'
    $authorization = 'AUTORIZO-PAGAMENTOS-PIZZA-FLORIPA'
    if ($PermitirSomenteTag) { $authorization += '-SEM-CHAVE' }
    $confirmation = Read-Host "Digite exatamente $authorization para publicar (ou ENTER para cancelar)"
    if ($confirmation -cne $authorization) {
        Write-Host 'Cancelado. Nenhuma publicacao realizada.' -ForegroundColor Yellow
        return
    }

    RunChecked 'PUBLICAR somente as regras Firestore revisadas' {
        & firebase deploy --only firestore:rules --project $project
    }
    Push-Location $workerDir
    $atWorker = $true
    UpdateReleaseFlag $toml 'INFINITEPAY_ENABLE_CHECKOUT' 'true'
    UpdateReleaseFlag $toml 'INFINITEPAY_ENABLED_RESTAURANTS' $restaurant
    if ($PermitirSomenteTag) { UpdateReleaseFlag $toml 'INFINITEPAY_ALLOW_HANDLE_ONLY' 'true' }
    # Permitir APENAS a porta fixa do Flutter durante o teste, e revogar antes de publicar.
    UpdateReleaseFlag $toml 'ALLOWED_ORIGINS' 'https://manedeliveryapp.com.br,http://localhost:54000,http://127.0.0.1:54000'
    # Prepare o rollback antes da chamada; um deploy pode publicar parcialmente e retornar erro.
    $workerPublished = $true
    WorkerDeploy 'PUBLICAR Worker com pagamentos apenas para pizza-floripa'
    $health = Invoke-RestMethod -Uri ($workerUrl + '/health') -Method Get -TimeoutSec 20
    if ($health.livePaymentsEnabled -ne $true) {
        throw 'Worker nao retornou cobrancas habilitadas: rollback necessario.'
    }
    Pop-Location
    $atWorker = $false

    # Nao expor a forma de pagamento ao publico sem primeiro comprovar
    # o circuito real: link, recebimento e confirmacao no Firestore.
    Write-Host ''
    Write-Host 'TESTE REAL OBRIGATORIO ANTES DE PUBLICAR O CARDAPIO.' -ForegroundColor Yellow
    Write-Host 'Em OUTRO terminal, entre na release temporaria do commit validado:'
    Write-Host ('Set-Location -LiteralPath "' + $releaseRoot + '"')
    Write-Host 'flutter run -d chrome --web-port 54000 --dart-define=INFINITEPAY_WORKER_URL=https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev'
    Write-Host 'Crie um pedido na Pizza Floripa, pague um valor real e confirme:'
    Write-Host '1. Pagamento recebido na conta InfinitePay que deve receber pela Pizza Floripa.'
    Write-Host '2. Firestore pedidos/<ID>: paymentStatus=Pago e status=Confirmado.'
    Write-Host '3. O valor e o restaurante batem exatamente com o pedido feito.'
    $confirmed = Read-Host 'Se tudo foi confirmado, digite PAGAMENTO-CONFIRMADO-PIZZA. ENTER ou qualquer outra resposta cancela e pausa o Worker'
    if ($confirmed -cne 'PAGAMENTO-CONFIRMADO-PIZZA') {
        throw 'Teste real nao confirmado. O Worker sera desligado para seguranca.'
    }
    # Reverter permissao de CORS do teste antes de qualquer publicacao do site.
    Push-Location $workerDir
    $atWorker = $true
    UpdateReleaseFlag $toml 'ALLOWED_ORIGINS' 'https://manedeliveryapp.com.br'
    WorkerDeploy 'Remover acesso localhost do Worker antes do lancamento'
    Pop-Location
    $atWorker = $false
    $env:INFINITEPAY_WORKER_URL = $workerUrl
    RunChecked 'PUBLICAR cardapio do Mané Delivery com checkout InfinitePay' {
        & firebase deploy --only hosting:cliente --project $project
    }
    Write-Host 'PUBLICACAO FINALIZADA. Verifique imediatamente o checkout da Pizza Floripa.' -ForegroundColor Green
    Write-Host 'Faca um pedido de baixo valor com valor real, confirme na InfinitePay'
    Write-Host 'e confira no Firestore se paymentStatus virou Pago e status Confirmado.'
    Write-Host 'Se qualquer parte falhar, desative as cobrancas e nao divulgue ate corrigir.'
}
catch {
    Write-Host ("ERRO: " + $_.Exception.Message) -ForegroundColor Red
    if ($workerPublished) {
        Write-Host 'Tentando DESATIVAR COBRANCAS imediatamente no Worker...' -ForegroundColor Yellow
        try {
            if ($atWorker) { Pop-Location; $atWorker = $false }
            Push-Location $workerDir
            $atWorker = $true
            UpdateReleaseFlag $toml 'INFINITEPAY_ENABLE_CHECKOUT' 'false'
            UpdateReleaseFlag $toml 'INFINITEPAY_ENABLED_RESTAURANTS' ''
            UpdateReleaseFlag $toml 'INFINITEPAY_ALLOW_HANDLE_ONLY' 'false'
            UpdateReleaseFlag $toml 'ALLOWED_ORIGINS' 'https://manedeliveryapp.com.br'
            WorkerDeploy 'ROLLBACK EMERGENCIAL: cobranças OFF'
            Write-Host 'Cobranças desativadas apos erro. Confirme no /health.' -ForegroundColor Yellow
        } catch {
            Write-Host 'CRITICO: rollback falhou. Desative INFINITEPAY_ENABLE_CHECKOUT na Cloudflare AGORA.' -ForegroundColor Red
        }
    }
    throw
}
finally {
    if ($atWorker) { Pop-Location }
    if ($atRelease) { Pop-Location }
    if ($atRoot) { Pop-Location }
    if ($null -eq $oldWorkerUrl) {
        Remove-Item Env:INFINITEPAY_WORKER_URL -ErrorAction SilentlyContinue
    } else {
        $env:INFINITEPAY_WORKER_URL = $oldWorkerUrl
    }
    if (Test-Path $releaseRoot) {
        try {
            Remove-Item -LiteralPath $releaseRoot -Recurse -Force -ErrorAction Stop
        } catch {
            Write-Host "Release temporaria mantida em $releaseRoot"
        }
    }
}


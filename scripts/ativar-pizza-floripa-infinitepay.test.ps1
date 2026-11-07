# Offline tests: parse functions, use disposable Git fixtures, never deploy or log in.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$scriptFile = Join-Path $PSScriptRoot 'ativar-pizza-floripa-infinitepay.ps1'
$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptFile, [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count -gt 0) { throw ($parseErrors.Message -join '; ') }
foreach ($name in @('RunChecked', 'MustContain', 'UpdateReleaseFlag', 'NewCommittedRelease')) {
    $functionAst = $ast.Find({ param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
    }, $true)
    if (!$functionAst) { throw "Missing function: $name" }
    Invoke-Expression $functionAst.Extent.Text
}
function Assert([bool]$condition, [string]$message) {
    if (!$condition) { throw $message }
}
function ExpectFailure([scriptblock]$action, [string]$pattern) {
    $failed = $false
    try { & $action | Out-Null } catch {
        $failed = $true
        Assert ($_.Exception.Message -match $pattern) ('Unexpected failure: ' + $_.Exception.Message)
    }
    Assert $failed 'Expected the operation to fail closed.'
}
$utf8 = New-Object System.Text.UTF8Encoding($false)
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('mane-rollout-test-' + [guid]::NewGuid().ToString('N'))
try {
    New-Item -ItemType Directory -Path $testRoot | Out-Null
    $repo = Join-Path $testRoot 'repo'
    New-Item -ItemType Directory -Path (Join-Path $repo 'lib') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $repo 'scripts') -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $repo 'lib/main.dart'), 'committed checkout', $utf8)
    foreach ($helper in @('build-web.mjs', 'infinitepay-build-config.mjs', 'restaurant-previews.mjs')) {
        [IO.File]::WriteAllText((Join-Path $repo ('scripts/' + $helper)), 'committed helper', $utf8)
    }
    & git init --quiet $repo
    if ($LASTEXITCODE -ne 0) { throw 'Fixture git init failed' }
    & git -C $repo add .
    & git -C $repo -c user.name=RolloutTest -c user.email=rollout@example.invalid commit --quiet -m fixture
    if ($LASTEXITCODE -ne 0) { throw 'Fixture commit failed' }
    $expectedCommit = (& git -C $repo rev-parse HEAD).Trim()
    [IO.File]::WriteAllText((Join-Path $repo 'notes.txt'), 'unrelated local file', $utf8)
    $release = Join-Path $testRoot 'release'
    $actualCommit = NewCommittedRelease $repo $release
    Assert ($actualCommit -ceq $expectedCommit) 'Archive did not use current committed HEAD.'
    Assert ([IO.File]::ReadAllText((Join-Path $release 'lib/main.dart')) -ceq 'committed checkout') 'Archive content mismatch.'
    Assert (Test-Path -LiteralPath (Join-Path $release 'scripts/infinitepay-build-config.mjs')) 'Build dependency is missing.'
    Assert (!(Test-Path -LiteralPath (Join-Path $release '.git'))) 'Archive must not create a worktree.'
    Assert (!(Test-Path -LiteralPath (Join-Path $release 'notes.txt'))) 'Uncommitted unrelated file leaked into archive.'
    Assert (!(Test-Path -LiteralPath (Join-Path $release '.source-release.tar'))) 'Intermediate archive was not removed.'
    Assert (Test-Path -LiteralPath (Join-Path $repo 'notes.txt')) 'Local file was changed.'
    Write-Host 'PASS: isolated current-HEAD archive includes helpers and preserves local files.'

    [IO.File]::WriteAllText((Join-Path $repo 'lib/main.dart'), 'dirty checkout', $utf8)
    $refusedRelease = Join-Path $testRoot 'dirty-release'
    ExpectFailure { NewCommittedRelease $repo $refusedRelease } 'sem commit'
    Assert (!(Test-Path -LiteralPath $refusedRelease)) 'Dirty release created files before rejection.'
    & git -C $repo add lib/main.dart
    ExpectFailure { NewCommittedRelease $repo $refusedRelease } 'sem commit'
    & git -C $repo reset --quiet HEAD -- lib/main.dart
    & git -C $repo checkout -- lib/main.dart
    [IO.File]::WriteAllText((Join-Path $repo 'scripts/new-helper.mjs'), 'untracked helper', $utf8)
    ExpectFailure { NewCommittedRelease $repo $refusedRelease } 'sem commit'
    Write-Host 'PASS: modified, staged and untracked release files are rejected.'

    foreach ($newline in @(([string][char]13 + [char]10), ([string][char]10))) {
        $toml = Join-Path $testRoot 'wrangler.toml'
        $raw = @('[vars]', 'INFINITEPAY_ENABLE_CHECKOUT = "false"',
            'INFINITEPAY_ALLOW_HANDLE_ONLY = "false"', 'INFINITEPAY_ENABLED_RESTAURANTS = ""') -join $newline
        [IO.File]::WriteAllText($toml, $raw, $utf8)
        UpdateReleaseFlag $toml 'INFINITEPAY_ENABLE_CHECKOUT' 'true'
        UpdateReleaseFlag $toml 'INFINITEPAY_ENABLED_RESTAURANTS' 'pizza-floripa'
        Assert ([IO.File]::ReadAllText($toml).Contains('INFINITEPAY_ALLOW_HANDLE_ONLY = "false"')) 'Default keyless flag changed.'
        UpdateReleaseFlag $toml 'INFINITEPAY_ENABLE_CHECKOUT' 'false'
        UpdateReleaseFlag $toml 'INFINITEPAY_ENABLED_RESTAURANTS' ''
        Assert ([IO.File]::ReadAllText($toml).Contains('INFINITEPAY_ENABLE_CHECKOUT = "false"')) 'Rollback flag failed.'
        [IO.File]::AppendAllText($toml, $newline + 'INFINITEPAY_ENABLE_CHECKOUT = "false"', $utf8)
        ExpectFailure { UpdateReleaseFlag $toml 'INFINITEPAY_ENABLE_CHECKOUT' 'true' } 'encontrada 2 vezes'
    }
    Write-Host 'PASS: CRLF/LF flag changes, rollback and duplicate rejection.'
    $rawScript = [IO.File]::ReadAllText($scriptFile)
    Assert ($rawScript -notmatch 'git worktree|git fetch|Copy-Item') 'Rollout mutates Git worktrees or copies helpers locally.'
    Assert ($rawScript.Contains('30f9ba6bb9167006c7b2426226ac7620e7015411')) 'Reviewed rules hash is not pinned.'
    Assert ($rawScript.Contains('if (!$Publicar)')) 'Prepare-only default is missing.'
    Assert ($rawScript.Contains('PAGAMENTO-CONFIRMADO-PIZZA')) 'Real-payment verification gate is missing.'
    Write-Host 'PASS: PowerShell syntax and publication safety gates.'
} finally {
    if (Test-Path -LiteralPath $testRoot) { Remove-Item -LiteralPath $testRoot -Recurse -Force }
}

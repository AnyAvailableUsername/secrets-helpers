<#
.SYNOPSIS
Decrypts every '.secret.encrypted' or '.env.encrypted' file in the repository using the
user's age identity.

.DESCRIPTION
Resolves the nearest Git repository root from the current directory (or uses -RepoRoot).
Discovers ciphertext recursively with ripgrep, including hidden and git-ignored paths while
excluding .git. The '.encrypted' marker is removed from immediately after '.secret' or
'.env':

    table.secret.encrypted.xlsx -> table.secret.xlsx
    foo.secret.encrypted        -> foo.secret
    archive.secret.encrypted.tar.gz -> archive.secret.tar.gz
    .env.encrypted              -> .env
    .env.encrypted.local        -> .env.local

The identity is the user-wide file at %APPDATA%\age\keys\identity.txt; run 'secrets init'
to create it. It is never written into a repository.

Each plaintext target is replaced only after age succeeds. Decryption OVERWRITES existing
local plaintext with the committed ciphertext, so encrypt local edits before decrypting.
Ciphertext files are kept.

.PARAMETER RepoRoot
Optional repository root. Defaults to the nearest directory containing .git, walking
upward from the current directory.

.EXAMPLE
secrets decrypt

.EXAMPLE
./Decrypt-Secrets.ps1
#>
[CmdletBinding()]
param(
    [string]$RepoRoot
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Secrets-Common.ps1')

Assert-SecretsTools -Tool @('age', 'rg')

$RepoRoot = Resolve-SecretsRepoRoot -RepoRoot $RepoRoot
$IdentityPath = Get-SecretsIdentityPath

if (-not (Test-Path -LiteralPath $IdentityPath)) {
    throw "No age identity at '$IdentityPath'. Run 'secrets init' inside a Git repository first."
}

$relativePaths = @(
    Get-SecretsMatchingFiles -Root $RepoRoot -Pattern @(
        '*.secret.encrypted', '*.secret.encrypted.*', '*.env.encrypted', '*.env.encrypted.*'
    ) |
        Where-Object { Test-SecretsEncryptedPath -Path (Join-Path $RepoRoot $_) }
)
if ($relativePaths.Count -eq 0) {
    Write-Host "No encrypted files marked '$($script:SecretsMarkers -join "' or '")' found under $RepoRoot - nothing to decrypt."
    return
}

$decrypted = @()
$failed = @()

foreach ($relativePath in $relativePaths) {
    $source = Join-Path $RepoRoot $relativePath
    if (-not (Test-SecretsEncryptedPath -Path $source)) {
        continue
    }

    $target = ConvertTo-SecretsPlaintextPath -Path $source
    $relativeTarget = Get-SecretsRelativeTargetPath -RelativeSource $relativePath -TargetName (Split-Path -Leaf $target)
    $directory = Split-Path -Parent $source
    $temp = Join-Path $directory ('.' + [System.IO.Path]::GetRandomFileName())

    try {
        $ageArgs = @('-d', '--identity', $IdentityPath, '--output', $temp, '--', $source)
        & age @ageArgs
        if ($LASTEXITCODE -ne 0) {
            throw "age exited with code $LASTEXITCODE"
        }
        if (-not (Test-Path -LiteralPath $temp)) {
            throw 'age produced no output'
        }

        Move-Item -LiteralPath $temp -Destination $target -Force
        $decrypted += $target
        Write-Host "decrypted  $relativePath -> $relativeTarget"
    }
    catch {
        if (Test-Path -LiteralPath $temp) {
            Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
        }
        $failed += "$relativePath ($($_.Exception.Message))"
    }
}

Write-Host ''
Write-Host "Decrypted $($decrypted.Count) file(s) using $IdentityPath"
if ($failed.Count -gt 0) {
    Write-Host "FAILED $($failed.Count) file(s):" -ForegroundColor Red
    $failed | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
    throw "Failed to decrypt $($failed.Count) file(s)."
}

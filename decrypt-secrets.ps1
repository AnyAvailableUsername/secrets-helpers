<#
.SYNOPSIS
Decrypts every '*.secret.encrypted' file in the repository using the local age identity.

.DESCRIPTION
Discovers ciphertext with ripgrep (including git-ignored paths, excluding .git) and
writes each file back to its plaintext name by removing only the final '.encrypted'.
Decryption targets are only replaced after age succeeded; ciphertext is kept.

The identity is read from %APPDATA%\age\keys\<repo-folder>.txt by default and is never
written into the repository. Use -IdentityPath to point at a different local key file.

.PARAMETER IdentityPath
Optional age identity file. Defaults to %APPDATA%\age\keys\<repo-folder>.txt.

.EXAMPLE
./decrypt-secrets.ps1

.EXAMPLE
./decrypt-secrets.ps1 -IdentityPath D:\keys\empty.txt
#>
[CmdletBinding()]
param(
    [string]$IdentityPath
)

$ErrorActionPreference = 'Stop'

$RepoRoot = $PSScriptRoot
$EncryptedSuffix = '.encrypted'

foreach ($tool in @('age', 'rg')) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "'$tool' was not found on PATH. Install age (https://github.com/FiloSottile/age) and ripgrep first."
    }
}

if (-not $IdentityPath) {
    $repoFolderName = Split-Path -Leaf $RepoRoot
    $IdentityPath = Join-Path (Join-Path $env:APPDATA 'age\keys') ($repoFolderName + '.txt')
}
$IdentityPath = [System.IO.Path]::GetFullPath($IdentityPath)

if (-not (Test-Path -LiteralPath $IdentityPath)) {
    throw "No age identity at '$IdentityPath'. Run ./init-age-recipient.ps1 first, or pass -IdentityPath."
}

function Get-MatchingFiles {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string]$Pattern
    )

    Push-Location -LiteralPath $Root
    try {
        $found = & rg --files --hidden --no-ignore --glob $Pattern
        $exitCode = $LASTEXITCODE
    }
    finally {
        Pop-Location
    }

    if ($exitCode -gt 1) {
        throw "ripgrep failed with exit code $exitCode while searching for '$Pattern'."
    }
    if ($exitCode -eq 1 -or -not $found) {
        return @()
    }

    return @($found | Where-Object { $_ -notmatch '(^|[\\/])\.git[\\/]' })
}

$relativePaths = Get-MatchingFiles -Root $RepoRoot -Pattern ('*.secret' + $EncryptedSuffix)
if ($relativePaths.Count -eq 0) {
    Write-Host "No '*$EncryptedSuffix' files found under $RepoRoot - nothing to decrypt."
    return
}

$decrypted = @()
$failed = @()

foreach ($relativePath in $relativePaths) {
    $source = Join-Path $RepoRoot $relativePath
    if (-not $source.EndsWith($EncryptedSuffix, [System.StringComparison]::OrdinalIgnoreCase)) {
        continue
    }

    $target = $source.Substring(0, $source.Length - $EncryptedSuffix.Length)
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
        Write-Host "decrypted  $relativePath -> $([System.IO.Path]::GetFileName($target))"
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
    exit 1
}

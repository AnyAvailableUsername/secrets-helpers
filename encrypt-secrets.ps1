<#
.SYNOPSIS
Encrypts every '*.secret' file in the repository to '<file>.encrypted' for all recipients.

.DESCRIPTION
Discovers plaintext with ripgrep (including git-ignored files, excluding .git), encrypts
each file with age for every public key in recipients.txt, and only then replaces the
existing '.secret.encrypted' file. Plaintext files are kept. Run this again after adding
a recipient so the ciphertext also covers the new key; always use local plaintext, i.e.
run ./decrypt-secrets.ps1 first if your plaintext may be stale.

.EXAMPLE
./encrypt-secrets.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$RepoRoot = $PSScriptRoot
$RecipientsFile = Join-Path $RepoRoot 'recipients.txt'
$EncryptedSuffix = '.encrypted'

foreach ($tool in @('age', 'rg')) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "'$tool' was not found on PATH. Install age (https://github.com/FiloSottile/age) and ripgrep first."
    }
}

if (-not (Test-Path -LiteralPath $RecipientsFile)) {
    throw "recipients.txt not found at '$RecipientsFile'. Run ./init-age-recipient.ps1 first."
}

$recipients = @(
    Get-Content -LiteralPath $RecipientsFile -Encoding UTF8 |
        ForEach-Object { $_.Trim() } |
        Where-Object { $_ -and -not $_.StartsWith('#') }
)
if ($recipients.Count -eq 0) {
    throw "No recipients found in '$RecipientsFile'. Run ./init-age-recipient.ps1 first."
}
$invalid = @($recipients | Where-Object { $_ -notmatch '^age1[0-9a-z]+$' })
if ($invalid.Count -gt 0) {
    throw "Invalid recipient line(s) in recipients.txt: $($invalid -join ', ')"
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

$relativePaths = Get-MatchingFiles -Root $RepoRoot -Pattern '*.secret'
if ($relativePaths.Count -eq 0) {
    Write-Host "No '*.secret' files found under $RepoRoot - nothing to encrypt."
    return
}

$ageRecipientArgs = @()
foreach ($recipient in $recipients) {
    $ageRecipientArgs += @('-r', $recipient)
}

$encrypted = @()
$failed = @()

foreach ($relativePath in $relativePaths) {
    $source = Join-Path $RepoRoot $relativePath
    $target = $source + $EncryptedSuffix
    $directory = Split-Path -Parent $source
    $temp = Join-Path $directory ('.' + [System.IO.Path]::GetRandomFileName())

    try {
        $ageArgs = $ageRecipientArgs + @('--output', $temp, '--', $source)
        & age @ageArgs
        if ($LASTEXITCODE -ne 0) {
            throw "age exited with code $LASTEXITCODE"
        }
        if (-not (Test-Path -LiteralPath $temp) -or (Get-Item -LiteralPath $temp).Length -eq 0) {
            throw 'age produced no output'
        }

        Move-Item -LiteralPath $temp -Destination $target -Force
        $encrypted += $target
        Write-Host "encrypted  $relativePath -> $relativePath$EncryptedSuffix"
    }
    catch {
        if (Test-Path -LiteralPath $temp) {
            Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
        }
        $failed += "$relativePath ($($_.Exception.Message))"
    }
}

Write-Host ''
Write-Host "Encrypted $($encrypted.Count) file(s) for $($recipients.Count) recipient(s)."
if ($failed.Count -gt 0) {
    Write-Host "FAILED $($failed.Count) file(s):" -ForegroundColor Red
    $failed | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
    exit 1
}

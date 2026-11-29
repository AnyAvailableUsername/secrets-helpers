<#
.SYNOPSIS
Encrypts every file marked '.secret' or '.env' in the repository for all recipients.

.DESCRIPTION
Resolves the nearest Git repository root from the current directory (or uses -RepoRoot).
Discovers marked files recursively with ripgrep, including hidden and git-ignored files
while excluding .git. The '.encrypted' marker is inserted immediately after '.secret' or
'.env':

    table.secret.xlsx  -> table.secret.encrypted.xlsx
    foo.secret         -> foo.secret.encrypted
    archive.secret.tar.gz -> archive.secret.encrypted.tar.gz
    .env               -> .env.encrypted
    .env.local         -> .env.encrypted.local

Files that already have '.encrypted' immediately after either marker are ciphertext and
are never treated as plaintext.

Each file is encrypted with age for every public key in .confidants. Output is written
to a temporary file and replaces the existing ciphertext only after age succeeds, so a
failed run never leaves truncated ciphertext. Plaintext files are kept. Re-run this after
adding a recipient, using current plaintext (run 'secrets decrypt' first if unsure).

.PARAMETER RepoRoot
Optional repository root. Defaults to the nearest directory containing .git, walking
upward from the current directory.

.EXAMPLE
secrets encrypt

.EXAMPLE
./Encrypt-Secrets.ps1
#>
[CmdletBinding()]
param(
    [string]$RepoRoot
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Secrets-Common.ps1')

Assert-SecretsTools -Tool @('age', 'rg')

$RepoRoot = Resolve-SecretsRepoRoot -RepoRoot $RepoRoot
$RecipientsFile = Get-SecretsConfidantsPath -RepoRoot $RepoRoot

if (-not (Test-Path -LiteralPath $RecipientsFile)) {
    throw ".confidants not found at '$RecipientsFile'. Run 'secrets init' first."
}

$recipients = @(Get-SecretsRecipients -RecipientsFile $RecipientsFile)
if ($recipients.Count -eq 0) {
    throw "No recipients found in '$RecipientsFile'. Run 'secrets init' first."
}
$invalid = @($recipients | Where-Object { $_ -notmatch '^age1[0-9a-z]+$' })
if ($invalid.Count -gt 0) {
    throw "Invalid recipient line(s) in .confidants: $($invalid -join ', ')"
}

$relativePaths = @(
    Get-SecretsMatchingFiles -Root $RepoRoot -Pattern @('*.secret', '*.secret.*', '*.env', '*.env.*') |
        Where-Object { -not (Test-SecretsEncryptedPath -Path (Join-Path $RepoRoot $_)) }
)
if ($relativePaths.Count -eq 0) {
    Write-Host "No files marked '$($script:SecretsMarkers -join "' or '")' found under $RepoRoot - nothing to encrypt."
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
    $target = ConvertTo-SecretsEncryptedPath -Path $source
    $relativeTarget = Get-SecretsRelativeTargetPath -RelativeSource $relativePath -TargetName (Split-Path -Leaf $target)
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
        Write-Host "encrypted  $relativePath -> $relativeTarget"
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
    throw "Failed to encrypt $($failed.Count) file(s)."
}

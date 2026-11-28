<#
.SYNOPSIS
Creates a local age identity (never committed) and registers its public key in recipients.txt.

.DESCRIPTION
Generates a new age key pair with age-keygen, stores the private identity outside the
repository (default: %APPDATA%\age\keys\<repo-folder>.txt) and appends the matching
public age1... key to recipients.txt. An existing identity file is never overwritten,
and an already-listed public key is not added twice.

Share the printed public key with an existing member; they add it to recipients.txt
(if you cannot edit it yourself), commit, and re-run ./encrypt-secrets.ps1 so the
ciphertext also covers your key.

.PARAMETER IdentityPath
Optional identity file location. Defaults to %APPDATA%\age\keys\<repo-folder>.txt.

.EXAMPLE
./init-age-recipient.ps1

.EXAMPLE
./init-age-recipient.ps1 -IdentityPath D:\keys\empty.txt
#>
[CmdletBinding()]
param(
    [string]$IdentityPath
)

$ErrorActionPreference = 'Stop'

$RepoRoot = $PSScriptRoot
$RecipientsFile = Join-Path $RepoRoot 'recipients.txt'

foreach ($tool in @('age-keygen')) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "'$tool' was not found on PATH. Install age (https://github.com/FiloSottile/age) first."
    }
}

if (-not $IdentityPath) {
    $repoFolderName = Split-Path -Leaf $RepoRoot
    $IdentityPath = Join-Path (Join-Path $env:APPDATA 'age\keys') ($repoFolderName + '.txt')
}
$IdentityPath = [System.IO.Path]::GetFullPath($IdentityPath)

$repoFull = [System.IO.Path]::GetFullPath($RepoRoot).TrimEnd('\', '/')
$repoPrefix = $repoFull + [System.IO.Path]::DirectorySeparatorChar
if ($IdentityPath.StartsWith($repoPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing to store the private identity inside the repository: '$IdentityPath'. Use -IdentityPath with a location outside '$RepoRoot'."
}

$identityDir = Split-Path -Parent $IdentityPath
if ($identityDir -and -not (Test-Path -LiteralPath $identityDir)) {
    New-Item -ItemType Directory -Path $identityDir -Force | Out-Null
}

if (Test-Path -LiteralPath $IdentityPath) {
    Write-Host "Existing identity found at $IdentityPath - left untouched."
}
else {
    & age-keygen -o $IdentityPath
    if ($LASTEXITCODE -ne 0) {
        throw "age-keygen failed with exit code $LASTEXITCODE."
    }
    Write-Host "New age identity written to $IdentityPath"
}

$keyOutput = & age-keygen -y $IdentityPath
if ($LASTEXITCODE -ne 0) {
    throw "Could not read the public key from '$IdentityPath' (age-keygen exit code $LASTEXITCODE)."
}

$publicKey = @($keyOutput | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^age1[0-9a-z]+$' }) | Select-Object -First 1
if (-not $publicKey) {
    throw "age-keygen did not return a public key for '$IdentityPath'."
}

$knownRecipients = @()
if (Test-Path -LiteralPath $RecipientsFile) {
    $knownRecipients = @(
        Get-Content -LiteralPath $RecipientsFile -Encoding UTF8 |
            ForEach-Object { $_.Trim() } |
            Where-Object { $_ -and -not $_.StartsWith('#') }
    )
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

if ($knownRecipients -contains $publicKey) {
    Write-Host "Public key $publicKey is already listed in recipients.txt - not added again."
}
else {
    $prefix = ''
    if (Test-Path -LiteralPath $RecipientsFile) {
        $existingText = [System.IO.File]::ReadAllText($RecipientsFile)
        if ($existingText.Length -gt 0 -and -not $existingText.EndsWith("`n")) {
            $prefix = [Environment]::NewLine
        }
    }
    [System.IO.File]::AppendAllText($RecipientsFile, $prefix + $publicKey + [Environment]::NewLine, $utf8NoBom)
    Write-Host "Added public key $publicKey to recipients.txt"
}

Write-Host ''
Write-Host "Your public key: $publicKey"
Write-Host "Share it with an existing member: they commit it to recipients.txt and run ./encrypt-secrets.ps1"
Write-Host "from a checkout that has the current plaintext, so new ciphertext covers your key too."

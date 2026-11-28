<#
.SYNOPSIS
Creates the user's shared age identity if needed and registers its public key in the
current repository's .confidants.

.DESCRIPTION
Resolves the nearest Git repository root from the current directory (or uses -RepoRoot),
then ensures the per-user identity at %APPDATA%\age\keys\identity.txt exists. The private
identity is shared by all repositories and is never stored in a repository. Its public
age1... key is added to .confidants in the repository, creating the file if needed and
skipping keys that are already listed.

The private key is not printed. Share only the printed public key with other repository
members; they add it to .confidants and re-encrypt.

.PARAMETER RepoRoot
Optional repository root. Defaults to the nearest directory containing .git, walking
upward from the current directory.

.EXAMPLE
secrets init

.EXAMPLE
./Init-Confidant.ps1
#>
[CmdletBinding()]
param(
    [string]$RepoRoot
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Secrets-Common.ps1')

Assert-SecretsTools -Tool @('age-keygen')

$RepoRoot = Resolve-SecretsRepoRoot -RepoRoot $RepoRoot
$RecipientsFile = Get-SecretsConfidantsPath -RepoRoot $RepoRoot
$IdentityPath = Get-SecretsIdentityPath

$repoPrefix = $RepoRoot.TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
if ($IdentityPath.StartsWith($repoPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing to use a private identity inside the repository: '$IdentityPath'."
}

$identityDir = Split-Path -Parent $IdentityPath
if (-not (Test-Path -LiteralPath $identityDir)) {
    New-Item -ItemType Directory -Path $identityDir -Force | Out-Null
}

if (Test-Path -LiteralPath $IdentityPath) {
    Write-Host 'Using existing user identity.'
}
else {
    $null = & age-keygen -o $IdentityPath
    if ($LASTEXITCODE -ne 0) {
        throw "age-keygen failed with exit code $LASTEXITCODE."
    }
    Write-Host 'Created user identity.'
}

$keyOutput = & age-keygen -y $IdentityPath
if ($LASTEXITCODE -ne 0) {
    throw "Could not read the public key from '$IdentityPath' (age-keygen exit code $LASTEXITCODE)."
}

$publicKey = @($keyOutput | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^age1[0-9a-z]+$' }) | Select-Object -First 1
if (-not $publicKey) {
    throw "age-keygen did not return a public key for '$IdentityPath'."
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$knownRecipients = @(Get-SecretsRecipients -RecipientsFile $RecipientsFile)

if ($knownRecipients -contains $publicKey) {
    Write-Host 'Public key is already registered.'
}
elseif (-not (Test-Path -LiteralPath $RecipientsFile)) {
    $header = '# age recipients for this repository. Public keys only; never add private keys.' + [Environment]::NewLine
    [System.IO.File]::WriteAllText($RecipientsFile, $header + $publicKey + [Environment]::NewLine, $utf8NoBom)
    Write-Host 'Created .confidants and registered public key.'
}
else {
    $existingText = [System.IO.File]::ReadAllText($RecipientsFile)
    $prefix = ''
    if ($existingText.Length -gt 0 -and -not $existingText.EndsWith("`n")) {
        $prefix = [Environment]::NewLine
    }
    [System.IO.File]::AppendAllText($RecipientsFile, $prefix + $publicKey + [Environment]::NewLine, $utf8NoBom)
    Write-Host 'Registered public key in .confidants.'
}

Write-Host ''
Write-Host "Public key: $publicKey"
Write-Host "Run 'secrets encrypt' in a checkout with the current plaintext to update ciphertext for this key."

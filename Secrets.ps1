<#
.SYNOPSIS
Runs a secrets helper against the nearest Git repository root.

.DESCRIPTION
Entry point for the installed 'secrets' command. Dispatches to init, encrypt, or decrypt.
All commands resolve the nearest directory containing a .git directory or file, walking
upward from the current directory, so they work from any subdirectory of a repository.

Run 'secrets init' once per repository (creates the shared user identity if absent and
adds its public key to .confidants). Then use 'secrets encrypt' after editing local
plaintext and 'secrets decrypt' after pulling new ciphertext.

.PARAMETER Command
init, encrypt, or decrypt.

.PARAMETER RepoRoot
Optional repository root. Defaults to the nearest directory containing .git.

.EXAMPLE
secrets init

.EXAMPLE
secrets encrypt

.EXAMPLE
secrets decrypt
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('init', 'encrypt', 'decrypt')]
    [string]$Command,

    [string]$RepoRoot
)

$ErrorActionPreference = 'Stop'

if (-not $Command) {
    Write-Host 'Usage: secrets init|encrypt|decrypt [-RepoRoot <path>]'
    return
}

$scriptName = switch ($Command) {
    'init' { 'Init-Confidant.ps1' }
    'encrypt' { 'Encrypt-Secrets.ps1' }
    'decrypt' { 'Decrypt-Secrets.ps1' }
}

$scriptPath = Join-Path $PSScriptRoot $scriptName
if (-not (Test-Path -LiteralPath $scriptPath)) {
    throw "Secrets helper '$scriptName' not found next to '$PSScriptRoot'. Re-run Install-SecretsHelpers.ps1."
}

if ($RepoRoot) {
    & $scriptPath -RepoRoot $RepoRoot
}
else {
    & $scriptPath
}

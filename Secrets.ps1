<#
.SYNOPSIS
Runs a secrets helper against the nearest Git repository root.

.DESCRIPTION
Entry point for the installed 'secrets' command. Dispatches to init, encrypt, or decrypt,
or displays help.
All commands resolve the nearest directory containing a .git directory or file, walking
upward from the current directory, so they work from any subdirectory of a repository.

Run 'secrets init' once per repository (creates the shared user identity if absent and
adds its public key to .confidants). Then use 'secrets encrypt' after editing local
plaintext and 'secrets decrypt' after pulling new ciphertext.

.PARAMETER Command
init, encrypt, decrypt, or help. If omitted, help is displayed.

.PARAMETER RepoRoot
Optional repository root. Defaults to the nearest directory containing .git.

.EXAMPLE
secrets init

.EXAMPLE
secrets encrypt

.EXAMPLE
secrets decrypt

.EXAMPLE
secrets help
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('init', 'encrypt', 'decrypt', 'help')]
    [string]$Command,

    [string]$RepoRoot
)

$ErrorActionPreference = 'Stop'

if (-not $Command -or $Command -eq 'help') {
    Write-Host @'
Usage: secrets <command> [-RepoRoot <path>]

Commands:
  init     Create the user age identity if needed and register its public key in .confidants.
  encrypt  Encrypt .secret and .env files for all keys in .confidants; plaintext is kept.
  decrypt  Decrypt encrypted files using your identity; existing plaintext is overwritten.
  help     Show this help.

Run commands from anywhere inside a Git repository. The nearest repository root is used
automatically; specify -RepoRoot to select a root explicitly.

Run 'secrets init' once per repository and machine. Encrypt local edits before decrypting.
'@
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

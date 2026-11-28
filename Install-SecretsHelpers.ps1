<#
.SYNOPSIS
Installs the secrets helpers and adds the 'secrets' command to the PowerShell profile.

.DESCRIPTION
Copies the helper scripts to %LOCALAPPDATA%\secrets-helpers and adds (or updates) a
'secrets' function in this PowerShell edition's CurrentUserAllHosts profile. The function
is fenced with markers, so re-running the installer updates the same block instead of
adding duplicates.

The command and its helpers resolve the nearest Git repository root from the current
directory, so 'secrets init|encrypt|decrypt' work from any directory inside a repository.
The private age identity is not created here; run 'secrets init' inside a repository.

This installer warns if age, age-keygen, or rg are missing but does not install them.

.EXAMPLE
./Install-SecretsHelpers.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Secrets-Common.ps1')

$SourceDir = $PSScriptRoot
$InstallDir = Join-Path $env:LOCALAPPDATA 'secrets-helpers'
$HelperFiles = @(
    'Secrets.ps1'
    'Secrets-Common.ps1'
    'Init-Confidant.ps1'
    'Encrypt-Secrets.ps1'
    'Decrypt-Secrets.ps1'
)

if (-not (Test-Path -LiteralPath $InstallDir)) {
    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
}

foreach ($fileName in $HelperFiles) {
    $source = Join-Path $SourceDir $fileName
    $destination = Join-Path $InstallDir $fileName
    if (-not (Test-Path -LiteralPath $source)) {
        throw "Required helper '$fileName' not found in '$SourceDir'."
    }
    if (-not [string]::Equals($source, $destination, [System.StringComparison]::OrdinalIgnoreCase)) {
        Copy-Item -LiteralPath $source -Destination $destination -Force
    }
}

$ProfilePath = $PROFILE.CurrentUserAllHosts
if (-not $ProfilePath) {
    throw 'Could not determine $PROFILE.CurrentUserAllHosts for this PowerShell edition.'
}
$profileDirectory = Split-Path -Parent $ProfilePath
if (-not (Test-Path -LiteralPath $profileDirectory)) {
    New-Item -ItemType Directory -Path $profileDirectory -Force | Out-Null
}

$startMarker = '# >>> secrets-helpers >>>'
$endMarker = '# <<< secrets-helpers <<<'
$block = @(
    $startMarker
    'function secrets {'
    '    & (Join-Path $env:LOCALAPPDATA ''secrets-helpers\Secrets.ps1'') @args'
    '}'
    $endMarker
) -join [Environment]::NewLine

$existingText = ''
if (Test-Path -LiteralPath $ProfilePath) {
    $existingText = [System.IO.File]::ReadAllText($ProfilePath)
}

$blockPattern = '(?s)' + [regex]::Escape($startMarker) + '.*?' + [regex]::Escape($endMarker)
$existingBlock = [regex]::Match($existingText, $blockPattern)

if ($existingBlock.Success) {
    $newText = $existingText.Substring(0, $existingBlock.Index) + $block +
        $existingText.Substring($existingBlock.Index + $existingBlock.Length)
}
elseif ($existingText.Contains($startMarker) -or $existingText.Contains($endMarker)) {
    throw "Profile '$ProfilePath' contains only one secrets-helpers marker. Remove or fix the partial block, then re-run the installer."
}
else {
    $prefix = ''
    if ($existingText.Length -gt 0 -and -not $existingText.EndsWith("`n")) {
        $prefix = [Environment]::NewLine
    }
    $newText = $existingText + $prefix + $block + [Environment]::NewLine
}

Set-Content -LiteralPath $ProfilePath -Value $newText -Encoding UTF8 -NoNewline

$missingTools = @(Get-SecretsMissingTools -Tool @('age', 'age-keygen', 'rg'))
if ($missingTools.Count -gt 0) {
    Write-Warning "Missing required tool(s): $($missingTools -join ', '). Install age (https://github.com/FiloSottile/age) and ripgrep, then start a new PowerShell session."
}

Write-Host "Installed secrets helpers to $InstallDir"
Write-Host "Added or updated the 'secrets' function in $ProfilePath"
Write-Host 'Restart PowerShell, or run: . $PROFILE.CurrentUserAllHosts'
Write-Host "Then run 'secrets init' inside a Git repository."

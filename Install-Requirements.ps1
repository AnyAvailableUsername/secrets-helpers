<#
.SYNOPSIS
Installs the external requirements for secrets-helpers using winget.

.DESCRIPTION
Installs age (which provides age and age-keygen) and ripgrep (rg) only when
their commands are missing. Run this script before Install-SecretsHelpers.ps1.

.EXAMPLE
./Install-Requirements.ps1
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param()

$ErrorActionPreference = 'Stop'

$missingAge = -not (Get-Command 'age' -ErrorAction SilentlyContinue) -or
    -not (Get-Command 'age-keygen' -ErrorAction SilentlyContinue)
$missingRipgrep = -not (Get-Command 'rg' -ErrorAction SilentlyContinue)

if (-not $missingAge -and -not $missingRipgrep) {
    Write-Host 'All secrets-helpers requirements are already available.'
    return
}

$winget = Get-Command 'winget' -ErrorAction SilentlyContinue
if (-not $winget) {
    throw 'winget is required to install missing requirements. Install age and ripgrep manually, or install winget and try again.'
}

$packages = @()
if ($missingAge) {
    $packages += [pscustomobject]@{
        Name = 'age'
        Id = 'FiloSottile.age'
    }
}
if ($missingRipgrep) {
    $packages += [pscustomobject]@{
        Name = 'ripgrep'
        Id = 'BurntSushi.ripgrep.MSVC'
    }
}

foreach ($package in $packages) {
    $arguments = @(
        'install'
        '--id', $package.Id
        '--exact'
        '--source', 'winget'
        '--accept-source-agreements'
        '--accept-package-agreements'
    )

    if ($PSCmdlet.ShouldProcess($package.Name, 'Install with winget')) {
        & $winget.Source @arguments
        if ($LASTEXITCODE -ne 0) {
            throw "winget failed to install $($package.Name) (exit code $LASTEXITCODE)."
        }
    }
}

Write-Host 'Requirement installation finished. Restart PowerShell so PATH changes take effect, then run Install-SecretsHelpers.ps1.'

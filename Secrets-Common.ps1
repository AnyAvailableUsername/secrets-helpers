<#
.SYNOPSIS
Shared helpers for the secrets scripts. Dot-source this file; do not run it directly.

.DESCRIPTION
Provides Git root resolution, the repository '.confidants' path, external tool checks,
the shared user identity path, ripgrep-based discovery, recipient parsing, and the
'.secret' and '.env' / encrypted filename mappings.
#>

$script:SecretsMarkers = @('.secret', '.env')
$script:SecretsEncryptedMarker = '.encrypted'

function Resolve-SecretsFullPath {
    param(
        [Parameter(Mandatory = $true)][string]$Path
    )

    $full = [System.IO.Path]::GetFullPath($Path)
    $root = [System.IO.Path]::GetPathRoot($full)
    if ($full -eq $root) {
        return $full
    }
    return $full.TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
}

function Resolve-SecretsRepoRoot {
    param(
        [string]$RepoRoot,
        [string]$StartPath
    )

    if ($RepoRoot) {
        $resolved = Resolve-SecretsFullPath -Path $RepoRoot
        if (-not (Test-Path -LiteralPath $resolved -PathType Container)) {
            throw "Repository root '$resolved' does not exist or is not a directory."
        }
        return $resolved
    }

    if (-not $StartPath) {
        $StartPath = (Get-Location).Path
    }
    $current = Resolve-SecretsFullPath -Path $StartPath

    while ($true) {
        if (Test-Path -LiteralPath (Join-Path $current '.git')) {
            return $current
        }
        $parent = Split-Path -Parent $current
        if (-not $parent -or $parent -eq $current) {
            break
        }
        $current = Resolve-SecretsFullPath -Path $parent
    }

    throw "No Git repository found at or above '$StartPath'. Run the command inside a Git working tree."
}

function Get-SecretsConfidantsPath {
    param(
        [Parameter(Mandatory = $true)][string]$RepoRoot
    )

    return Join-Path $RepoRoot '.confidants'
}

function Get-SecretsIdentityPath {
    return [System.IO.Path]::GetFullPath(
        [System.IO.Path]::Combine($env:APPDATA, 'age\keys\identity.txt'))
}

function Get-SecretsMissingTools {
    param(
        [Parameter(Mandatory = $true)][string[]]$Tool
    )

    return @(
        $Tool | Where-Object { -not (Get-Command $_ -ErrorAction SilentlyContinue) }
    )
}

function Assert-SecretsTools {
    param(
        [Parameter(Mandatory = $true)][string[]]$Tool
    )

    $missing = @(Get-SecretsMissingTools -Tool $Tool)
    if ($missing.Count -gt 0) {
        throw "Missing required tool(s): $($missing -join ', '). Install them and ensure they are on PATH."
    }
}

function Get-SecretsRecipients {
    param(
        [Parameter(Mandatory = $true)][string]$RecipientsFile
    )

    if (-not (Test-Path -LiteralPath $RecipientsFile)) {
        return @()
    }

    return @(
        Get-Content -LiteralPath $RecipientsFile -Encoding UTF8 |
            ForEach-Object { $_.Trim() } |
            Where-Object { $_ -and -not $_.StartsWith('#') }
    )
}

function Get-SecretsMatchingFiles {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string[]]$Pattern
    )

    Push-Location -LiteralPath $Root
    try {
        $rgArguments = @('--files', '--hidden', '--no-ignore')
        foreach ($glob in $Pattern) {
            $rgArguments += @('--glob', $glob)
        }
        $found = & rg @rgArguments
        $exitCode = $LASTEXITCODE
    }
    finally {
        Pop-Location
    }

    if ($exitCode -gt 1) {
        throw "ripgrep failed with exit code $exitCode while searching for $($Pattern -join ', ')."
    }
    if ($exitCode -eq 1 -or -not $found) {
        return @()
    }

    return @(
        $found |
            Where-Object { $_ -notmatch '(^|[\\/])\.git[\\/]' } |
            Select-Object -Unique
    )
}

function Get-SecretsMarkerMatch {
    param(
        [Parameter(Mandatory = $true)][string]$Name
    )

    $match = $null
    foreach ($marker in $script:SecretsMarkers) {
        $index = $Name.LastIndexOf($marker, [System.StringComparison]::OrdinalIgnoreCase)
        if ($index -ge 0 -and ($null -eq $match -or $index -gt $match.Index)) {
            $match = [pscustomobject]@{
                Index = $index
                Marker = $marker
            }
        }
    }
    return $match
}

function Test-SecretsEncryptedPath {
    param(
        [Parameter(Mandatory = $true)][string]$Path
    )

    $name = Split-Path -Leaf $Path
    $markerMatch = Get-SecretsMarkerMatch -Name $name
    if ($null -eq $markerMatch) {
        return $false
    }

    $tail = $name.Substring($markerMatch.Index + $markerMatch.Marker.Length)
    if (-not $tail.StartsWith($script:SecretsEncryptedMarker, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $false
    }

    $remainingTail = $tail.Substring($script:SecretsEncryptedMarker.Length)
    return -not $remainingTail -or $remainingTail.StartsWith('.')
}

function ConvertTo-SecretsEncryptedPath {
    param(
        [Parameter(Mandatory = $true)][string]$Path
    )

    $directory = Split-Path -Parent $Path
    $name = Split-Path -Leaf $Path
    $markerMatch = Get-SecretsMarkerMatch -Name $name
    if ($null -eq $markerMatch) {
        throw "Not a secrets file (missing a '$($script:SecretsMarkers -join "' or '")' marker): '$Path'."
    }

    if (Test-SecretsEncryptedPath -Path $Path) {
        return $Path
    }

    $tail = $name.Substring($markerMatch.Index + $markerMatch.Marker.Length)
    $newName = $name.Substring(0, $markerMatch.Index + $markerMatch.Marker.Length) +
        $script:SecretsEncryptedMarker + $tail
    return [System.IO.Path]::Combine($directory, $newName)
}

function ConvertTo-SecretsPlaintextPath {
    param(
        [Parameter(Mandatory = $true)][string]$Path
    )

    $directory = Split-Path -Parent $Path
    $name = Split-Path -Leaf $Path
    $markerMatch = Get-SecretsMarkerMatch -Name $name
    if ($null -eq $markerMatch) {
        throw "Not a secrets ciphertext (missing a '$($script:SecretsMarkers -join "' or '")' marker): '$Path'."
    }

    if (-not (Test-SecretsEncryptedPath -Path $Path)) {
        throw "Not a secrets ciphertext (missing '$($script:SecretsEncryptedMarker)' marker): '$Path'."
    }

    $tail = $name.Substring($markerMatch.Index + $markerMatch.Marker.Length)
    $newName = $name.Substring(0, $markerMatch.Index + $markerMatch.Marker.Length) +
        $tail.Substring($script:SecretsEncryptedMarker.Length)
    return [System.IO.Path]::Combine($directory, $newName)
}

function Get-SecretsRelativeTargetPath {
    param(
        [Parameter(Mandatory = $true)][string]$RelativeSource,
        [Parameter(Mandatory = $true)][string]$TargetName
    )

    $directory = Split-Path -Parent $RelativeSource
    if (-not $directory) {
        return $TargetName
    }
    return [System.IO.Path]::Combine($directory, $TargetName)
}

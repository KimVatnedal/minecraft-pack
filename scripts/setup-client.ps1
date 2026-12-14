<#
.SYNOPSIS
Downloads and verifies pinned packwiz installer jars for a Minecraft client instance,
runs an initial client mod sync, and prints the exact Pre-launch hook commands.

.DESCRIPTION
Prepares a Modrinth App or Prism Launcher Fabric instance on Windows to sync client
mods from the minecraft-pack repository before every launch. Both installer jars are
verified against pinned SHA-256 checksums before being placed into the instance folder.

.PARAMETER InstanceDir
Path to the Minecraft instance directory.
Typical Modrinth App path: %APPDATA%\ModrinthApp\profiles\<name>

.PARAMETER PackUrl
URL to pack.toml (must start with https:// or http://).
Default: https://raw.githubusercontent.com/KimVatnedal/minecraft-pack/main/pack.toml

.PARAMETER JavaPath
Optional explicit path to java.exe. When omitted, checks Modrinth App's bundled
Java 21 installation first, then falls back to java on PATH.

.PARAMETER SkipSync
Install/verify jars and print Pre-launch commands without running the initial sync.

.EXAMPLE
.\scripts\setup-client.ps1 -InstanceDir "$env:APPDATA\ModrinthApp\profiles\Family Fabric"
#>
[CmdletBinding()]
param(
    [Parameter(
        Mandatory = $true,
        HelpMessage = 'Path to the Minecraft instance folder, e.g. %APPDATA%\ModrinthApp\profiles\<name>'
    )]
    [ValidateNotNullOrEmpty()]
    [string]$InstanceDir,

    [Parameter(Mandatory = $false)]
    [ValidateNotNullOrEmpty()]
    [string]$PackUrl = 'https://raw.githubusercontent.com/KimVatnedal/minecraft-pack/main/pack.toml',

    [Parameter(Mandatory = $false)]
    [string]$JavaPath,

    [Parameter(Mandatory = $false)]
    [switch]$SkipSync
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ($PSVersionTable.PSVersion.Major -lt 6) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
}

$BootstrapJar = 'packwiz-installer-bootstrap.jar'
$BootstrapUrl = 'https://github.com/packwiz/packwiz-installer-bootstrap/releases/download/v0.0.3/packwiz-installer-bootstrap.jar'
$BootstrapSha256 = 'a8fbb24dc604278e97f4688e82d3d91a318b98efc08d5dbfcbcbcab6443d116c'

$InstallerJar = 'packwiz-installer.jar'
$InstallerUrl = 'https://github.com/packwiz/packwiz-installer/releases/download/v0.5.14/packwiz-installer.jar'
$InstallerSha256 = 'c9f646908d340d84773948a9a7d98bc1dae250d35e1016dc6e2b8459760b5598'

if ($PackUrl -notmatch '^https?://[^/\s?#]+') {
    throw "PackUrl must be an https:// or http:// URL with a hostname (got: $PackUrl)"
}
if ($PackUrl -match '\s') {
    throw 'PackUrl must not contain whitespace.'
}

if (-not (Test-Path -LiteralPath $InstanceDir -PathType Container)) {
    throw "Instance directory does not exist: $InstanceDir`nTypical Modrinth App path: %APPDATA%\ModrinthApp\profiles\<name>"
}
$ResolvedInstanceDir = (Resolve-Path -LiteralPath $InstanceDir).Path

function Install-VerifiedJar {
    param(
        [Parameter(Mandatory = $true)][string]$JarName,
        [Parameter(Mandatory = $true)][string]$Url,
        [Parameter(Mandatory = $true)][string]$ExpectedSha256
    )

    $target = Join-Path $ResolvedInstanceDir $JarName
    if (Test-Path -LiteralPath $target -PathType Leaf) {
        $existingHash = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
        if ($existingHash -ieq $ExpectedSha256) {
            Write-Host "[setup-client] verified existing $JarName (SHA-256 matches)"
            return
        }
        Write-Host "[setup-client] existing $JarName hash differs ($existingHash); re-downloading pinned version"
    }

    $tmp = Join-Path $ResolvedInstanceDir (".$JarName.tmp." + [Guid]::NewGuid().ToString('N'))
    try {
        Write-Host "[setup-client] downloading $JarName..."
        $iwrParams = @{
            Uri     = $Url
            OutFile = $tmp
        }
        if ($PSVersionTable.PSVersion.Major -lt 6) {
            $iwrParams['UseBasicParsing'] = $true
        }
        Invoke-WebRequest @iwrParams

        $actualHash = (Get-FileHash -LiteralPath $tmp -Algorithm SHA256).Hash
        if ($actualHash -ine $ExpectedSha256) {
            throw "SHA-256 mismatch for $JarName.`n  expected: $ExpectedSha256`n  actual:   $actualHash"
        }

        Move-Item -LiteralPath $tmp -Destination $target -Force
        Write-Host "[setup-client] installed verified $JarName"
    }
    catch {
        if (Test-Path -LiteralPath $tmp) {
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        }
        throw
    }
}

function Find-JavaBinary {
    if (-not [string]::IsNullOrWhiteSpace($JavaPath)) {
        if (-not (Test-Path -LiteralPath $JavaPath -PathType Leaf)) {
            throw "JavaPath does not exist: $JavaPath"
        }
        return (Resolve-Path -LiteralPath $JavaPath).Path
    }

    if (-not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
        $javaVersionsDir = Join-Path $env:APPDATA 'ModrinthApp\meta\java_versions'
        if (Test-Path -LiteralPath $javaVersionsDir -PathType Container) {
            $subdirs = @(Get-ChildItem -LiteralPath $javaVersionsDir -Directory | Sort-Object Name -Descending)
            # Prefer Java 21 first
            foreach ($dir in @($subdirs | Where-Object { $_.Name -match '21' })) {
                $cand = Join-Path $dir.FullName 'bin\java.exe'
                if (Test-Path -LiteralPath $cand -PathType Leaf) {
                    return $cand
                }
            }
            # Fall back to any other Modrinth bundled Java (newest first)
            foreach ($dir in $subdirs) {
                $cand = Join-Path $dir.FullName 'bin\java.exe'
                if (Test-Path -LiteralPath $cand -PathType Leaf) {
                    return $cand
                }
            }
        }
    }

    $javaCmd = Get-Command java -ErrorAction SilentlyContinue
    if ($null -ne $javaCmd -and -not [string]::IsNullOrWhiteSpace($javaCmd.Source)) {
        return $javaCmd.Source
    }

    throw "Could not find java.exe.`nLaunch a Minecraft 1.21+ instance once in Modrinth App so it downloads Java 21, install Java 21 on PATH, or pass -JavaPath <path-to-java.exe>."
}

function Format-ShlexArg {
    param([Parameter(Mandatory = $true)][string]$Value)

    if ($Value -match '^[A-Za-z0-9_./:@%+=,-]+$') {
        return $Value
    }
    # Escape characters special inside POSIX shlex double quotes (", \, $, `)
    $escaped = $Value -replace '([\\"$`])', '\$1'
    return '"' + $escaped + '"'
}

$ResolvedJava = Find-JavaBinary
Write-Host "[setup-client] using Java: $ResolvedJava"

Install-VerifiedJar -JarName $BootstrapJar -Url $BootstrapUrl -ExpectedSha256 $BootstrapSha256
Install-VerifiedJar -JarName $InstallerJar -Url $InstallerUrl -ExpectedSha256 $InstallerSha256

if (-not $SkipSync) {
    Write-Host "[setup-client] running initial client mod sync in $ResolvedInstanceDir..."
    Push-Location -LiteralPath $ResolvedInstanceDir
    try {
        & $ResolvedJava -jar $BootstrapJar -g --bootstrap-no-update -s client $PackUrl
        if ($LASTEXITCODE -ne 0) {
            throw "packwiz-installer-bootstrap failed with exit code $LASTEXITCODE"
        }
    }
    finally {
        Pop-Location
    }
    Write-Host '[setup-client] initial sync complete.'
}
else {
    Write-Host '[setup-client] skipping initial sync (-SkipSync).'
}

# Modrinth App parses Launch Hooks with POSIX shlex where backslashes act as
# escape characters; convert Windows path separators to forward slashes so
# CreateProcess receives the exact path safely.
$ModrinthJavaPath = $ResolvedJava -replace '\\', '/'
$QuotedModrinthJava = Format-ShlexArg -Value $ModrinthJavaPath
$QuotedPackUrl = Format-ShlexArg -Value $PackUrl

Write-Host ''
Write-Host '=== Pre-launch hook commands ==='
Write-Host ''
Write-Host 'Modrinth App (Instance Settings -> Launch Hooks -> Pre-launch):'
Write-Host "$QuotedModrinthJava -jar $BootstrapJar -g --bootstrap-no-update -s client $QuotedPackUrl"
Write-Host ''
Write-Host 'Prism Launcher (Edit Instance -> Settings -> Custom Commands -> Pre-launch command):'
Write-Host "`"`$INST_JAVA`" -jar $BootstrapJar -g --bootstrap-no-update -s client $QuotedPackUrl"

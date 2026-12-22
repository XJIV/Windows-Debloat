<#
.SYNOPSIS
    Windows Debloat HIGH - the same tool as Windows-Debloat.ps1, in a window with a living picture.

.DESCRIPTION
    Same items, same engine, same safety as the Light window:
    nothing is selected at the start, nothing changes until you press Apply,
    a restore point is made first, and every change can be undone.
    Only the window looks different: a pufferfish made of letters shows how bloated
    this Windows is. It gets slim when you clean.

    Run it from the extracted ZIP: it loads the files in the src and high folders next to it.
    For the command line (-List, -Preset, -Apply ...) use Windows-Debloat.ps1.

.PARAMETER Preview
    Look around without administrator rights. Shows made-up states, turns Apply and
    Undo off, and changes nothing on this PC.

.PARAMETER Motion
    LIVE, CALM or OFF: how the picture moves at the start. The MOTION button
    in the window changes it too.

.EXAMPLE
    .\Windows-Debloat-HIGH.ps1
    Opens the HIGH window (asks for administrator rights).

.EXAMPLE
    .\Windows-Debloat-HIGH.ps1 -Preview
    Opens the HIGH window in preview mode. Changes nothing.

.EXAMPLE
    .\Windows-Debloat-HIGH.ps1 -Motion OFF
    Opens the HIGH window with a still picture.
#>
[CmdletBinding()]
param(
    [switch]$Preview,
    [string]$Motion       # LIVE | CALM | OFF (checked below)
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Off
if ($Motion -and @('LIVE', 'CALM', 'OFF') -notcontains $Motion) {
    Write-Host "Unknown motion '$Motion'. Use LIVE, CALM or OFF." -ForegroundColor Red
    return
}
if (-not $PSCommandPath) {
    Write-Host 'Run Windows-Debloat-HIGH.ps1 from the extracted ZIP (it needs the src folder next to it).' -ForegroundColor Red
    return
}

# ---- Windows PowerShell 5.1 is required (Appx commands are unreliable in PowerShell 7) ----
function Get-DebloatHighArgs {
    $list = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($Preview) { $list += '-Preview' }
    if ($Motion) { $list += '-Motion'; $list += $Motion }
    return $list
}
if ($PSVersionTable.PSEdition -eq 'Core') {
    Start-Process powershell.exe -ArgumentList (Get-DebloatHighArgs) -Wait -NoNewWindow
    return
}

# ---- load the engine, the tweak list and both windows (the HIGH window reuses the Light helpers) ----
$srcDir = Join-Path $PSScriptRoot 'src'
$files = @('Engine.ps1', 'Tweaks.ps1', 'Gui.ps1', 'GuiHigh.ps1')
foreach ($f in $files) {
    if (-not (Test-Path (Join-Path $srcDir $f))) {
        Write-Host "Missing src\$f. Extract the whole ZIP, then run this again." -ForegroundColor Red
        return
    }
}
# The background job (Apply / Undo / status check) loads the same files from this text.
$DebloatSources = foreach ($f in $files) { Get-Content -Path (Join-Path $srcDir $f) -Raw }
foreach ($f in $files) { . (Join-Path $srcDir $f) }

# ---- administrator (not needed for -Preview, which changes nothing) ----
if (-not $Preview -and -not (Test-DebloatAdmin)) {
    Write-Host 'Windows Debloat needs administrator rights. Asking Windows for permission...' -ForegroundColor Yellow
    try { Start-Process powershell.exe -Verb RunAs -ArgumentList (Get-DebloatHighArgs) }
    catch { Write-Host 'Administrator permission was not given. Nothing was changed.' -ForegroundColor Red }
    return
}

# ---- the look and the living picture (WPF must be loaded first) ----
$highDir = Join-Path $PSScriptRoot 'high'
foreach ($f in 'Picture.ps1', 'Look.ps1') {
    if (-not (Test-Path -LiteralPath (Join-Path $highDir $f))) {
        Write-Host "Missing high\$f. Extract the whole ZIP, then run this again." -ForegroundColor Red
        return
    }
}
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
foreach ($f in 'Picture.ps1', 'Look.ps1') { . (Join-Path $highDir $f) }

Show-DebloatGuiHigh -Sources $DebloatSources -Folder $highDir -Preview:$Preview -Motion $Motion

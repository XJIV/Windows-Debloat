# Opens the HIGH window in PREVIEW mode (made-up states, Apply and Undo off),
# saves pictures of it to docs\screenshots\debloat-high-*.png, then closes it.
# Changes nothing on the PC and needs no administrator rights.
# Run:  powershell -NoProfile -ExecutionPolicy Bypass -File tests\Render-HighScreenshots.ps1
param([string]$OutDir = '')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
if (-not $OutDir) { $OutDir = Join-Path $root 'docs\screenshots' }
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }
$script:ShotDir = $OutDir

$files = @('Engine.ps1', 'Tweaks.ps1', 'Gui.ps1', 'GuiHigh.ps1')
$sources = foreach ($f in $files) { Get-Content -Path (Join-Path $root "src\$f") -Raw }
foreach ($f in $files) { . (Join-Path $root "src\$f") }

function Save-HighShot {
    param($Window, [string]$Name)
    $el = $Window.Content
    $el.UpdateLayout()
    $w = [int][Math]::Ceiling($el.ActualWidth); $h = [int][Math]::Ceiling($el.ActualHeight)
    $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap $w, $h, 96, 96, ([System.Windows.Media.PixelFormats]::Pbgra32)
    $rtb.Render($el)
    $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb))
    $path = Join-Path $script:ShotDir $Name
    $fs = [IO.File]::Create($path)
    try { $enc.Save($fs) } finally { $fs.Close() }
    Write-Host "Saved $path ($w x $h)"
}

$script:ShotStep = 0
Show-DebloatGuiHigh -Sources $sources -Preview -Motion LIVE -OnReady {
    param($win)
    $win.Width = 1280; $win.Height = 880
    $t = New-Object System.Windows.Threading.DispatcherTimer
    $t.Interval = [TimeSpan]::FromSeconds(2.5)
    $t.Add_Tick({
        $win = $script:Gui.Window
        $ui = $script:Gui.Ui
        $script:ShotStep++
        switch ($script:ShotStep) {
            1 {
                Select-DebloatGuiPreset 'Recommended'; Update-DebloatHighStats
                Show-DebloatHighDetail 'Privacy.Telemetry'
                Save-HighShot $win 'debloat-high-main.png'
            }
            2 {
                $tab = @($ui.TabBar.Children | Where-Object { $_.Tag -eq 'Windows Update' })[0]
                $tab.IsChecked = $true
                $script:Gui.Rows['Update.NoDrivers'].Check.IsChecked = $true
                Update-DebloatGuiCount; Update-DebloatHighStats
                Show-DebloatHighDetail 'Update.FullBlock'
                [void](Invoke-DebloatHighAction -Action 'Apply')    # preview: must only log
            }
            3 { Save-HighShot $win 'debloat-high-update.png' }
            4 {
                $tab = @($ui.TabBar.Children | Where-Object { $_.Tag -eq 'Gaming' })[0]
                $tab.IsChecked = $true
                Show-DebloatHighDetail 'Gaming.GameDVR'
                $win.Width = 1080; $win.Height = 700
            }
            5 { Save-HighShot $win 'debloat-high-small.png' }
            default { $this.Stop(); $win.Close() }
        }
    })
    $t.Start()
}

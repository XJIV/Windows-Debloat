# Tests the HIGH window's logic: status -> row mapping, motion states, the
# words, the boxes, preview states, and that preview mode never reaches the engine.
# Opens no window and changes nothing on the PC. Needs no administrator rights.
# Run:  powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-GuiHigh.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
foreach ($f in 'Engine.ps1', 'Tweaks.ps1', 'Gui.ps1', 'GuiHigh.ps1') { . (Join-Path $root "src\$f") }

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
. (Join-Path $root 'high\Picture.ps1')
. (Join-Path $root 'high\Look.ps1')

$fail = 0
function CheckN($msg, $cond) { Check $cond $msg }
function Check($cond, $msg) {
    if ($cond) { Write-Host "PASS  $msg" -ForegroundColor Green }
    else { $script:fail++; Write-Host "FAIL  $msg" -ForegroundColor Red }
}

$tweaks = @(Get-DebloatTweaks)
$reg = $tweaks | Where-Object { $_.Id -eq 'Privacy.Telemetry' }
$app = $tweaks | Where-Object { $_.ContainsKey('App') -and $_.App.Permanent } | Select-Object -First 1
$adv = $tweaks | Where-Object { $_.Risk -eq 'Advanced' } | Select-Object -First 1

# ---- status -> row ---------------------------------------------------------
$r = ConvertTo-DebloatHighRow -Tweak $reg -Status $null
Check ($r.Value -eq 'CHECKING...' -and $r.Tone -eq 'Off') 'no status yet shows CHECKING...'
Check ($r.Key -eq $reg.Name.ToUpper()) 'row key is the item name in capitals'
$map = @{ Applied = 'Good'; NotApplied = 'Dim'; Partial = 'Hot'; Unknown = 'Alert'; NotApplicable = 'Off' }
foreach ($state in $map.Keys) {
    $r = ConvertTo-DebloatHighRow -Tweak $reg -Status @{ Id = $reg.Id; State = $state; Text = "text $state"; Detail = '' }
    Check ($r.Tone -eq $map[$state] -and $r.Value -eq "TEXT $($state.ToUpper())") "state $state -> tone $($map[$state])"
}
Check (-not (ConvertTo-DebloatHighRow -Tweak $reg -Status @{ State = 'NotApplicable'; Text = 'x' }).Enabled) 'NotApplicable rows cannot be ticked'
Check ((ConvertTo-DebloatHighRow -Tweak $reg -Status @{ State = 'Applied'; Text = 'x' }).Enabled) 'other rows can be ticked'
$onlyRed = @($map.Values | Where-Object { $_ -eq 'Alert' }).Count
Check ($onlyRed -eq 1) 'only Unknown is shown in alert red'
Check ((ConvertTo-DebloatHighRow -Tweak $adv -Status $null).RiskTone -eq 'Alert') 'Advanced risk is red'
Check ((ConvertTo-DebloatHighRow -Tweak $reg -Status $null).RiskTone -ne 'Alert') 'Safe risk is not red'
$ra = ConvertTo-DebloatHighRow -Tweak $app -Status $null
Check ($ra.UndoAlert -and $ra.Undo -eq 'CANNOT BE REINSTALLED') 'apps Microsoft retired say they cannot be reinstalled'
Check ((ConvertTo-DebloatHighRow -Tweak $adv -Status $null).Preset -eq 'PICK BY HAND') 'items without a preset say PICK BY HAND'

# ---- motion -------------------------------------------------------------------
$m = New-DebloatHighMotion
Check ($m.Mode -eq 'LIVE' -and (Get-DebloatHighMotionLabel $m) -eq 'LIVE') 'motion starts LIVE'
$plan = Get-DebloatHighMotionPlan -Motion $m
Check ($plan.Run -and $plan.Speed -eq 1.0 -and $plan.Fps -eq 24) 'LIVE runs at full speed, 24 fps'
$null = Step-DebloatHighMotion $m
$plan = Get-DebloatHighMotionPlan -Motion $m
Check ($m.Mode -eq 'CALM' -and $plan.Run -and $plan.Speed -eq 0.5 -and $plan.Fps -eq 15) 'tap: CALM runs at half speed, 15 fps'
$null = Step-DebloatHighMotion $m
Check ($m.Mode -eq 'OFF' -and -not (Get-DebloatHighMotionPlan -Motion $m).Run) 'tap: OFF does not run'
$null = Step-DebloatHighMotion $m
Check ($m.Mode -eq 'LIVE') 'tap: back to LIVE'
Check (-not (Get-DebloatHighMotionPlan -Motion $m -Minimized $true).Run) 'minimized never runs'
$m = New-DebloatHighMotion -Reduce $true
Check ((Get-DebloatHighMotionLabel $m) -eq 'PAUSED (TAP)' -and -not (Get-DebloatHighMotionPlan -Motion $m).Run) 'Windows animations off: starts paused'
$null = Step-DebloatHighMotion $m
Check ($m.Mode -eq 'LIVE' -and (Get-DebloatHighMotionPlan -Motion $m).Run) 'one tap after a system pause is LIVE'
$m = New-DebloatHighMotion -Mode 'calm' -Reduce $true
Check ($m.Mode -eq 'CALM' -and (Get-DebloatHighMotionPlan -Motion $m).Run) 'an explicit -Motion choice wins over the system setting'
Check ((New-DebloatHighMotion -Mode 'fast').Mode -eq 'LIVE') 'unknown motion falls back to LIVE'
Check ((New-DebloatHighMotion -Software $true).Mode -eq 'CALM') 'no graphics acceleration starts CALM'
Check ((New-DebloatHighMotion -Mode 'LIVE' -Software $true).Mode -eq 'LIVE') 'explicit LIVE stays LIVE without acceleration'

# ---- words and picture ----------------------------------------------------------
Check ((Get-DebloatHighPuff 0 88) -eq 0 -and (Get-DebloatHighPuff 88 88) -eq 1 -and (Get-DebloatHighPuff 5 0) -eq 0) 'fish: slim with nothing left, round with everything left'
Check ((Get-DebloatHighPuff 60 88) -gt (Get-DebloatHighPuff 30 88)) 'fish: more bloat is rounder'
$base = @{ Left = 60; Total = 88; Picked = 0; PickedLeft = 0; Checking = 0; Blocked = $false }
function With([hashtable]$H) { $x = $base.Clone(); foreach ($k in $H.Keys) { $x[$k] = $H[$k] }; $x }
Check ((Get-DebloatHighView -Stats $base).Big -eq 'VERY BLOATED') 'words: very bloated'
Check ((Get-DebloatHighView -Stats (With @{ Left = 10 })).Big -eq 'NICE AND SLIM') 'words: slim'
Check ((Get-DebloatHighView -Stats (With @{ Left = 0 })).Big -eq 'SQUEAKY CLEAN') 'words: clean'
Check ((Get-DebloatHighView -Stats (With @{ Checking = 92 })).Big -eq 'LOOKING...') 'words: while checking'
$v = Get-DebloatHighView -Stats (With @{ Picked = 30; PickedLeft = 30 })
Check ($v.Big -eq '30 THINGS PICKED' -and $v.Puff -lt (Get-DebloatHighView -Stats $base).Puff -and $v.Small -match 'Nothing is changed yet') 'words: picking shows the result, and says nothing is changed'
Check ((Get-DebloatHighView -Stats (With @{ Picked = 1; PickedLeft = 1 })).Big -eq '1 THING PICKED') 'words: one thing'
$v = Get-DebloatHighView -Stats (With @{ Picked = 2; PickedLeft = 0; PickedNew = 0 })
Check ($v.Head -eq 'Want them back?' -and $v.Text -match 'UNDO') 'words: picking clean items points to UNDO'
$v = Get-DebloatHighView -Stats (With @{ Blocked = $true })
Check ($v.Bad -and $v.Big -eq 'NO UPDATES AT ALL') 'words: blocked updates are red'
Check (-not (Get-DebloatHighView -Stats $base).Bad) 'words: bloat alone is not red'
$v = Get-DebloatHighView -Stats (With @{ Left = 32 }) -Last @{ Mode = 'Apply'; Before = 62 }
Check ($v.Small -like '30 gone. 32 left*') 'words: after Apply counts what really went away'
Check ((Get-DebloatHighView -Stats $base -Last @{ Mode = 'Apply'; Before = 60 }).Big -eq 'DONE') 'words: no praise when nothing went away'
Check ((Get-DebloatHighView -Stats $base -Busy 'Apply').Big -eq 'CLEANING...' -and (Get-DebloatHighView -Stats $base -Busy 'Undo').Big -eq 'PUTTING IT BACK...') 'words: while working'
$it = @([pscustomobject]@{ Id = 'a'; Category = 'Apps'; State = 'NotApplied'; Picked = $false }, [pscustomobject]@{ Id = 'b'; Category = 'Apps'; State = 'Applied'; Picked = $false },
        [pscustomobject]@{ Id = 'c'; Category = 'Privacy'; State = 'Applied'; Picked = $false }, [pscustomobject]@{ Id = 'd'; Category = 'Gaming'; State = 'Unknown'; Picked = $false },
        [pscustomobject]@{ Id = 'Update.FullBlock'; Category = 'Windows Update'; State = 'Applied'; Picked = $false }, [pscustomobject]@{ Id = 'e'; Category = 'Taskbar'; State = 'Partial'; Picked = $true })
$cs = @(Get-DebloatHighCategoryStats -Items $it -Categories 'Apps', 'Privacy', 'Gaming', 'Windows Update', 'Taskbar')
Check (($cs | ForEach-Object { $_.Value }) -join ',' -eq '1 LEFT,CLEAN,1 NOT READ,BLOCKED,1 PICKED') 'boxes: one line per kind'
Check (($cs | Where-Object { $_.Alert } | ForEach-Object { $_.Category }) -join ',' -eq 'Windows Update') 'boxes: only blocked updates are red'
Check (@($script:DebloatCategories | Where-Object { -not $script:DebloatHighAbout.ContainsKey($_) }).Count -eq 0) 'boxes: every kind is explained'

# ---- preview states ---------------------------------------------------------------------
$i = 0; $states = @{}
foreach ($t in $tweaks) {
    $p = Get-DebloatHighPreviewStatus -Tweak $t -Index $i; $i++
    $states[$p.State] = $true
    if ($p.Id -ne $t.Id) { Check $false "preview status id for $($t.Id)" }
    if ($t.Category -eq 'Windows Update' -and $p.State -ne 'NotApplied') { Check $false "preview shows Windows Update items as not applied ($($t.Id))" }
}
Check ($states.Applied -and $states.NotApplied -and $states.Partial -and $states.Unknown -and $states.NotApplicable) 'preview shows every kind of state'

# ---- preview never reaches the engine -----------------------------------------------------
# Replace everything that changes the PC with traps, then press Apply / Undo / Rescan in preview.
$script:Calls = New-Object System.Collections.Generic.List[string]
foreach ($fn in 'Invoke-DebloatBatch', 'Invoke-DebloatTweakApply', 'Invoke-DebloatTweakUndo', 'New-DebloatRestorePoint',
                'Invoke-DebloatGuiAction', 'Start-DebloatGuiJob', 'Get-DebloatTweakStatus', 'Update-DebloatAppCache',
                'Remove-DebloatApp', 'Write-DebloatRegValue', 'Set-DebloatServiceStart', 'Restart-DebloatExplorer') {
    Set-Item -Path "function:script:$fn" -Value ([scriptblock]::Create("`$script:Calls.Add('$fn')"))
}
$script:Gui = @{ Rows = [ordered]@{}; Status = @{}; Ui = @{}; Busy = $false }
$script:GuiHigh = @{ Preview = $true; LogLines = (New-Object System.Collections.Generic.List[string]); Brushes = @{} }
$a = Invoke-DebloatHighAction -Action 'Apply'
$u = Invoke-DebloatHighAction -Action 'Undo'
$scan = Start-DebloatHighScan
Check ($a -eq $false -and $u -eq $false) 'preview: Apply and Undo return without acting'
Check ($scan -eq 'preview') 'preview: rescan uses made-up states'
Check ($script:Calls.Count -eq 0) "preview: no engine call at all (calls: $($script:Calls -join ', '))"
Check ($script:Gui.Status.Count -eq $tweaks.Count) 'preview: every item got a made-up state'
Check (@($script:GuiHigh.LogLines | Where-Object { $_ -match 'Apply is turned off' }).Count -eq 1) 'preview: Apply says it is turned off'

# The same with no HIGH state at all must also refuse (fail safe).
$script:GuiHigh = $null
Check ((Invoke-DebloatHighAction -Action 'Apply') -eq $false -and $script:Calls.Count -eq 0) 'no window state: Apply refuses'

# Outside preview, Apply goes to the Light window's confirmation (and only there).
$script:GuiHigh = @{ Preview = $false; LogLines = (New-Object System.Collections.Generic.List[string]); Brushes = @{} }
$null = Invoke-DebloatHighAction -Action 'Apply'
Check (($script:Calls -join ',') -eq 'Invoke-DebloatGuiAction') 'not preview: Apply goes through the Light confirmation only'

# ---- source checks ---------------------------------------------------------------------------
$src = Get-Content (Join-Path $root 'src\GuiHigh.ps1') -Raw
foreach ($fn in 'Invoke-DebloatBatch', 'Invoke-DebloatTweakApply', 'Invoke-DebloatTweakUndo', 'New-DebloatRestorePoint') {
    Check (-not ($src -match [regex]::Escape($fn))) "GuiHigh.ps1 never calls $fn itself"
}
$launcher = Get-Content (Join-Path $root 'Windows-Debloat-HIGH.ps1') -Raw
Check ($launcher -match '-not \$Preview -and -not \(Test-DebloatAdmin\)') 'launcher asks for admin only outside preview'
foreach ($file in 'src\GuiHigh.ps1', 'Windows-Debloat-HIGH.ps1', 'Run-Debloat-HIGH.bat') {
    $text = Get-Content (Join-Path $root $file) -Raw
    foreach ($bad in 'Invoke-Expression', '| iex', 'EncodedCommand', 'FromBase64String', 'WindowStyle Hidden', 'DownloadString', 'Invoke-WebRequest', 'Net.WebClient', 'MpPreference') {
        if ($text.Contains($bad)) { Check $false "$file contains '$bad'" }
    }
}
Check $true 'HIGH files have no download, encoded or hidden-window commands'


function Test-Layout($Ui, [double]$W, [double]$H) {
    # Measured sizes only, no drawing. Returns the names of parts that do not fit.
    $r = $Ui.Window.Content; $Ui.Window.Content = $null
    try {
        $box = New-Object Windows.Controls.ContentControl; $box.Resources = $Ui.Window.Resources; $box.FontFamily = $Ui.Window.Resources['Mono']; $box.FontSize = 14; $box.Content = $r
        $box.Measure((New-Object Windows.Size $W, $H)); $box.Arrange((New-Object Windows.Rect 0, 0, $W, $H)); $box.UpdateLayout()
        if ($Ui.Stage.ActualHeight -lt 200) { "Stage $($Ui.Stage.ActualHeight)" }
        foreach ($k in $Ui.Keys) {
            $e = $Ui[$k]
            if ($e -isnot [Windows.Controls.Button] -and $e -isnot [Windows.Controls.RadioButton] -and $e -isnot [Windows.Controls.CheckBox]) { continue }
            $up = $e; $on = $true; while ($up -and $up -ne $r) { if ($up.Visibility -ne 'Visible') { $on = $false }; $up = [Windows.Media.VisualTreeHelper]::GetParent($up) }
            if (-not $on) { continue }
            if ($e.ActualWidth -lt 5 -or [Windows.Controls.Primitives.LayoutInformation]::GetLayoutClip($e)) { "$k is cut off"; continue }
            $a = $e.TranslatePoint((New-Object Windows.Point 0, 0), $r); $b = $e.TranslatePoint((New-Object Windows.Point $e.ActualWidth, $e.ActualHeight), $r)
            if ($a.X -lt -0.5 -or $a.Y -lt -0.5 -or $b.X -gt $r.ActualWidth + 0.5 -or $b.Y -gt $r.ActualHeight + 0.5 -or $e.DesiredSize.Width -gt $e.ActualWidth + $e.Margin.Left + $e.Margin.Right + 0.5) { $k }
        }
        # buttons on one line must not cover each other
        $line = @($Ui.Keys | Where-Object { ($Ui[$_] -is [Windows.Controls.Button] -or $Ui[$_] -is [Windows.Controls.RadioButton]) -and $Ui[$_].ActualWidth -gt 0 -and $Ui[$_].Visibility -eq 'Visible' } | ForEach-Object {
            $q = $Ui[$_].TranslatePoint((New-Object Windows.Point 0, 0), $r); [pscustomobject]@{ K = $_; X = $q.X; Y = [Math]::Round($q.Y); R = $q.X + $Ui[$_].ActualWidth } } | Sort-Object Y, X)
        for ($i = 1; $i -lt $line.Count; $i++) { if ([Math]::Abs($line[$i].Y - $line[$i - 1].Y) -lt 5 -and $line[$i].X -lt $line[$i - 1].R - 0.5) { "$($line[$i - 1].K) covers $($line[$i].K)" } }
    } finally { $box.Content = $null; $Ui.Window.Content = $r }
}

# ---- the window (built, never shown), fed with made-up events ------------------------------------------
foreach ($f in 'Engine.ps1', 'Tweaks.ps1', 'Gui.ps1', 'GuiHigh.ps1') { . (Join-Path $root "src\$f") }      # the real functions again
foreach ($fn in 'Invoke-DebloatBatch', 'Invoke-DebloatTweakApply', 'Invoke-DebloatTweakUndo', 'Start-DebloatGuiJob') { Set-Item -Path "function:script:$fn" -Value ([scriptblock]::Create("throw '$fn must not run in a test'")) }
$dir = Join-Path $root 'high'
$ui = New-DebloatHighWindow -Folder $dir
$missing = @($script:DebloatHighNames | Where-Object { -not $ui[$_] })
Check ($missing.Count -eq 0) "every named part exists ($($missing -join ', '))"
Initialize-DebloatHighWindow -Ui $ui -Folder $dir -Sources @('') -Preview $true
Check ($script:Gui.Rows.Count -eq $tweaks.Count) 'window: one row per item'
Check (@($tweaks | Where-Object { $q = $script:Gui.Rows[$_.Id].Row.Child.Children; $q[1].Text -ne $_.Name -or $q[5].Text -ne $_.Description -or [bool]$_.Warning -ne ($q[6].Visibility -eq 'Visible') }).Count -eq 0) 'window: every row shows its own name, text and note'
Check ($ui.SayBig.Text -eq 'LOOKING...') 'window: starts with LOOKING'
Check (-not $ui.ApplyButton.IsEnabled -and -not $ui.UndoButton.IsEnabled) 'window: Apply and Undo are off in preview'
$null = Start-DebloatHighScan
Check ($script:GuiHigh.View.Big -match 'BLOATED' -and @($ui.Boxes.ItemsSource).Count -eq 12) 'window: 10 kinds + all + picks'
foreach ($size in @(@(1264, 821), @(1024, 641))) { $bad = @(Test-Layout $ui $size[0] $size[1]); Check ($bad.Count -eq 0) "layout $($size -join 'x'): everything fits $($bad -join ', ')" }
Check (@($script:Gui.Rows.Values | Where-Object { $_.Check.IsChecked }).Count -eq 0) 'window: nothing is picked at the start'
$puff = $script:GuiHigh.View.Puff
Select-DebloatGuiPreset 'Recommended'; Update-DebloatHighStats
Check ($script:GuiHigh.View.Big -match 'THINGS PICKED' -and $script:GuiHigh.View.Puff -lt $puff) 'window: a preset makes the fish slimmer'
Check (@($script:Gui.Rows.Values | Where-Object { $_.Check.IsChecked -and $_.Tweak.Risk -eq 'Advanced' }).Count -eq 0) 'window: presets never pick Advanced'
Show-DebloatHighPage 'Items' 'Privacy'
$shown = @($script:Gui.Rows.Values | Where-Object { $_.Row.Visibility -eq 'Visible' })
Check ($shown.Count -eq 8 -and $ui.ItemsPane.Visibility -eq 'Visible' -and $ui.BackButton.Visibility -eq 'Visible') 'window: a box opens its items'
Show-DebloatHighPage 'Items' 'Windows Update'
Check ($ui.AdvancedBanner.Visibility -eq 'Visible') 'window: Windows Update shows its warning'
foreach ($size in @(@(1264, 821), @(1024, 641))) { $bad = @(Test-Layout $ui $size[0] $size[1]); Check ($bad.Count -eq 0) "layout items $($size -join 'x'): everything fits $($bad -join ', ')" }
Show-DebloatHighPage 'Boxes'; $ui.SearchBox.Text = 'copilot'
Check ($script:GuiHigh.Page -eq 'Items' -and @($script:Gui.Rows.Values | Where-Object { $_.Row.Visibility -eq 'Visible' }).Count -ge 1) 'window: search opens the list'
$ui.SearchBox.Text = ''; Show-DebloatHighPage 'Items' 'Privacy'; $ui.SearchBox.Text = 'solitaire'
Check (@($script:Gui.Rows.Values | Where-Object { $_.Row.Visibility -eq 'Visible' }).Count -ge 1) 'window: search looks at every item, also inside one kind'
$ui.SearchBox.Text = ''; Show-DebloatHighPage 'Boxes'
foreach ($t in $tweaks) { Show-DebloatHighDetail $t.Id; if ($ui.TellHead.Text -ne $t.Name -or -not $ui.TellText.Text) { Check $false "details for $($t.Id)" } }
Check $true 'window: every item has details'
# what the background job sends: progress, new states, done
$script:Gui.Busy = $true; $script:GuiHigh.Mode = 'Apply'; $script:GuiHigh.Before = $script:GuiHigh.Left; $script:GuiHigh.Hold = $false
$script:Gui.Queue.Enqueue([pscustomobject]@{ Type = 'progress'; Total = 4; Done = 1; Text = 'Turn off telemetry' })
Receive-DebloatHighEvents
Check ($ui.SayBig.Text -eq 'CLEANING...' -and $ui.SaySmall.Text -eq 'Turn off telemetry') 'events: progress is shown'
$n = 0
foreach ($r in @($script:Gui.Rows.Values)) { if ($script:Gui.Status[$r.Tweak.Id].State -eq 'NotApplied' -and $r.Tweak.Category -eq 'Privacy') { $n++; $script:Gui.Queue.Enqueue([pscustomobject]@{ Type = 'status'; Status = @{ Id = $r.Tweak.Id; State = 'Applied'; Text = 'Applied'; Detail = '' } }) } }
$script:Gui.Queue.Enqueue([pscustomobject]@{ Type = 'done'; Mode = 'Apply' })
Receive-DebloatHighEvents
Check ($n -gt 0 -and $ui.SaySmall.Text -like "$n gone.*" -and -not $script:Gui.Busy) "events: done says how many are gone ($($ui.SaySmall.Text))"
Check (@($script:Gui.Rows.Values | Where-Object { $_.Check.IsChecked }).Count -eq 0) 'events: picks are cleared after a job'

# ---------- the picture and the look (files next to the window) ----------
$highDir = Join-Path $root 'high'
foreach ($f in 'Picture.ps1', 'Look.ps1', 'scene.hlsl', 'scene.cso', 'letters.hlsl', 'letters.cso', 'fonts\IBMPlexMono-Regular.ttf', 'fonts\IBMPlexMono-Medium.ttf', 'fonts\VT323-Regular.ttf', 'fonts\OFL-IBMPlexMono.txt', 'fonts\OFL-VT323.txt') {
    CheckN "high: $f is there" (Test-Path (Join-Path $highDir $f))
}
foreach ($f in 'scene.cso', 'letters.cso') {
    $b = [IO.File]::ReadAllBytes((Join-Path $highDir $f))
    CheckN "high: $f is a small pixel shader (ps_3_0), not a program" ($b.Length -lt 20000 -and $b[0] -eq 0 -and $b[1] -eq 3 -and $b[2] -eq 0xFF -and $b[3] -eq 0xFF)
}
foreach ($f in 'Picture.ps1', 'Look.ps1') {
    $text = [IO.File]::ReadAllText((Join-Path $highDir $f))
    CheckN "high: $f is plain ASCII" ($text -notmatch '[^\x00-\x7F]')
    CheckN "high: $f has no download, encoded, hidden or registry commands" ($text -notmatch '(?i)Invoke-Expression|\biex\b|EncodedCommand|FromBase64String|WindowStyle|DownloadString|Invoke-WebRequest|Net\.WebClient|Start-Process|Set-ItemProperty|Remove-Item|Start-BitsTransfer|DllImport')
}
$p = New-Picture -Panel (New-Object Windows.Controls.Grid) -Folder $highDir -Pose { param($P) 0.1, 0.2 }
CheckN 'picture: starts, or says why not' ($p.Ok -or $p.Error)
$p2 = New-Picture -Panel (New-Object Windows.Controls.Grid) -Folder (Join-Path $root 'not-here') -Pose { param($P) 0.1, 0.2 }
CheckN 'picture: missing files give a message, not a crash' (-not $p2.Ok -and $p2.Error)
$n = Get-PictureNoise; $px = New-Object 'byte[]' (258 * 258 * 4); $n.CopyPixels($px, 1032, 0)
$at = { param($x, $y, $c) $px[$y * 1032 + $x * 4 + $c] }
CheckN 'picture: the dots repeat at the edge' ((& $at 0 5 2) -eq (& $at 256 5 2) -and (& $at 257 5 2) -eq (& $at 1 5 2) -and (& $at 9 0 2) -eq (& $at 9 256 2))
CheckN 'picture: green is red, 37 right and 17 down' ((& $at 11 21 1) -eq (& $at 48 38 2) -and (& $at 230 250 1) -eq (& $at 11 11 2))
# the clock: asleep when you are in another program, awake for news
$lu = @{ Window = (New-Object Windows.Window); Stage = (New-Object Windows.Controls.Grid) }
$l = Start-LookPicture -Ui $lu -Folder $highDir -Pose { param($P) 0.1, 0.2 }
if ($l.Pic.Ok) {
    Set-LookMotion $true 1.0 24
    CheckN 'clock: runs, slower behind another window' ($l.Timer.IsEnabled -and $l.Slow -and $l.Timer.Interval.TotalMilliseconds -eq 100)
    $l.Away = 19.999; [Threading.Thread]::Sleep(5); Step-Look
    CheckN 'clock: sleeps after 20 seconds away' ($l.Asleep -and -not $l.Timer.IsEnabled)
    Set-LookGoal @{ Bad = 0 }
    CheckN 'clock: no news, keeps sleeping' ($l.Asleep)
    Set-LookGoal @{ Bad = 1 }
    CheckN 'clock: news wakes it for 3 seconds' (-not $l.Asleep -and $l.Timer.IsEnabled -and $l.Away -eq 17)
    Set-LookMotion $false
    CheckN 'clock: MOTION OFF stops it' (-not $l.Timer.IsEnabled -and -not $l.Run)
}
$script:Look = $null
if ($p.Ok) {
    $p.W = 900; $p.H = 400; $p.Unit = 180; $p.Goal.Bad = 1; $p.Goal.A = 0.5
    Step-Picture $p 0.05
    CheckN 'picture: moves towards the goal' ($p.Now.Bad -gt 0 -and $p.Now.Bad -lt 1)
    Step-Picture $p 0.05 -Snap
    CheckN 'picture: jumps to the goal when motion is off' ($p.Now.Bad -eq 1 -and $p.Now.A -eq 0.5)
}

# ---- faint brushes stay faint (a whole-number Min/Max once rounded them to invisible) ----------------
$script:GuiHigh = $null
Check ((Get-DebloatHighBrush '#48C996' 0.2).Color.A -eq 51) 'brush: alpha 0.2 is drawn, not rounded to 0'
Check ((Get-DebloatHighBrush '#48C996' 0.6).Color.A -eq 153) 'brush: alpha 0.6 is not rounded to 1'
Check ((Get-DebloatHighBrush '#48C996').Color.A -eq 255) 'brush: solid by default'

Write-Host ''
if ($fail) { Write-Host "$fail test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All HIGH window tests passed' -ForegroundColor Green

# Tests the HIGH window's logic: status -> row mapping, stats, motion states, the
# radar layout, preview states, and that preview mode never reaches the engine.
# Opens no window and changes nothing on the PC. Needs no administrator rights.
# Run:  powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-GuiHigh.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
foreach ($f in 'Engine.ps1', 'Tweaks.ps1', 'Gui.ps1', 'GuiHigh.ps1') { . (Join-Path $root "src\$f") }

$fail = 0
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

# ---- stats --------------------------------------------------------------------
$st = @{}
$st[$tweaks[0].Id] = @{ State = 'Applied' }
$st[$tweaks[1].Id] = @{ State = 'NotApplied' }
$st[$tweaks[2].Id] = @{ State = 'Partial' }
$st[$tweaks[3].Id] = @{ State = 'Unknown' }
$s = Get-DebloatHighStats -Tweaks $tweaks -Status $st -SelectedIds @($tweaks[0].Id, $adv.Id, 'No.Such.Id')
Check ($s.Applied -eq 1 -and $s.NotApplied -eq 1 -and $s.Partial -eq 1 -and $s.Unknown -eq 1) 'stats count each state'
Check ($s.Checking -eq ($tweaks.Count - 4)) 'stats count items not checked yet'
Check ($s.Selected -eq 2 -and $s.SelectedAdvanced -eq 1) 'stats count selected and Advanced selected (unknown ids ignored)'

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

# ---- tabs and radar -----------------------------------------------------------------
Check ((Get-DebloatHighTabLabel 'Windows Update') -eq 'UPDATE' -and (Get-DebloatHighTabLabel 'Privacy') -eq 'PRIVACY') 'tab labels'
$blips = @(Get-DebloatHighBlipLayout -Tweaks $tweaks -Categories $script:DebloatCategories)
Check ($blips.Count -eq $tweaks.Count) 'one radar blip per item'
Check (@($blips | Where-Object { $_.Degrees -lt 30 -or $_.Degrees -gt 330 }).Count -eq 0) 'blips stay out of the gap at the top'
$wu = @($blips | Where-Object { $_.Id -like 'Update.*' })
Check (@($wu | Where-Object { $_.Ring -ne 0 }).Count -eq 0) 'Windows Update is the inner ring'
Check ((Get-DebloatHighRingRadius 0 10 100) -lt (Get-DebloatHighRingRadius 9 10 100)) 'rings grow outwards'
Check ((Get-DebloatHighWedgeAlpha 0) -gt (Get-DebloatHighWedgeAlpha 0.5) -and (Get-DebloatHighWedgeAlpha 1) -eq 0) 'sweep wedge fades to nothing'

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

# ---- the window's named parts that Gui.ps1's helpers need (loads the XAML, shows nothing) ----------
$win = New-DebloatHighWindow
$missing = @($script:DebloatHighNames | Where-Object { -not $win.FindName($_) })
Check ($missing.Count -eq 0) "every named element exists ($($missing -join ', '))"
$xamlText = $src.Substring($src.IndexOf('[xml]$xaml'), $src.IndexOf('"@', $src.IndexOf('[xml]$xaml')) - $src.IndexOf('[xml]$xaml'))
Check (-not ($xamlText.Substring(12) -match '[\$`]')) 'XAML has no dollar sign or backtick'

# ---- faint brushes stay faint (a whole-number Min/Max once rounded them to invisible) ----------------
$script:GuiHigh = $null
Check ((Get-DebloatHighBrush '#48C996' 0.2).Color.A -eq 51) 'brush: alpha 0.2 is drawn, not rounded to 0'
Check ((Get-DebloatHighBrush '#48C996' 0.6).Color.A -eq 153) 'brush: alpha 0.6 is not rounded to 1'
Check ((Get-DebloatHighBrush '#48C996').Color.A -eq 255) 'brush: solid by default'

Write-Host ''
if ($fail) { Write-Host "$fail test(s) failed" -ForegroundColor Red; exit 1 }
Write-Host 'All HIGH window tests passed' -ForegroundColor Green

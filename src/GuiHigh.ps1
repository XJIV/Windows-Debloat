# =============================================================================
# Windows Debloat HIGH - the window with the living picture (a pufferfish)
#
# The same engine, the same tweak list and the same safety as the Light window.
# This file only draws a different window. For everything that matters it calls
# the Light window's helpers in Gui.ps1: the Apply / Undo confirmations, the
# background job, presets, search, save and load. The engine (restore point
# first, backup before every change, undo) is untouched.
#
# The look and the picture come from the "high" folder (Look.ps1, Picture.ps1).
# The picture stops when the window is minimized or MOTION is OFF, and it starts
# paused when Windows animations are turned off.
#
# -Preview: made-up item states, Apply and Undo turned off, nothing is changed.
#
# Keep this file ASCII only.
# =============================================================================

$script:DebloatHighVersion = '2.0.0'
$script:DebloatHighColors = @{
    Bg = '#010302'; Text = '#5fe6b0'; Dim = '#4fae8a'; Line = '#1c5a45'; Red = '#ff4a5c'; Hot = '#d6ffee'; Soft = '#a9d9c4'
}
$script:DebloatHighMotions = @('LIVE', 'CALM', 'OFF')

# -----------------------------------------------------------------------------
# Pure helpers (no window needed; tested in tests\Test-GuiHigh.ps1)
# -----------------------------------------------------------------------------

function ConvertTo-DebloatHighRow {
    # What one item row shows for a status from the engine (or $null while checking).
    # Tone: Good | Dim | Hot | Off | Alert   (Alert is the only red one)
    param([Parameter(Mandatory)]$Tweak, $Status)
    $state = 'Checking'; $text = 'Checking...'
    if ($Status) { $state = [string]$Status.State; $text = [string]$Status.Text }
    $tone = switch ($state) {
        'Applied'       { 'Good' }
        'NotApplied'    { 'Dim' }
        'Partial'       { 'Hot' }
        'Unknown'       { 'Alert' }
        default         { 'Off' }
    }
    $riskTone = switch ($Tweak.Risk) { 'Advanced' { 'Alert' } 'Moderate' { 'Good' } default { 'Dim' } }

    $undo = 'Puts the saved value back'; $undoAlert = $false
    if ($Tweak.ContainsKey('App')) {
        if ($Tweak.App.Permanent) { $undo = 'Cannot be reinstalled'; $undoAlert = $true }
        elseif ($Tweak.App.StoreId) { $undo = 'Reinstall from the Store' }
        else { $undo = 'Reinstall it yourself' }
    } elseif ($Tweak.ContainsKey('Undo')) { $undo = 'Built-in undo step' }

    $preset = 'Pick by hand'
    if ($Tweak.Preset) { $preset = [string]$Tweak.Preset }
    $after = 'Nothing'
    if ($Tweak.RebootRequired) { $after = 'Restart the PC' }
    elseif ($Tweak.RestartExplorer) { $after = 'Explorer restarts' }

    return @{
        Id        = $Tweak.Id
        Key       = [string]$Tweak.Name
        Value     = $text.ToUpper()
        State     = $state
        Tone      = $tone
        Risk      = ([string]$Tweak.Risk).ToUpper()
        RiskTone  = $riskTone
        Enabled   = ($state -ne 'NotApplicable')
        Undo      = $undo.ToUpper()
        UndoAlert = $undoAlert
        Preset    = $preset.ToUpper()
        After     = $after.ToUpper()
    }
}

# ---- MOTION: LIVE / CALM / OFF ---------------------------------------------------
# Reduce = Windows animations are off: start paused ("PAUSED (TAP)") until the user picks.
# Software = no graphics card acceleration (remote desktop, VMs): start CALM unless picked.

function New-DebloatHighMotion {
    param([string]$Mode = '', [bool]$Reduce = $false, [bool]$Software = $false)
    $m = 'LIVE'; $picked = $false
    if ($Mode -and $script:DebloatHighMotions -contains $Mode.ToUpper()) { $m = $Mode.ToUpper(); $picked = $true }
    if ($Software -and -not $picked -and $m -eq 'LIVE') { $m = 'CALM' }
    return @{ Mode = $m; Reduce = $Reduce; Picked = $picked }
}

function Test-DebloatHighMotionPausedBySystem {
    param([Parameter(Mandatory)][hashtable]$Motion)
    return ($Motion.Reduce -and -not $Motion.Picked)
}

function Get-DebloatHighMotionLabel {
    param([Parameter(Mandatory)][hashtable]$Motion)
    if (Test-DebloatHighMotionPausedBySystem $Motion) { return 'PAUSED (TAP)' }
    return $Motion.Mode
}

function Step-DebloatHighMotion {
    # One tap on the MOTION button.
    param([Parameter(Mandatory)][hashtable]$Motion)
    if (Test-DebloatHighMotionPausedBySystem $Motion) { $Motion.Mode = 'LIVE' }
    else {
        $i = [array]::IndexOf($script:DebloatHighMotions, $Motion.Mode)
        $Motion.Mode = $script:DebloatHighMotions[($i + 1) % $script:DebloatHighMotions.Count]
    }
    $Motion.Picked = $true
    return $Motion
}

function Get-DebloatHighMotionPlan {
    # Run: animate at all. Speed: clock speed. Fps: frames per second asked from WPF.
    param([Parameter(Mandatory)][hashtable]$Motion, [bool]$Minimized = $false)
    if ($Minimized -or $Motion.Mode -eq 'OFF' -or (Test-DebloatHighMotionPausedBySystem $Motion)) {
        return @{ Run = $false; Speed = 0.0; Fps = 0 }
    }
    if ($Motion.Mode -eq 'CALM') { return @{ Run = $true; Speed = 0.5; Fps = 15 } }
    return @{ Run = $true; Speed = 1.0; Fps = 24 }
}

# ---- preview: fake states, so the window can be looked at without reading or changing anything

function Get-DebloatHighPreviewStatus {
    param([Parameter(Mandatory)]$Tweak, [int]$Index = 0)
    $id = $Tweak.Id
    $d = 'Preview: a made-up state'
    if ($Tweak.ContainsKey('App')) {
        if ($Index % 3 -eq 0) { return @{ Id = $id; State = 'Applied'; Text = 'Not installed'; Detail = $d } }
        return @{ Id = $id; State = 'NotApplied'; Text = 'Installed'; Detail = $d }
    }
    $on = 'Applied'; $off = 'Not applied'
    if ($Tweak.ContainsKey('AppliedText'))    { $on = $Tweak.AppliedText }
    if ($Tweak.ContainsKey('NotAppliedText')) { $off = $Tweak.NotAppliedText }
    if ($Tweak.Category -eq 'Windows Update') { return @{ Id = $id; State = 'NotApplied'; Text = $off; Detail = $d } }
    if ($Index % 29 -eq 17) { return @{ Id = $id; State = 'Unknown'; Text = 'Unknown'; Detail = 'Preview: a made-up read error' } }
    if ($Index % 31 -eq 20) { return @{ Id = $id; State = 'NotApplicable'; Text = 'Not for this Windows'; Detail = $d } }
    switch ($Index % 5) {
        0 { return @{ Id = $id; State = 'Applied'; Text = $on; Detail = $d } }
        3 { return @{ Id = $id; State = 'Applied'; Text = $on; Detail = $d } }
        4 { return @{ Id = $id; State = 'Partial'; Text = 'Partial (1/2)'; Detail = $d } }
        default { return @{ Id = $id; State = 'NotApplied'; Text = $off; Detail = $d } }
    }
}

# -----------------------------------------------------------------------------
# What the window says (pure: numbers in, words out)
# -----------------------------------------------------------------------------

$script:DebloatHighAbout = @{
    'Apps'           = 'News, Solitaire, Candy Crush and friends. You did not order these. Microsoft Store, Edge, Photos and Calculator are not on the list.'
    'Privacy'        = 'Telemetry, advertising ID, activity history and other things Windows sends or remembers.'
    'Ads & Tips'     = 'Tips on the lock screen, ads in File Explorer, "finish setting up your device" screens.'
    'AI & Copilot'   = 'Copilot, Recall and Click to Do.'
    'Start & Search' = 'Bing results in your own Start menu.'
    'Taskbar'        = 'Widgets, Chat and other buttons on the taskbar.'
    'Explorer'       = 'Small File Explorer clean-ups.'
    'Services'       = 'Background services most people never use.'
    'Gaming'         = 'Game Bar recording and Xbox services. For more FPS, use Game Booster.'
    'Windows Update' = 'Advanced. Never picked by a preset, because a PC without updates misses safety fixes.'
}

function Get-DebloatHighPuff {
    # How round the fish is: 0 (slim) to 1 (very bloated). Left = items that can still be cleaned.
    param([int]$Left, [int]$Total)
    if ($Total -le 0) { return 0.0 }
    $x = [Math]::Max(0.0, [Math]::Min(1.0, ($Left / [double]$Total - 0.2) / 0.45))
    return $x * $x * (3 - 2 * $x)
}

function Get-DebloatHighView {
    # Stats: Left, Total (without Windows Update), Picked, PickedLeft, PickedNew (not clean yet), Checking, Blocked. Last = the last job.
    param([Parameter(Mandatory)][hashtable]$Stats, [string]$Busy = '', [string]$Progress = '', [hashtable]$Last)
    $s = $Stats
    $v = @{ Bad = $false; Puff = (Get-DebloatHighPuff $s.Left $s.Total) }
    if ($Busy -eq 'Apply' -or $Busy -eq 'Undo') {
        $v.Big = $(if ($Busy -eq 'Apply') { 'CLEANING...' } else { 'PUTTING IT BACK...' })
        $v.Small = $(if ($Progress) { $Progress } else { 'Do not close the window yet.' })
        $v.Head = 'One moment'; $v.Text = 'A restore point can take a minute. The LOG shows each step.'
    } elseif ($s.Checking -gt 0) {
        $v.Puff = 0.5; $v.Big = 'LOOKING...'; $v.Small = "Checking what is on this PC. $($s.Checking) to go."
        $v.Head = 'Nothing is changed'; $v.Text = 'This only reads. Nothing is picked at the start, and nothing changes until you press APPLY.'
    } elseif ($s.Picked -gt 0) {
        $v.Puff = Get-DebloatHighPuff ($s.Left - $s.PickedLeft) $s.Total
        $v.Big = "$($s.Picked) $(if ($s.Picked -eq 1) { 'THING' } else { 'THINGS' }) PICKED"
        $v.Small = 'The fish shows how it will look. Nothing is changed yet.'
        if ($s.PickedNew -eq 0) {
            $v.Small = 'These are already clean. APPLY has nothing to do here.'
            $v.Head = 'Want them back?'; $v.Text = 'Press UNDO. It puts back what this tool changed before.'
            return $v
        }
        $v.Head = 'Before anything happens'
        $v.Text = 'Press APPLY to see a list first. Then you say yes or no. Every old setting is saved, so UNDO can put it back.'
    } elseif ($s.Blocked) {
        $v.Bad = $true; $v.Puff = [Math]::Max(0.8, $v.Puff); $v.Big = 'NO UPDATES AT ALL'
        $v.Small = 'Windows Update is fully blocked on this PC. Safety fixes stop too.'
        $v.Head = 'Are you sure?'
        $v.Text = 'Turn updates on now and then: open Windows Update below, tick "Fully block" and press UNDO. Or use "Stop automatic updates" and choose the time yourself.'
    } elseif ($Last -and $Last.Mode -eq 'Apply') {
        $gone = [Math]::Max(0, $Last.Before - $s.Left)
        $v.Big = $(if ($gone) { 'MUCH BETTER' } else { 'DONE' })
        $v.Small = $(if ($gone) { "$gone gone. $($s.Left) left, and those are your call." } else { 'The LOG shows what happened.' })
        $v.Head = 'Changed your mind?'
        $v.Text = 'Pick the items and press UNDO. Settings go back to how they were. A few old apps that Microsoft retired cannot come back: you are told before you remove them. Some changes need a restart.'
    } elseif ($Last -and $Last.Mode -eq 'Undo') {
        $v.Big = 'UNDO IS DONE'; $v.Small = 'The LOG shows what was put back.'
        $v.Head = 'Done'; $v.Text = 'Some changes show after a restart.'
    } else {
        $v.Big = $(if ($v.Puff -gt 0.6) { 'VERY BLOATED' } elseif ($v.Puff -gt 0.2) { 'A BIT BLOATED' } elseif ($s.Left) { 'NICE AND SLIM' } else { 'SQUEAKY CLEAN' })
        $v.Small = $(if ($s.Left) { "$($s.Left) things on this PC that you can clean." } else { 'Nothing left to clean.' })
        $v.Head = 'How bloated is it?'
        $v.Text = 'The fish is your Windows. Press a preset, or open a box and pick things yourself. Nothing changes until you press APPLY.'
    }
    return $v
}

function Get-DebloatHighCategoryStats {
    # One line per category. Items: Id, Category, State, Picked.
    param([object[]]$Items, [string[]]$Categories)
    $n = @{}
    foreach ($cat in $Categories) { $n[$cat] = @{ Left = 0; Picked = 0; Wait = 0; Unread = 0; On = 0; Block = $false } }
    foreach ($i in $Items) {
        $k = $n[$i.Category]
        if (-not $k) { continue }
        if ($i.Picked) { $k.Picked++ }
        switch ($i.State) {
            'NotApplied' { $k.Left++ }
            'Partial'    { $k.Left++ }
            'Checking'   { $k.Wait++ }
            'Unknown'    { $k.Unread++ }
            'Applied'    { $k.On++; if ($i.Id -eq 'Update.FullBlock') { $k.Block = $true } }
        }
    }
    foreach ($cat in $Categories) {
        $k = $n[$cat]; $left = $k.Left; $picked = $k.Picked; $wait = $k.Wait; $unread = $k.Unread
        $alert = $false
        if ($picked) { $value = "$picked PICKED"; $alert = ($cat -eq 'Windows Update') }
        elseif ($wait) { $value = '...' }
        elseif ($cat -eq 'Windows Update') {
            if ($k.Block) { $value = 'BLOCKED'; $alert = $true }
            elseif ($k.On) { $value = "$($k.On) CHANGED" } else { $value = 'ON' }
        }
        elseif ($left) { $value = "$left LEFT" }
        elseif ($unread) { $value = "$unread NOT READ" }
        else { $value = 'CLEAN' }
        @{ Category = $cat; Value = $value; Alert = $alert; Left = $left; Picked = $picked; Quiet = (-not $picked -and -not $left) }
    }
}

# -----------------------------------------------------------------------------
# Actions (the only way from this window to the engine)
# -----------------------------------------------------------------------------

function Add-DebloatHighLog {
    param([string]$Level = 'Info', [string]$Text)
    if ($script:GuiHigh -and $null -ne $script:GuiHigh.LogLines) { [void]$script:GuiHigh.LogLines.Add("[$Level] $Text") }
    if ($script:Gui -and $script:Gui.Ui -and $script:Gui.Ui.LogList) { Add-DebloatGuiLog -Level $Level -Text ('> ' + $Text) }
}

function Invoke-DebloatHighAction {
    # Apply / Undo. In preview this stops here: nothing reaches the engine.
    param([Parameter(Mandatory)][ValidateSet('Apply', 'Undo')][string]$Action)
    if (-not $script:GuiHigh -or $script:GuiHigh.Preview) {
        Add-DebloatHighLog -Level 'Warn' -Text "Preview: $Action is turned off. Nothing was changed."
        return $false
    }
    $script:GuiHigh.Before = $script:GuiHigh.Left
    Invoke-DebloatGuiAction -Action $Action      # Light window's confirmation and job
    if ($script:Gui.Busy) {
        $script:GuiHigh.Mode = $Action
        Show-DebloatHighPage 'Log'
        Start-DebloatHighPump
    }
    Update-DebloatHighStats
    return $true
}

function Start-DebloatHighScan {
    # Reads the state of every item (read-only). In preview: made-up states instead (no item is checked).
    if (-not $script:GuiHigh -or $script:GuiHigh.Preview) {
        Add-DebloatHighLog -Level 'Header' -Text 'Scanning (PREVIEW: made-up states, nothing on this PC is changed)'
        $i = 0
        foreach ($t in Get-DebloatTweaks) { Set-DebloatHighStatus (Get-DebloatHighPreviewStatus -Tweak $t -Index $i); $i++ }
        Add-DebloatHighLog -Level 'Success' -Text "Scan done: $i items. Apply and Undo are off in preview."
        Update-DebloatHighStats
        return 'preview'
    }
    if ($script:Gui.Busy) { return 'busy' }
    Add-DebloatHighLog -Text 'Scanning (read-only)...'
    $script:GuiHigh.Mode = 'Status'
    $script:Gui.Status = @{}
    Start-DebloatGuiJob -Mode 'Status'           # Light window's background job
    Start-DebloatHighPump
    return 'scan'
}

function Set-DebloatHighStatus {
    param($Status)
    Set-DebloatGuiStatus $Status                 # Light: stores the status, enables / disables the tick box
    if (-not $script:Gui.Rows) { return }
    $r = $script:Gui.Rows[[string]$Status.Id]
    if (-not $r) { return }
    $row = ConvertTo-DebloatHighRow -Tweak $r.Tweak -Status $Status
    $r.Status.Text = $row.Value
    $r.Status.Foreground = Get-DebloatHighToneBrush $row.Tone
}

# -----------------------------------------------------------------------------
# Window
# -----------------------------------------------------------------------------

$script:DebloatHighBody = @'
<Grid>
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition x:Name="ListRow" Height="192"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <DockPanel>
    <Grid DockPanel.Dock="Right" Width="250" Height="38" Margin="8,0,6,8">
      <TextBox x:Name="SearchBox" Background="#031009" Foreground="#d6ffee" CaretBrush="#d6ffee" BorderBrush="#1c5a45" Padding="8,0" VerticalContentAlignment="Center" FontSize="14" AutomationProperties.Name="Find an item"/>
      <TextBlock x:Name="SearchHint" Text="find an item" Foreground="#4fae8a" Margin="12,0,0,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
    </Grid>
    <StackPanel Orientation="Horizontal">
      <Button x:Name="BackButton" Content="&lt; BACK" Visibility="Collapsed"/>
      <Button x:Name="PresetMinimal" Content="MINIMAL" ToolTip="Privacy, ads and tips only. Nothing is uninstalled."/>
      <Button x:Name="PresetRecommended" Content="RECOMMENDED" ToolTip="Minimal, plus junk apps nobody needs, Copilot, Bing in Start and Widgets."/>
      <Button x:Name="PresetEverything" Content="EVERYTHING" ToolTip="Recommended, plus apps some people do use, and extra services."/>
      <Button x:Name="ClearSelection" Content="CLEAR"/>
      <Button x:Name="RefreshButton" Content="CHECK AGAIN" ToolTip="F5"/>
    </StackPanel>
  </DockPanel>
  <Grid Grid.Row="1">
    <Grid.ColumnDefinitions><ColumnDefinition Width="5*"/><ColumnDefinition Width="2*"/></Grid.ColumnDefinitions>
    <ListBox x:Name="Boxes" Style="{StaticResource Boxes}" AutomationProperties.Name="Kinds of bloat"/>
    <DockPanel x:Name="ItemsPane" Visibility="Collapsed">
      <Border x:Name="AdvancedBanner" DockPanel.Dock="Top" BorderBrush="#ff4a5c" BorderThickness="1" Padding="10,5" Margin="0,0,6,6" Visibility="Collapsed">
        <TextBlock TextWrapping="Wrap" Foreground="#ff8a96" Text="Advanced. A PC without updates misses safety fixes. Presets never pick these."/>
      </Border>
      <ScrollViewer x:Name="ItemScroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel x:Name="ItemPanel" Margin="0,0,6,0"/></ScrollViewer>
    </DockPanel>
    <Border x:Name="LogBox" BorderBrush="#1c5a45" BorderThickness="1" Margin="0,0,0,6" Visibility="Collapsed">
      <ListBox x:Name="LogList" Background="#010302" BorderThickness="0" FontSize="13" ScrollViewer.HorizontalScrollBarVisibility="Disabled" AutomationProperties.Name="Log">
        <ListBox.ItemContainerStyle><Style TargetType="ListBoxItem"><Setter Property="Focusable" Value="False"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem"><Border Padding="10,1"><ContentPresenter/></Border></ControlTemplate></Setter.Value></Setter></Style></ListBox.ItemContainerStyle>
      </ListBox>
    </Border>
    <Grid Grid.Column="1">{TELL}</Grid>
  </Grid>
  <DockPanel Grid.Row="2" Margin="0,4,6,0" LastChildFill="False">
    <Button x:Name="ApplyButton" DockPanel.Dock="Right" Style="{StaticResource Main}" Content="APPLY" Margin="8,0,0,4"/>
    <Button x:Name="UndoButton" DockPanel.Dock="Right" Content="UNDO" Margin="8,0,0,4"/>
    <TextBlock x:Name="SelectedText" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="12,0,4,4"/>
    <ProgressBar x:Name="Progress" Visibility="Collapsed" DockPanel.Dock="Right" Width="110" Height="8" VerticalAlignment="Center" Margin="8,0,0,4" Background="#031009" Foreground="#5fe6b0" BorderBrush="#1c5a45"/>
    <CheckBox x:Name="RestorePointCheck" Content="Restore point first" IsChecked="True" Margin="0,0,18,4" VerticalAlignment="Center"/>
    <CheckBox x:Name="ExplorerCheck" Content="Restart Explorer if needed" IsChecked="True" Margin="0,0,18,4" VerticalAlignment="Center"/>
    <Button x:Name="SaveButton" Content="SAVE" ToolTip="Save your picks to a small file" Margin="0,0,8,4"/>
    <Button x:Name="LoadButton" Content="LOAD" ToolTip="Load picks from a file" Margin="0,0,8,4"/>
    <Button x:Name="LogButton" Content="LOG" Margin="0,0,8,4"/>
    <TextBlock x:Name="ProgressText" Visibility="Collapsed"/>
  </DockPanel>
</Grid>
'@

# Every named part. The first group is what Gui.ps1's helpers expect to find.
$script:DebloatHighNames = @(
    'PresetMinimal', 'PresetRecommended', 'PresetEverything', 'ClearSelection', 'SearchBox', 'SearchHint', 'RefreshButton',
    'AdvancedBanner', 'ItemPanel', 'LogList', 'RestorePointCheck', 'ExplorerCheck', 'SaveButton', 'LoadButton', 'ProgressText',
    'Progress', 'SelectedText', 'UndoButton', 'ApplyButton',
    'Root', 'Stage', 'SayBig', 'SaySmall', 'TellHead', 'TellText', 'MotionBtn', 'ModeChip', 'ModeText', 'HeadLine',
    'Boxes', 'ItemsPane', 'ItemScroll', 'LogBox', 'BackButton', 'LogButton', 'ListRow'
)

function New-DebloatHighWindow {
    param([Parameter(Mandatory)][string]$Folder)
    return New-LookWindow -Folder $Folder -Title "Windows Debloat HIGH $script:DebloatHighVersion" -Name 'WINDOWS DEBLOAT' -Body $script:DebloatHighBody
}

function Show-DebloatGuiHigh {
    param([Parameter(Mandatory)][string[]]$Sources, [Parameter(Mandatory)][string]$Folder, [switch]$Preview, [string]$Motion = '')
    $ui = New-DebloatHighWindow -Folder $Folder
    Initialize-DebloatHighWindow -Ui $ui -Folder $Folder -Sources $Sources -Preview ([bool]$Preview) -Motion $Motion
    [void]$ui.Window.ShowDialog()
    if ($script:GuiHigh.Timer) { $script:GuiHigh.Timer.Stop() }
}

function Get-DebloatHighBrush {
    param([Parameter(Mandatory)][string]$Color, [double]$Alpha = 1.0)
    $key = "$Color|$Alpha"
    if ($script:GuiHigh -and $script:GuiHigh.Brushes.ContainsKey($key)) { return $script:GuiHigh.Brushes[$key] }
    $c = [System.Windows.Media.ColorConverter]::ConvertFromString($Color)
    # 1.0 / 0.0, not 1 / 0: with whole numbers PowerShell picks the integer Min/Max and rounds the alpha away.
    $c.A = [byte][Math]::Round([Math]::Max(0.0, [Math]::Min(1.0, $Alpha)) * 255)
    $b = New-Object System.Windows.Media.SolidColorBrush $c
    $b.Freeze()
    if ($script:GuiHigh) { $script:GuiHigh.Brushes[$key] = $b }
    return $b
}

function Get-DebloatHighToneBrush {
    param([string]$Tone)
    $c = $script:DebloatHighColors
    switch ($Tone) {
        'Good'  { return Get-DebloatHighBrush $c.Text }
        'Hot'   { return Get-DebloatHighBrush $c.Hot }
        'Alert' { return Get-DebloatHighBrush $c.Red }
        'Off'   { return Get-DebloatHighBrush $c.Line }
        default { return Get-DebloatHighBrush $c.Dim }
    }
}

function Initialize-DebloatHighWindow {
    param($Ui, [string]$Folder, [string[]]$Sources, [bool]$Preview, [string]$Motion = '')
    $win = $Ui.Window

    # Same shape as the Light window's state, so Gui.ps1's helpers work on this window too.
    $script:Gui = @{
        Window = $win; Ui = $Ui; Rows = [ordered]@{}; Status = @{}; Sources = $Sources; Job = $null; Busy = $false; Category = 'All'
        Queue = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
    }
    $c = $script:DebloatHighColors
    $script:GuiHigh = @{
        Preview = $Preview; Brushes = @{}; LogLines = New-Object System.Collections.Generic.List[string]
        Timer = $null; Folder = $Folder; Page = 'Boxes'; Hold = $false; Quiet = $false; BoxSig = ''; Mode = ''
        Left = 0; Before = 0; Last = $null; MotionSig = ''
    }

    # Brushes the Light helpers look up by name (log levels and item states).
    $script:Gui.Brush = @{}
    foreach ($pair in @(
        @('Info', $c.Dim), @('Success', $c.Text), @('Warn', $c.Red), @('Error', $c.Red), @('Header', $c.Hot),
        @('Applied', $c.Text), @('NotApplied', $c.Dim), @('Partial', $c.Hot), @('Unknown', $c.Red),
        @('NotApplicable', $c.Line), @('Text', $c.Text), @('Muted', $c.Dim))) {
        $script:Gui.Brush[$pair[0]] = Get-DebloatHighBrush $pair[1]
    }

    $Ui.HeadLine.Text = 'Windows came with things you did not order. Send them back.'
    $Ui.ModeChip.Visibility = 'Visible'
    if ($Preview) { $Ui.ModeText.Text = 'PREVIEW: CHANGES NOTHING'; $win.Title += ' - preview' }
    elseif (Test-DebloatAdmin) { $Ui.ModeText.Text = 'ADMIN' }
    else { $Ui.ModeText.Text = 'VIEW ONLY'; $Ui.ModeText.Foreground = Get-DebloatHighBrush $c.Red }

    Add-DebloatHighItemRows @(Get-DebloatTweaks)

    # ---- boxes, list and search ------------------------------------------------------
    $Ui.Boxes.Add_SelectionChanged({
        if ($script:GuiHigh.Quiet) { return }
        foreach ($k in 'Up', 'Down', 'Left', 'Right', 'Home', 'End') { if ([System.Windows.Input.Keyboard]::IsKeyDown($k)) { return } }
        $it = $script:Gui.Ui.Boxes.SelectedItem
        if ($it) { Show-DebloatHighPage 'Items' ([string]$it.Tag) }
    })
    $Ui.Boxes.Add_KeyDown({
        param($s, $e)
        if ($e.Key -eq 'Return' -and $s.SelectedItem) { $e.Handled = $true; Show-DebloatHighPage 'Items' ([string]$s.SelectedItem.Tag) }
    })
    $Ui.BackButton.Add_Click({ Show-DebloatHighPage 'Boxes'; $script:Gui.Ui.SearchBox.Text = '' })
    $Ui.LogButton.Add_Click({ Show-DebloatHighPage $(if ($script:GuiHigh.Page -eq 'Log') { 'Boxes' } else { 'Log' }) })
    $Ui.SearchBox.Add_TextChanged({
        $q = $script:Gui.Ui.SearchBox.Text
        $script:Gui.Ui.SearchHint.Visibility = $(if ($q) { 'Collapsed' } else { 'Visible' })
        if ($q -and ($script:GuiHigh.Page -ne 'Items' -or $script:Gui.Category -ne 'All')) { Show-DebloatHighPage 'Items' 'All' } else { Update-DebloatGuiFilter }
    })

    # ---- buttons (presets, save and load are the Light window's own helpers) -------------
    foreach ($p in 'Minimal', 'Recommended', 'Everything') {
        $Ui["Preset$p"].Tag = $p
        $Ui["Preset$p"].Add_Click({ param($s, $e) $script:GuiHigh.Hold = $false; Select-DebloatGuiPreset ([string]$s.Tag); Update-DebloatHighStats })
    }
    $Ui.ClearSelection.Add_Click({
        foreach ($r in $script:Gui.Rows.Values) { $r.Check.IsChecked = $false }
        $script:GuiHigh.Hold = $false
        Update-DebloatGuiCount
        Update-DebloatHighStats
    })
    $Ui.RefreshButton.Add_Click({ $script:GuiHigh.Hold = $false; $script:GuiHigh.Last = $null; [void](Start-DebloatHighScan) })
    $Ui.ApplyButton.Add_Click({ [void](Invoke-DebloatHighAction -Action 'Apply') })
    $Ui.UndoButton.Add_Click({ [void](Invoke-DebloatHighAction -Action 'Undo') })
    $Ui.SaveButton.Add_Click({ Save-DebloatGuiSelection })
    $Ui.LoadButton.Add_Click({ Import-DebloatGuiSelection; Update-DebloatHighStats })
    $Ui.MotionBtn.Add_Click({ [void](Step-DebloatHighMotion $script:GuiHigh.Motion); Update-DebloatHighMotion })
    $win.Add_KeyDown({
        param($s, $e)
        if ($e.Key -eq 'F5') { [void](Start-DebloatHighScan); $e.Handled = $true }
        elseif ($e.Key -eq 'Escape' -and $script:GuiHigh.Page -ne 'Boxes') { Show-DebloatHighPage 'Boxes'; $script:Gui.Ui.SearchBox.Text = ''; $e.Handled = $true }
    })

    if ($Preview) {
        foreach ($b in $Ui.ApplyButton, $Ui.UndoButton) { $b.IsEnabled = $false }
        $Ui.ApplyButton.Content = 'APPLY (PREVIEW)'
    } elseif (-not (Test-DebloatAdmin)) {
        $Ui.ApplyButton.IsEnabled = $false
        $Ui.UndoButton.IsEnabled = $false
    }

    # ---- queue pump: only runs while a background job is working ------------------------
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromMilliseconds(120)
    $timer.Add_Tick({ Receive-DebloatHighEvents })
    $script:GuiHigh.Timer = $timer

    $reduce = -not [System.Windows.SystemParameters]::ClientAreaAnimation
    $script:GuiHigh.Motion = New-DebloatHighMotion -Mode $Motion -Reduce $reduce
    $win.Add_StateChanged({ Update-DebloatHighMotion })
    $win.Add_Closing({
        param($s, $e)
        if ($script:Gui.Busy -and $script:GuiHigh.Mode -ne 'Status') {
            $answer = [System.Windows.MessageBox]::Show('Changes are still being made. Closing now can leave an item half done. Close anyway?', 'Windows Debloat', 'YesNo', 'Warning')
            if ($answer -ne 'Yes') { $e.Cancel = $true }
        }
    })

    Add-DebloatHighLog -Level 'Header' -Text "Windows Debloat HIGH v$script:DebloatHighVersion - nothing is changed until you press Apply."
    if ($Preview) { Add-DebloatHighLog -Level 'Info' -Text 'Preview mode: made-up states. Apply and Undo are off.' }
    else { Add-DebloatHighLog -Level 'Info' -Text "Backups and logs: $script:DebloatDataDir" }
    Update-DebloatGuiCount
    Update-DebloatHighStats

    $win.Add_ContentRendered({
        if ($script:GuiHigh.Started) { return }
        $script:GuiHigh.Started = $true
        $u = $script:Gui.Ui
        $l = Start-LookPicture -Ui $u -Folder $script:GuiHigh.Folder -Speeds @{ A = 1.7 } -Pose { param($P) (-0.95 + 0.45 * $P.Now.A + $P.GazeX * 0.4), ($P.GazeY * 0.35 + 0.04) }
        $l.Pic.Now.A = 0.5
        if (-not $l.Pic.Ok) { $u.MotionBtn.Visibility = 'Collapsed'; $u.HeadLine.Text = $l.Pic.Error }
        [void](Start-DebloatHighScan)
        Update-DebloatHighStats
        Update-DebloatHighMotion
    })
}

function Show-DebloatHighPage {
    # Boxes (the kinds of bloat), Items (one kind, or a search) or Log.
    param([ValidateSet('Boxes', 'Items', 'Log')][string]$Page, [string]$Category = 'All')
    $ui = $script:Gui.Ui; $h = $script:GuiHigh
    $h.Page = $Page; $h.Hold = $false
    $ui.Boxes.Visibility = $(if ($Page -eq 'Boxes') { 'Visible' } else { 'Collapsed' })
    $ui.ItemsPane.Visibility = $(if ($Page -eq 'Items') { 'Visible' } else { 'Collapsed' })
    $ui.LogBox.Visibility = $(if ($Page -eq 'Log') { 'Visible' } else { 'Collapsed' })
    $ui.BackButton.Visibility = $(if ($Page -eq 'Boxes') { 'Collapsed' } else { 'Visible' })
    # A list needs more room than the boxes: the picture gives some of its own.
    $ui.ListRow.Height = [System.Windows.GridLength]::new($(if ($Page -eq 'Boxes') { 192 } else { [Math]::Max(192.0, [Math]::Min(330.0, $ui.Root.ActualHeight * 0.38)) }))
    if ($Page -eq 'Items') {
        $script:Gui.Category = $Category
        Update-DebloatGuiFilter
        $ui.ItemScroll.ScrollToTop()
        if ($script:DebloatHighAbout.ContainsKey($Category)) { $h.Hold = $true; Set-LookTell $ui $Category $script:DebloatHighAbout[$Category] }
    } else {
        $script:Gui.Category = 'All'
        $h.Quiet = $true; $ui.Boxes.SelectedIndex = -1; $h.Quiet = $false
        if ($Page -eq 'Log' -and $ui.LogList.Items.Count) { $ui.LogList.ScrollIntoView($ui.LogList.Items[$ui.LogList.Items.Count - 1]) }
    }
    Update-DebloatHighStats
}

function Add-DebloatHighItemRows {
    # All rows at once: Windows reads one text with every row in it. (One by one took over 2 seconds.)
    param([object[]]$Tweaks)
    $c = $script:DebloatHighColors
    $one = '<Border BorderThickness="2,0,0,0" Background="Transparent" BorderBrush="Transparent" Padding="8,5,4,6" Margin="0,0,0,2" Cursor="Hand"><Grid>' +
        '<Grid.ColumnDefinitions><ColumnDefinition Width="30"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="96"/><ColumnDefinition Width="180"/></Grid.ColumnDefinitions>' +
        '<Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>' +
        '<CheckBox VerticalAlignment="Center"/>' +
        '<TextBlock Grid.Column="1" VerticalAlignment="Center" Foreground="TEXT"/>' +
        '<TextBlock Grid.Column="2" VerticalAlignment="Center" Foreground="LINE" Margin="8,0" ClipToBounds="True" Text="DOTS"/>' +
        '<TextBlock Grid.Column="3" VerticalAlignment="Center" FontSize="13"/>' +
        '<TextBlock Grid.Column="4" VerticalAlignment="Center" FontWeight="Bold" TextAlignment="Right"/>' +
        '<TextBlock Grid.Row="1" Grid.Column="1" Grid.ColumnSpan="4" TextWrapping="Wrap" FontSize="13" Foreground="SOFT" Margin="0,2,0,0"/>' +
        '<TextBlock Grid.Row="2" Grid.Column="1" Grid.ColumnSpan="4" TextWrapping="Wrap" FontSize="13" Foreground="HOT" Margin="0,2,0,0" Visibility="Collapsed"/>' +
        '</Grid></Border>'
    $one = $one.Replace('TEXT"', $c.Text + '"').Replace('LINE"', $c.Line + '"').Replace('SOFT"', $c.Soft + '"').Replace('HOT"', $c.Hot + '"').Replace('DOTS', '.' * 160)
    $all = '<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation">' + ($one * $Tweaks.Count) + '</StackPanel>'
    $panel = [System.Windows.Markup.XamlReader]::Parse($all)
    $rows = @($panel.Children); $panel.Children.Clear()

    $press = [System.Windows.Input.MouseButtonEventHandler]{
        param($s, $e)
        if ($e.OriginalSource -is [System.Windows.Controls.CheckBox]) { return }
        $r = $script:Gui.Rows[[string]$s.Tag]
        if ($r.Check.IsEnabled) { $r.Check.IsChecked = -not $r.Check.IsChecked; Update-DebloatGuiCount; Update-DebloatHighStats }
        Show-DebloatHighDetail ([string]$s.Tag)
    }
    $enter = [System.Windows.Input.MouseEventHandler]{
        param($s, $e)
        if (-not $script:Gui.Rows[[string]$s.Tag].Check.IsChecked) { $s.Background = Get-DebloatHighBrush $script:DebloatHighColors.Text 0.07 }
        Show-DebloatHighDetail ([string]$s.Tag)
    }
    $leave = [System.Windows.Input.MouseEventHandler]{
        param($s, $e)
        if (-not $script:Gui.Rows[[string]$s.Tag].Check.IsChecked) { $s.Background = [System.Windows.Media.Brushes]::Transparent }
    }
    $click = [System.Windows.RoutedEventHandler]{ Update-DebloatGuiCount; Update-DebloatHighStats }

    for ($i = 0; $i -lt $Tweaks.Count; $i++) {
        $t = $Tweaks[$i]; $row = $rows[$i]; $cell = $row.Child.Children
        $m = ConvertTo-DebloatHighRow -Tweak $t -Status $null
        $row.Tag = $t.Id; $cell[0].Tag = $t.Id
        [System.Windows.Automation.AutomationProperties]::SetName($cell[0], $t.Name)
        $cell[1].Text = $m.Key
        $cell[3].Text = $m.Risk; $cell[3].Foreground = Get-DebloatHighToneBrush $m.RiskTone
        $cell[4].Text = $m.Value; $cell[4].Foreground = Get-DebloatHighToneBrush $m.Tone
        $cell[5].Text = $t.Description
        if ($t.Warning) { $cell[6].Text = "Note: $($t.Warning)"; $cell[6].Visibility = 'Visible' }
        $row.Add_MouseLeftButtonUp($press); $row.Add_MouseEnter($enter); $row.Add_MouseLeave($leave)
        $cell[0].Add_Click($click)
        [void]$script:Gui.Ui.ItemPanel.Children.Add($row)
        $script:Gui.Rows[$t.Id] = @{
            Tweak = $t; Row = $row; Check = $cell[0]; Status = $cell[4]; Lit = $false
            Search = ("$($t.Name) $($t.Description) $($t.Category)").ToLower()
        }
    }
}

function Show-DebloatHighDetail {
    param([string]$Id)
    $r = $script:Gui.Rows[$Id]
    if (-not $r) { return }
    $t = $r.Tweak
    $st = $script:Gui.Status[$Id]
    $m = ConvertTo-DebloatHighRow -Tweak $t -Status $st
    $text = $t.Description
    if ($t.Warning) { $text += "`n`nNote: $($t.Warning)" }
    if ($st -and $st.Detail -and $st.State -eq 'Unknown') { $text += "`n`nCould not read it: $($st.Detail)" }
    $text += "`n`nNow: $($m.Value.ToLower())`nRisk: $($m.Risk.ToLower())`nIn preset: $($m.Preset.ToLower())`nUndo: $($m.Undo.ToLower())`nAfter: $($m.After.ToLower())"
    $script:GuiHigh.Hold = $true
    Set-LookTell $script:Gui.Ui $t.Name $text
}

function Update-DebloatHighStats {
    # Fills the picture, the big words and the boxes from the current states and picks.
    if (-not $script:Gui -or -not $script:Gui.Window) { return }
    $ui = $script:Gui.Ui; $h = $script:GuiHigh; $c = $script:DebloatHighColors
    $stats = @{ Left = 0; Total = 0; Picked = 0; PickedLeft = 0; PickedNew = 0; Checking = 0; Blocked = $false }
    $status = $script:Gui.Status
    $items = @(foreach ($r in $script:Gui.Rows.Values) {
        $id = $r.Tweak.Id; $cat = $r.Tweak.Category; $st = $status[$id]
        $state = if ($st) { [string]$st.State } else { 'Checking' }
        $on = [bool]$r.Check.IsChecked; $open = ($state -eq 'NotApplied' -or $state -eq 'Partial')
        if ($on) { $stats.Picked++; if ($open) { $stats.PickedNew++ } }
        if ($state -eq 'Checking') { $stats.Checking++ }
        if ($cat -ne 'Windows Update') {
            if ($state -ne 'NotApplicable') { $stats.Total++ }
            if ($open) { $stats.Left++; if ($on) { $stats.PickedLeft++ } }
        } elseif ($id -eq 'Update.FullBlock' -and $state -eq 'Applied') { $stats.Blocked = $true }
        if ($on -ne $r.Lit) {
            $r.Lit = $on
            $r.Row.Background = $(if ($on) { Get-DebloatHighBrush $c.Text 0.13 } else { [System.Windows.Media.Brushes]::Transparent })
            $r.Row.BorderBrush = $(if ($on) { Get-DebloatHighBrush $c.Text } else { [System.Windows.Media.Brushes]::Transparent })
        }
        @{ Id = $id; Category = $cat; State = $state; Picked = $on }
    })
    $h.Left = $stats.Left
    $v = Get-DebloatHighView -Stats $stats -Busy $(if ($script:Gui.Busy) { $h.Mode } else { '' }) -Progress $ui.ProgressText.Text -Last $h.Last
    $h.View = $v
    $ui.Progress.Visibility = $(if ($script:Gui.Busy -and $h.Mode -ne 'Status') { 'Visible' } else { 'Collapsed' })
    Set-LookSay $ui $v.Big $v.Small $v.Bad
    Set-LookGoal @{ Bad = $(if ($v.Bad) { 1 } else { 0 }); A = $v.Puff }
    if (-not $h.Hold) { Set-LookTell $ui $v.Head $v.Text }

    $boxes = @(foreach ($b in Get-DebloatHighCategoryStats -Items $items -Categories $script:DebloatCategories) {
        New-LookBox $b.Category $b.Value '' $b.Alert $b.Quiet $b.Category
    })
    $boxes += New-LookBox 'Show all' "$($items.Count) ITEMS" '' $false $true 'All'
    $boxes += New-LookBox 'Show my picks' "$($stats.Picked) PICKED" '' $false ($stats.Picked -eq 0) 'Selected'
    $sig = ($boxes | ForEach-Object { $_.Say }) -join '|'
    if ($sig -ne $h.BoxSig) { $h.BoxSig = $sig; $h.Quiet = $true; $ui.Boxes.ItemsSource = $boxes; $h.Quiet = $false }
}

function Start-DebloatHighPump {
    if ($script:GuiHigh -and $script:GuiHigh.Timer -and -not $script:GuiHigh.Timer.IsEnabled) { $script:GuiHigh.Timer.Start() }
}

function Receive-DebloatHighEvents {
    # Same events as the Light window (Gui.ps1, Receive-DebloatGuiEvents), drawn the HIGH way.
    $evt = $null
    $n = 0; $seen = $false
    while ($n -lt 300 -and $script:Gui.Queue.TryDequeue([ref]$evt)) {
        $n++
        switch ($evt.Type) {
            'log'      { Add-DebloatGuiLog -Level $evt.Level -Text $evt.Text }
            'status'   { Set-DebloatHighStatus $evt.Status; $seen = $true }
            'progress' {
                $p = $script:Gui.Ui.Progress
                $p.Maximum = [Math]::Max(1, $evt.Total)
                $p.Value = $evt.Done
                $script:Gui.Ui.ProgressText.Text = [string]$evt.Text
                $seen = $true
            }
            'done' {
                if ($script:Gui.Job) {
                    try { $script:Gui.Job.PowerShell.EndInvoke($script:Gui.Job.Handle) | Out-Null } catch { }
                    $script:Gui.Job.PowerShell.Runspace.Close()
                    $script:Gui.Job.PowerShell.Dispose()
                    $script:Gui.Job = $null
                }
                Set-DebloatGuiBusy $false
                $script:Gui.Ui.Progress.Value = 0
                if ($evt.Mode -ne 'Status') {
                    foreach ($r in $script:Gui.Rows.Values) { $r.Check.IsChecked = $false }
                    Update-DebloatGuiCount
                    $script:GuiHigh.Last = @{ Mode = [string]$evt.Mode; Before = $script:GuiHigh.Before }
                    $script:GuiHigh.Hold = $false
                }
                $seen = $true
            }
        }
    }
    if ($seen) { Update-DebloatHighStats }
    if (-not $script:Gui.Busy -and $script:Gui.Queue.IsEmpty) { $script:GuiHigh.Timer.Stop() }
}

function Update-DebloatHighMotion {
    # Applies MOTION and the window state. Minimized = stopped (costs nothing).
    $ui = $script:Gui.Ui; $h = $script:GuiHigh
    if (-not $script:Look) { return }
    $p = Get-DebloatHighMotionPlan -Motion $h.Motion -Minimized ($ui.Window.WindowState -eq 'Minimized')
    $ui.MotionBtn.Content = 'MOTION: ' + (Get-DebloatHighMotionLabel $h.Motion)
    $sig = "$($p.Run)$($p.Fps)"
    if ($sig -ne $h.MotionSig) { $h.MotionSig = $sig; Set-LookMotion $p.Run $p.Speed $p.Fps }
}

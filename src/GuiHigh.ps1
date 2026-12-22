# =============================================================================
# Windows Debloat HIGH - the "Radar Room" window
#
# The same engine, the same tweak list and the same safety as the Light window.
# This file only draws a different window. For everything that matters it calls
# the Light window's helpers in Gui.ps1: the Apply / Undo confirmations, the
# background job, presets, search, save and load. The engine (restore point
# first, backup before every change, undo) is untouched.
#
# The moving background (radar sweep, nebula, drifting glyphs) runs on WPF
# animation clocks: no PowerShell runs per frame. It pauses when the window is
# minimized or MOTION is OFF, and it starts paused when Windows animations are
# turned off.
#
# -Preview: made-up item states, Apply and Undo turned off, nothing is changed.
#
# Keep this file ASCII only.
# =============================================================================

$script:DebloatHighColors = @{
    Bg = '#000000'; Text = '#48C996'; Dim = '#3A9E78'; Line = '#17604A'; Frame = '#2A8462'
    Red = '#FF2A40'; Hot = '#C8FAE4'; Brand = '#4DA843'; Dots = '#5D6862'
}
$script:DebloatHighMotions = @('LIVE', 'CALM', 'OFF')

# -----------------------------------------------------------------------------
# Pure helpers (no window needed; tested in tests\Test-GuiHigh.ps1)
# -----------------------------------------------------------------------------

function Get-DebloatHighTabLabel {
    param([Parameter(Mandatory)][string]$Category)
    switch ($Category) {
        'Ads & Tips'     { return 'ADS' }
        'AI & Copilot'   { return 'AI' }
        'Start & Search' { return 'START' }
        'Windows Update' { return 'UPDATE' }
        default          { return $Category.ToUpper() }
    }
}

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
        Key       = ([string]$Tweak.Name).ToUpper()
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

function Get-DebloatHighStats {
    param([object[]]$Tweaks, [hashtable]$Status = @{}, [string[]]$SelectedIds = @())
    $s = [ordered]@{
        Total = @($Tweaks).Count; Applied = 0; NotApplied = 0; Partial = 0; Unknown = 0
        NotApplicable = 0; Checking = 0; Selected = 0; SelectedAdvanced = 0
    }
    foreach ($t in $Tweaks) {
        $st = $Status[$t.Id]
        if (-not $st) { $s.Checking++; continue }
        switch ($st.State) {
            'Applied'       { $s.Applied++ }
            'NotApplied'    { $s.NotApplied++ }
            'Partial'       { $s.Partial++ }
            'NotApplicable' { $s.NotApplicable++ }
            default         { $s.Unknown++ }
        }
    }
    foreach ($id in @($SelectedIds | Where-Object { $_ })) {
        $t = @($Tweaks | Where-Object { $_.Id -eq $id }) | Select-Object -First 1
        if (-not $t) { continue }
        $s.Selected++
        if ($t.Risk -eq 'Advanced') { $s.SelectedAdvanced++ }
    }
    return $s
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

# ---- radar: one blip per item; rings are categories (the last category inside, the first outside)

function Get-DebloatHighBlipLayout {
    param([object[]]$Tweaks, [string[]]$Categories)
    $out = New-Object System.Collections.Generic.List[object]
    $n = $Categories.Count
    for ($k = 0; $k -lt $n; $k++) {
        $cat = $Categories[$n - 1 - $k]
        $items = @($Tweaks | Where-Object { $_.Category -eq $cat })
        for ($i = 0; $i -lt $items.Count; $i++) {
            $deg = 180.0
            if ($items.Count -gt 1) { $deg = 30.0 + $i * 300.0 / ($items.Count - 1) }
            $out.Add(@{ Id = $items[$i].Id; Ring = $k; Degrees = $deg })
        }
    }
    return $out.ToArray()
}

function Get-DebloatHighRingRadius {
    param([int]$Ring, [int]$Rings, [double]$Radius)
    if ($Rings -le 1) { return $Radius * 0.6 }
    return $Radius * (0.30 + 0.66 * $Ring / ($Rings - 1))
}

function Get-DebloatHighWedgeAlpha {
    # Light of the sweep wedge at s (0 = at the arm, 1 = 80 degrees behind).
    param([double]$S, [double]$Edge = 0.42, [double]$Mid = 0.10)
    if ($S -le 0.45) { return $Edge + ($Mid - $Edge) * ($S / 0.45) }
    return $Mid * [Math]::Max(0.0, 1 - ($S - 0.45) / 0.55)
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
    Invoke-DebloatGuiAction -Action $Action      # Light window's confirmation and job
    if ($script:Gui.Busy) { Start-DebloatHighPump }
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

function Show-DebloatGuiHigh {
    param(
        [Parameter(Mandatory)][string[]]$Sources,
        [switch]$Preview,
        [string]$Motion = '',
        [scriptblock]$OnReady       # optional, run once after the first scan (used for screenshots)
    )
    $win = New-DebloatHighWindow
    Initialize-DebloatHighWindow -Window $win -Sources $Sources -Preview ([bool]$Preview) -Motion $Motion
    if ($OnReady) { $script:GuiHigh.OnReady = $OnReady }
    [void]$win.ShowDialog()
    Stop-DebloatHighMotion
    if ($script:GuiHigh.Timer) { $script:GuiHigh.Timer.Stop() }
}

function New-DebloatHighWindow {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

    # Double-quoted here-string like Gui.ps1: the XAML must never contain a dollar sign or a backtick.
    [xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Windows Debloat HIGH" Width="1280" Height="880" MinWidth="1080" MinHeight="700"
        WindowStartupLocation="CenterScreen" Background="#000000" Foreground="#48C996"
        FontFamily="Consolas" FontSize="13" UseLayoutRounding="True" SnapsToDevicePixels="True"
        TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <Style TargetType="ToolTip">
      <Setter Property="Background" Value="#000000"/>
      <Setter Property="Foreground" Value="#48C996"/>
      <Setter Property="BorderBrush" Value="#48C996"/>
      <Setter Property="FontFamily" Value="Consolas"/>
      <Setter Property="FontSize" Value="12"/>
    </Style>

    <Style TargetType="Button">
      <Setter Property="Foreground" Value="#48C996"/>
      <Setter Property="Background" Value="#E6000000"/>
      <Setter Property="BorderBrush" Value="#2A8462"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Padding" Value="12,6"/>
      <Setter Property="Margin" Value="0,0,8,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="1" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#C8FAE4"/></Trigger>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#C8FAE4"/></Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="b" Property="Background" Value="#48C996"/>
                <Setter Property="Foreground" Value="#000000"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.35"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Primary" TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">
      <Setter Property="Background" Value="#4DA843"/>
      <Setter Property="BorderBrush" Value="#4DA843"/>
      <Setter Property="Foreground" Value="#000000"/>
      <Setter Property="FontSize" Value="18"/>
      <Setter Property="Padding" Value="20,7"/>
    </Style>

    <Style x:Key="Tab" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#48C996"/>
      <Setter Property="FontSize" Value="15"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" Background="Transparent" Padding="2,7">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#2248C996"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="b" Property="Background" Value="#48C996"/>
                <Setter Property="Foreground" Value="#000000"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="TabRed" TargetType="RadioButton" BasedOn="{StaticResource Tab}">
      <Setter Property="Foreground" Value="#FF2A40"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" Background="Transparent" Padding="2,7">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#33FF2A40"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="b" Property="Background" Value="#FF2A40"/>
                <Setter Property="Foreground" Value="#000000"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="CheckBox">
      <Setter Property="Foreground" Value="#48C996"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <StackPanel Orientation="Horizontal" Background="Transparent">
              <Border x:Name="box" Width="15" Height="15" BorderBrush="#2A8462" BorderThickness="1" Background="#000000" VerticalAlignment="Center">
                <Rectangle x:Name="mark" Margin="3" Fill="#48C996" Visibility="Collapsed"/>
              </Border>
              <ContentPresenter x:Name="cp" Margin="8,0,0,0" VerticalAlignment="Center"/>
            </StackPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="mark" Property="Visibility" Value="Visible"/>
                <Setter TargetName="box" Property="BorderBrush" Value="#48C996"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="box" Property="BorderBrush" Value="#C8FAE4"/></Trigger>
              <Trigger Property="Content" Value="{x:Null}"><Setter TargetName="cp" Property="Margin" Value="0"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.35"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="TextBox">
      <Setter Property="Background" Value="#000000"/>
      <Setter Property="Foreground" Value="#C8FAE4"/>
      <Setter Property="BorderBrush" Value="#2A8462"/>
      <Setter Property="CaretBrush" Value="#48C996"/>
      <Setter Property="SelectionBrush" Value="#48C996"/>
      <Setter Property="Padding" Value="6,4"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TextBox">
            <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1">
              <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#48C996"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="10"/>
      <Setter Property="MinWidth" Value="10"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Border Background="#99000000" BorderBrush="#17604A" BorderThickness="1,0,0,0">
              <Track x:Name="PART_Track" IsDirectionReversed="True">
                <Track.Thumb>
                  <Thumb>
                    <Thumb.Template>
                      <ControlTemplate TargetType="Thumb"><Rectangle Fill="#2A8462" Margin="2,0,1,0"/></ControlTemplate>
                    </Thumb.Template>
                  </Thumb>
                </Track.Thumb>
              </Track>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ProgressBar">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ProgressBar">
            <Border BorderBrush="#2A8462" BorderThickness="1" Background="#000000">
              <Grid>
                <Rectangle x:Name="PART_Track"/>
                <Rectangle x:Name="PART_Indicator" Fill="#48C996" HorizontalAlignment="Left" Margin="1"/>
              </Grid>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="LogItem" TargetType="ListBoxItem">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <ContentPresenter Margin="2,0"/>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <!-- BIOS panel: 85 percent black, a double frame, a soft phosphor glow and :: TITLE :: on the top line -->
    <Style x:Key="Panel" TargetType="HeaderedContentControl">
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Padding" Value="14,18,14,12"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="HeaderedContentControl">
            <Grid x:Name="root" Margin="5,15,5,5">
              <Border Margin="-5" BorderThickness="1" BorderBrush="#0848C996"/>
              <Border Margin="-4" BorderThickness="1" BorderBrush="#1048C996"/>
              <Border Margin="-3" BorderThickness="1" BorderBrush="#1A48C996"/>
              <Border Margin="-2" BorderThickness="1" BorderBrush="#2648C996"/>
              <Border Margin="-1" BorderThickness="1" BorderBrush="#3848C996"/>
              <Border x:Name="outer" Background="#D9000000" BorderThickness="1" BorderBrush="#2A8462">
                <Border x:Name="inner" Margin="2" BorderThickness="1" BorderBrush="#2A8462" Padding="{TemplateBinding Padding}">
                  <Border.Background>
                    <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                      <GradientStop Color="#1048C996" Offset="0"/>
                      <GradientStop Color="#0048C996" Offset="0.18"/>
                      <GradientStop Color="#0048C996" Offset="0.85"/>
                      <GradientStop Color="#0C48C996" Offset="1"/>
                    </LinearGradientBrush>
                  </Border.Background>
                  <ContentPresenter/>
                </Border>
              </Border>
              <Border x:Name="hdr" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="12,-13,0,0" Background="#000000" Padding="5,0">
                <TextBlock x:Name="title" Text="{Binding Header, RelativeSource={RelativeSource TemplatedParent}}"
                           FontSize="19" FontWeight="Bold" Foreground="#48C996">
                  <TextBlock.Effect><DropShadowEffect Color="#48C996" BlurRadius="10" ShadowDepth="0" Opacity="0.75"/></TextBlock.Effect>
                </TextBlock>
              </Border>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="Header" Value="{x:Null}">
                <Setter TargetName="hdr" Property="Visibility" Value="Collapsed"/>
                <Setter TargetName="root" Property="Margin" Value="5"/>
              </Trigger>
              <Trigger Property="Tag" Value="red">
                <Setter TargetName="outer" Property="BorderBrush" Value="#FF2A40"/>
                <Setter TargetName="inner" Property="BorderBrush" Value="#FF2A40"/>
                <Setter TargetName="title" Property="Foreground" Value="#FF2A40"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Grid x:Name="Root" Background="#000000">
    <!-- The living background: nebula, far rings, glyphs, the radar dial and its sweep (built in code) -->
    <Canvas x:Name="Backdrop" IsHitTestVisible="False" ClipToBounds="True"/>

    <!-- The panels. Cached as one bitmap, so the moving background under them costs almost nothing. -->
    <Grid x:Name="Panels" Margin="18,6,18,12">
      <Grid.RowDefinitions>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="*"/>
        <RowDefinition Height="Auto"/>
      </Grid.RowDefinitions>

      <!-- Header -->
      <HeaderedContentControl Grid.Row="0" Style="{StaticResource Panel}" Padding="16,4,8,4">
        <DockPanel LastChildFill="False">
          <TextBlock DockPanel.Dock="Left" Text="WINDOWS DEBLOAT" FontSize="34" FontWeight="Bold" Foreground="#5FE0AC" VerticalAlignment="Center">
            <TextBlock.Effect><DropShadowEffect Color="#48C996" BlurRadius="18" ShadowDepth="0" Opacity="0.95"/></TextBlock.Effect>
          </TextBlock>
          <TextBlock DockPanel.Dock="Left" Text="MODE: HIGH" FontSize="17" FontWeight="Bold" Margin="30,4,0,0" VerticalAlignment="Center"/>
          <TextBlock x:Name="VersionText" DockPanel.Dock="Left" FontSize="17" FontWeight="Bold" Margin="22,4,0,0" VerticalAlignment="Center"/>
          <Border x:Name="ModeChip" DockPanel.Dock="Left" Margin="22,4,0,0" BorderBrush="#48C996" BorderThickness="1" Padding="8,2" VerticalAlignment="Center">
            <TextBlock x:Name="ModeText" FontSize="15" FontWeight="Bold"/>
          </Border>
          <Button x:Name="MotionButton" DockPanel.Dock="Right" Margin="10,0,0,0" FontSize="15"
                  ToolTip="Background motion: LIVE, CALM (half speed) or OFF. It always stops while the window is minimized."/>
          <TextBlock x:Name="WindowsText" DockPanel.Dock="Right" FontSize="13" Foreground="#3A9E78" VerticalAlignment="Center" Margin="0,4,8,0"/>
        </DockPanel>
      </HeaderedContentControl>

      <!-- Status + log | radar -->
      <Grid Grid.Row="1" Margin="0,4,0,0">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="12"/>
          <ColumnDefinition x:Name="RadarCol" Width="440"/>
        </Grid.ColumnDefinitions>
        <StackPanel Grid.Column="0">
          <HeaderedContentControl Header=":: STATUS ::" Style="{StaticResource Panel}" Padding="14,18,10,10">
            <StackPanel>
              <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
                <TextBlock Text="BANK 1" Width="66" Foreground="#3A9E78" VerticalAlignment="Center"/>
                <Border x:Name="ChipApplied" Background="#48C996" Padding="8,1" Margin="0,0,16,0">
                  <TextBlock x:Name="ChipAppliedText" Foreground="#000000" FontSize="16" FontWeight="Bold"/>
                </Border>
                <TextBlock x:Name="StatNotApplied" FontSize="16" FontWeight="Bold" Margin="0,0,16,0" VerticalAlignment="Center"/>
                <TextBlock x:Name="StatPartial" FontSize="16" FontWeight="Bold" Margin="0,0,16,0" VerticalAlignment="Center"/>
                <Border x:Name="ChipUnknown" Padding="8,1">
                  <TextBlock x:Name="ChipUnknownText" FontSize="16" FontWeight="Bold"/>
                </Border>
              </StackPanel>
              <StackPanel Orientation="Horizontal" Margin="0,0,0,12">
                <TextBlock Text="BANK 2" Width="66" Foreground="#3A9E78" VerticalAlignment="Center"/>
                <Border x:Name="ChipSelected" Padding="8,1" Margin="0,0,16,0">
                  <TextBlock x:Name="ChipSelectedText" FontSize="16" FontWeight="Bold"/>
                </Border>
                <Border x:Name="ChipAdvanced" Padding="8,1" Margin="0,0,16,0">
                  <TextBlock x:Name="ChipAdvancedText" FontSize="16" FontWeight="Bold"/>
                </Border>
                <TextBlock x:Name="StatTotal" FontSize="16" FontWeight="Bold" Foreground="#3A9E78" VerticalAlignment="Center"/>
              </StackPanel>
              <WrapPanel>
                <Button x:Name="PresetMinimal" Content="MINIMAL" Margin="0,0,8,4" ToolTip="Privacy, ads and tips only. Nothing is uninstalled."/>
                <Button x:Name="PresetRecommended" Content="RECOMMENDED" Margin="0,0,8,4" ToolTip="Minimal plus preinstalled junk apps, Copilot, Bing in Start and Widgets."/>
                <Button x:Name="PresetEverything" Content="EVERYTHING" Margin="0,0,8,4" ToolTip="Recommended plus apps some people use. Never includes Advanced items."/>
                <Button x:Name="ClearSelection" Content="CLEAR" Margin="0,0,8,4"/>
                <Button x:Name="RefreshButton" Content="RESCAN (F5)" Margin="0,0,0,4" ToolTip="Check the state of every item again (read-only)."/>
              </WrapPanel>
            </StackPanel>
          </HeaderedContentControl>
          <HeaderedContentControl x:Name="SafetyBox" Header=":: SAFETY ::" Style="{StaticResource Panel}" Padding="14,16,14,8" Margin="0,2,0,0">
            <UniformGrid x:Name="SafetyPanel" Columns="2"/>
          </HeaderedContentControl>
        </StackPanel>

        <!-- The port onto the radar: the dial itself is drawn by the background, right under this spot -->
        <Grid x:Name="RadarPort" Grid.Column="2" Margin="0,16,2,6" MinHeight="256" Background="Transparent"
              ToolTip="Every item is one blip. Rings, inside out: Windows Update ... Apps. Lit = applied, dim = not applied, ringed = ticked, red = could not be read.">
          <Path Data="M0,26 L0,0 26,0" Stroke="#2A8462" StrokeThickness="2" HorizontalAlignment="Left" VerticalAlignment="Top"/>
          <Path Data="M0,0 L26,0 26,26" Stroke="#2A8462" StrokeThickness="2" HorizontalAlignment="Right" VerticalAlignment="Top"/>
          <Border VerticalAlignment="Bottom" Height="28" Background="#EB000000" BorderBrush="#2A8462" BorderThickness="1">
            <DockPanel Margin="10,0">
              <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
                <TextBlock Text="LIT = APPLIED  " FontSize="11" Foreground="#3A9E78"/>
                <TextBlock Text="RED = UNKNOWN" FontSize="11" Foreground="#FF2A40"/>
              </StackPanel>
              <TextBlock x:Name="RadarCaption" Text="RINGS: UPDATE (IN) .. APPS (OUT)" FontSize="11" Foreground="#3A9E78" VerticalAlignment="Center"/>
            </DockPanel>
          </Border>
        </Grid>
      </Grid>

      <!-- View tabs -->
      <HeaderedContentControl Grid.Row="2" Style="{StaticResource Panel}" Padding="2" Margin="0,2,0,0">
        <UniformGrid x:Name="TabBar" Rows="1"/>
      </HeaderedContentControl>

      <!-- Items | item detail + safety -->
      <Grid Grid.Row="3" Margin="0,2,0,0">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="12"/>
          <ColumnDefinition Width="350"/>
        </Grid.ColumnDefinitions>
        <HeaderedContentControl x:Name="ItemsBox" Grid.Column="0" Header=":: ITEMS // ALL ::" Style="{StaticResource Panel}" Padding="10,18,2,8">
          <DockPanel>
            <Grid DockPanel.Dock="Top" Margin="4,0,12,8">
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="*"/>
              </Grid.ColumnDefinitions>
              <TextBlock Text="FIND&gt;" FontWeight="Bold" VerticalAlignment="Center" Margin="0,0,8,0"/>
              <Grid Grid.Column="1">
                <TextBox x:Name="SearchBox"/>
                <TextBlock x:Name="SearchHint" Text="type to filter the list" Foreground="#2A8462" Margin="9,0,0,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
              </Grid>
            </Grid>
            <Border x:Name="AdvancedBanner" DockPanel.Dock="Top" BorderBrush="#FF2A40" BorderThickness="1" Background="#1AFF2A40" Padding="10,6" Margin="4,0,12,8" Visibility="Collapsed">
              <TextBlock TextWrapping="Wrap" Foreground="#FF2A40"
                         Text="! ADVANCED: these settings change how Windows updates itself. Presets never pick them. Without updates your PC misses security fixes, so check for updates yourself and undo these when you want updates back."/>
            </Border>
            <ScrollViewer x:Name="ItemScroll" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
              <StackPanel x:Name="ItemPanel" Margin="0,0,10,0"/>
            </ScrollViewer>
          </DockPanel>
        </HeaderedContentControl>
        <DockPanel Grid.Column="2">
          <HeaderedContentControl DockPanel.Dock="Bottom" Header=":: LOG ::" Style="{StaticResource Panel}" Padding="10,16,2,6" Margin="0,2,0,0">
            <ListBox x:Name="LogList" Height="104" Background="Transparent" BorderThickness="0" FontSize="12" Foreground="#3A9E78"
                     ItemContainerStyle="{StaticResource LogItem}" ScrollViewer.HorizontalScrollBarVisibility="Disabled"/>
          </HeaderedContentControl>
          <HeaderedContentControl x:Name="DetailBox" Header=":: ITEM ::" Style="{StaticResource Panel}" Padding="12,16,12,8">
            <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
              <StackPanel x:Name="DetailPanel" Margin="0,0,4,0">
                <TextBlock x:Name="DetailTitle" Text="POINT AT AN ITEM" FontSize="15" FontWeight="Bold" TextWrapping="Wrap" Foreground="#C8FAE4" Margin="0,0,0,6"/>
                <StackPanel x:Name="DetailRows"/>
                <TextBlock x:Name="DetailText" TextWrapping="Wrap" Foreground="#3A9E78" Margin="0,6,0,0"/>
                <TextBlock x:Name="DetailWarn" TextWrapping="Wrap" Foreground="#FF2A40" Margin="0,6,0,0"/>
              </StackPanel>
            </ScrollViewer>
          </HeaderedContentControl>
        </DockPanel>
      </Grid>

      <!-- Footer -->
      <HeaderedContentControl Grid.Row="4" Style="{StaticResource Panel}" Padding="12,7,8,7" Margin="0,2,0,0">
        <DockPanel>
          <StackPanel Orientation="Horizontal" DockPanel.Dock="Left" VerticalAlignment="Center">
            <CheckBox x:Name="RestorePointCheck" Content="RESTORE POINT FIRST" IsChecked="True" Margin="0,0,16,0"/>
            <CheckBox x:Name="ExplorerCheck" Content="RESTART EXPLORER IF NEEDED" IsChecked="True" Margin="0,0,16,0"/>
            <Button x:Name="SaveButton" Content="SAVE" ToolTip="Save the ticked items to a small JSON file."/>
            <Button x:Name="LoadButton" Content="LOAD" ToolTip="Tick the items from a saved JSON file."/>
          </StackPanel>
          <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
            <TextBlock x:Name="ProgressText" Foreground="#3A9E78" VerticalAlignment="Center" Margin="0,0,10,0" MaxWidth="200" TextTrimming="CharacterEllipsis"/>
            <ProgressBar x:Name="Progress" Width="120" Height="10" Margin="0,0,12,0"/>
            <TextBlock x:Name="SelectedText" Foreground="#3A9E78" VerticalAlignment="Center" Margin="0,0,12,0"/>
            <Button x:Name="UndoButton" Content="UNDO SELECTED" FontSize="15"/>
            <Button x:Name="ApplyButton" Content="APPLY SELECTED" Style="{StaticResource Primary}" Margin="0"/>
          </StackPanel>
        </DockPanel>
      </HeaderedContentControl>
    </Grid>

    <!-- CRT: scanlines, vignette, a slow roll band. Never takes clicks. -->
    <Rectangle IsHitTestVisible="False">
      <Rectangle.Fill>
        <DrawingBrush TileMode="Tile" Viewport="0,0,4,3" ViewportUnits="Absolute" Stretch="None">
          <DrawingBrush.Drawing>
            <DrawingGroup>
              <GeometryDrawing Brush="#00000000" Geometry="M0,0 H4 V3 H0 Z"/>
              <GeometryDrawing Brush="#38000000" Geometry="M0,2 H4 V3 H0 Z"/>
            </DrawingGroup>
          </DrawingBrush.Drawing>
        </DrawingBrush>
      </Rectangle.Fill>
    </Rectangle>
    <Rectangle IsHitTestVisible="False">
      <Rectangle.Fill>
        <RadialGradientBrush Center="0.6,0.35" GradientOrigin="0.6,0.35" RadiusX="0.9" RadiusY="0.85">
          <GradientStop Color="#00000000" Offset="0.6"/>
          <GradientStop Color="#66000000" Offset="1"/>
        </RadialGradientBrush>
      </Rectangle.Fill>
    </Rectangle>
    <Canvas x:Name="Overlay" IsHitTestVisible="False" ClipToBounds="True"/>
  </Grid>
</Window>
"@

    return [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
}

# Every named element. The first group is what Gui.ps1's helpers expect to find.
$script:DebloatHighNames = @(
    'VersionText', 'WindowsText', 'PresetMinimal', 'PresetRecommended', 'PresetEverything', 'ClearSelection',
    'SearchBox', 'SearchHint', 'RefreshButton', 'AdvancedBanner', 'ItemPanel', 'LogList', 'RestorePointCheck',
    'ExplorerCheck', 'SaveButton', 'LoadButton', 'ProgressText', 'Progress', 'SelectedText', 'UndoButton', 'ApplyButton',
    'Root', 'Backdrop', 'Panels', 'Overlay', 'ModeChip', 'ModeText', 'MotionButton', 'ChipApplied', 'ChipAppliedText',
    'StatNotApplied', 'StatPartial', 'ChipUnknown', 'ChipUnknownText', 'ChipSelected', 'ChipSelectedText', 'ChipAdvanced',
    'ChipAdvancedText', 'StatTotal', 'RadarPort', 'RadarCaption', 'TabBar', 'ItemsBox', 'ItemScroll', 'SafetyPanel',
    'DetailBox', 'DetailTitle', 'DetailRows', 'DetailText', 'DetailWarn', 'SafetyBox', 'RadarCol'
)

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

function New-DebloatHighDotRow {
    # KEY ........ VALUE  (grey dots, value red when it needs attention)
    param([string]$Key, [string]$Value = '', [bool]$Alert = $false)
    $c = $script:DebloatHighColors
    $g = [System.Windows.Controls.Grid]::new()
    $g.Margin = '0,1,0,1'
    foreach ($w in 'Auto', '*', 'Auto') {
        $cd = [System.Windows.Controls.ColumnDefinition]::new()
        if ($w -eq '*') { $cd.Width = New-Object System.Windows.GridLength(1, 'Star') } else { $cd.Width = [System.Windows.GridLength]::Auto }
        $g.ColumnDefinitions.Add($cd)
    }
    $k = [System.Windows.Controls.TextBlock]::new()
    $k.Text = $Key
    $d = [System.Windows.Controls.TextBlock]::new()
    $d.Text = '.' * 120
    $d.Foreground = Get-DebloatHighBrush $c.Dots
    $d.Margin = '6,0,6,0'
    $d.ClipToBounds = $true
    $v = [System.Windows.Controls.TextBlock]::new()
    $v.Text = $Value
    $v.Foreground = Get-DebloatHighToneBrush $(if ($Alert) { 'Alert' } else { 'Good' })
    [System.Windows.Controls.Grid]::SetColumn($d, 1)
    [System.Windows.Controls.Grid]::SetColumn($v, 2)
    foreach ($e in $k, $d, $v) { [void]$g.Children.Add($e) }
    return @{ Element = $g; Value = $v }
}

function Initialize-DebloatHighWindow {
    param($Window, [string[]]$Sources, [bool]$Preview, [string]$Motion = '')
    $win = $Window
    $ui = @{}
    foreach ($n in $script:DebloatHighNames) { $ui[$n] = $win.FindName($n) }

    # Same shape as the Light window's state, so Gui.ps1's helpers work on this window too.
    $script:Gui = @{
        Window   = $win
        Ui       = $ui
        Rows     = [ordered]@{}
        Status   = @{}
        Queue    = New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
        Sources  = $Sources
        Job      = $null
        Busy     = $false
        Category = 'All'
    }
    $c = $script:DebloatHighColors
    $script:GuiHigh = @{
        Preview  = $Preview
        Brushes  = @{}
        LogLines = New-Object System.Collections.Generic.List[string]
        Timer    = $null
        OnReady  = $null
        Clocks   = New-Object System.Collections.Generic.List[object]
        Specs    = New-Object System.Collections.Generic.List[object]
        Fps      = 0
        Sim      = 0.0
        RootClock = $null
        Blips    = @{}
        Dial     = @{ X = -1; Y = -1; R = -1 }
    }

    # Brushes the Light helpers look up by name (log levels and item states).
    $script:Gui.Brush = @{}
    foreach ($pair in @(
        @('Info', $c.Dim), @('Success', $c.Text), @('Warn', $c.Red), @('Error', $c.Red), @('Header', $c.Hot),
        @('Applied', $c.Text), @('NotApplied', $c.Dim), @('Partial', $c.Hot), @('Unknown', $c.Red),
        @('NotApplicable', $c.Line), @('Text', $c.Text), @('Muted', $c.Dim))) {
        $script:Gui.Brush[$pair[0]] = Get-DebloatHighBrush $pair[1]
    }

    # Fit small screens (e.g. 1366 x 768 laptops).
    $wa = [System.Windows.SystemParameters]::WorkArea
    if ($win.Height -gt $wa.Height - 10) { $win.Height = [Math]::Max($win.MinHeight, $wa.Height - 10) }
    if ($win.Width -gt $wa.Width - 10) { $win.Width = [Math]::Max($win.MinWidth, $wa.Width - 10) }

    # ---- header --------------------------------------------------------------
    $ui.VersionText.Text = "V$script:DebloatVersion"
    if ($Preview) {
        $ui.WindowsText.Text = 'WINDOWS 11 (PREVIEW)'
        $ui.ModeChip.Background = Get-DebloatHighBrush $c.Text
        $ui.ModeText.Text = 'PREVIEW // CHANGES NOTHING'
        $ui.ModeText.Foreground = Get-DebloatHighBrush $c.Bg
        $win.Title = 'Windows Debloat HIGH - preview'
    } else {
        $info = Get-DebloatWindowsInfo
        $ui.WindowsText.Text = ("$($info.ProductName) $($info.DisplayVersion) / BUILD $($info.Build)").ToUpper()
        if (Test-DebloatAdmin) { $ui.ModeText.Text = 'ADMIN' }
        else {
            $ui.ModeChip.BorderBrush = Get-DebloatHighBrush $c.Red
            $ui.ModeText.Text = 'VIEW ONLY'
            $ui.ModeText.Foreground = Get-DebloatHighBrush $c.Red
        }
    }

    # ---- item rows --------------------------------------------------------------
    foreach ($t in Get-DebloatTweaks) { New-DebloatHighItemRow $t }

    # ---- detail + safety panels ---------------------------------------------------
    $script:GuiHigh.Detail = [ordered]@{}
    foreach ($k in 'ID', 'CATEGORY', 'RISK', 'PRESET', 'STATE', 'UNDO', 'AFTER') {
        $dr = New-DebloatHighDotRow -Key $k -Value '-'
        [void]$ui.DetailRows.Children.Add($dr.Element)
        $script:GuiHigh.Detail[$k] = $dr.Value
    }
    $safety = @(
        @('PICKED AT START', 'NOTHING'), @('CHANGES HAPPEN', 'ONLY ON APPLY'), @('RESTORE POINT', 'BEFORE APPLY'),
        @('UNDO', 'EVERY ITEM'), @('PRESETS PICK', 'NO ADVANCED'))
    foreach ($s in $safety) {
        $e = (New-DebloatHighDotRow -Key $s[0] -Value $s[1]).Element
        $e.Margin = '0,1,22,1'
        [void]$ui.SafetyPanel.Children.Add($e)
    }
    if ($Preview) {
        $e = (New-DebloatHighDotRow -Key 'THIS WINDOW' -Value 'PREVIEW, APPLY OFF' -Alert $true).Element
        $e.Margin = '0,1,22,1'
        [void]$ui.SafetyPanel.Children.Add($e)
    }

    # ---- tabs -----------------------------------------------------------------------
    $tabs = @('All') + @($script:DebloatCategories) + @('Selected')
    foreach ($cat in $tabs) {
        $rb = [System.Windows.Controls.RadioButton]::new()
        $rb.GroupName = 'DebloatHighTabs'
        $rb.Tag = $cat
        $rb.ToolTip = $cat
        if ($cat -eq 'Windows Update') { $rb.Style = $win.FindResource('TabRed') } else { $rb.Style = $win.FindResource('Tab') }
        $rb.Content = Get-DebloatHighTabLabel $cat
        if ($cat -eq 'All') { $rb.IsChecked = $true }
        $rb.Add_Checked({
            param($s, $e)
            $cat = [string]$s.Tag
            $script:Gui.Category = $cat
            Update-DebloatGuiFilter
            $script:Gui.Ui.ItemsBox.Header = ':: ITEMS // ' + $cat.ToUpper() + ' ::'
            if ($cat -eq 'Windows Update') { $script:Gui.Ui.ItemsBox.Tag = 'red' } else { $script:Gui.Ui.ItemsBox.Tag = $null }
            $script:Gui.Ui.ItemScroll.ScrollToTop()
        })
        [void]$ui.TabBar.Children.Add($rb)
    }
    $ui.SearchBox.Add_TextChanged({
        if ($script:Gui.Ui.SearchBox.Text) { $script:Gui.Ui.SearchHint.Visibility = 'Collapsed' }
        else { $script:Gui.Ui.SearchHint.Visibility = 'Visible' }
        Update-DebloatGuiFilter
    })

    # ---- buttons (presets, save and load are the Light window's own helpers) -------------
    $ui.PresetMinimal.Add_Click({ Select-DebloatGuiPreset 'Minimal'; Update-DebloatHighStats })
    $ui.PresetRecommended.Add_Click({ Select-DebloatGuiPreset 'Recommended'; Update-DebloatHighStats })
    $ui.PresetEverything.Add_Click({ Select-DebloatGuiPreset 'Everything'; Update-DebloatHighStats })
    $ui.ClearSelection.Add_Click({
        foreach ($r in $script:Gui.Rows.Values) { $r.Check.IsChecked = $false }
        Update-DebloatGuiCount
        Update-DebloatHighStats
    })
    $ui.RefreshButton.Add_Click({ [void](Start-DebloatHighScan) })
    $ui.ApplyButton.Add_Click({ [void](Invoke-DebloatHighAction -Action 'Apply') })
    $ui.UndoButton.Add_Click({ [void](Invoke-DebloatHighAction -Action 'Undo') })
    $ui.SaveButton.Add_Click({ Save-DebloatGuiSelection })
    $ui.LoadButton.Add_Click({ Import-DebloatGuiSelection; Update-DebloatHighStats })
    $ui.MotionButton.Add_Click({
        [void](Step-DebloatHighMotion $script:GuiHigh.Motion)
        Update-DebloatHighMotion
    })
    $win.Add_KeyDown({
        param($s, $e)
        if ($e.Key -eq 'F5') { [void](Start-DebloatHighScan); $e.Handled = $true }
    })

    if ($Preview) {
        foreach ($b in $ui.ApplyButton, $ui.UndoButton) { $b.IsEnabled = $false }
        $ui.ApplyButton.Content = 'APPLY: OFF IN PREVIEW'
        $ui.ApplyButton.ToolTip = 'Preview mode: Apply and Undo are turned off. Nothing on this PC can change.'
    } elseif (-not (Test-DebloatAdmin)) {
        $ui.ApplyButton.IsEnabled = $false
        $ui.UndoButton.IsEnabled = $false
    }

    # ---- queue pump: only runs while a background job is working ------------------------
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromMilliseconds(120)
    $timer.Add_Tick({ Receive-DebloatHighEvents })
    $script:GuiHigh.Timer = $timer

    # ---- motion -------------------------------------------------------------------------
    $reduce = -not [System.Windows.SystemParameters]::ClientAreaAnimation
    $software = (([System.Windows.Media.RenderCapability]::Tier -shr 16) -eq 0)
    $script:GuiHigh.Motion = New-DebloatHighMotion -Mode $Motion -Reduce $reduce -Software $software
    $script:GuiHigh.Software = $software
    $ui.MotionButton.Content = 'MOTION: ' + (Get-DebloatHighMotionLabel $script:GuiHigh.Motion)

    # ---- background ---------------------------------------------------------------------
    $ui.Panels.CacheMode = [System.Windows.Media.BitmapCache]::new()
    Initialize-DebloatHighBackdrop
    $win.Add_LayoutUpdated({ Update-DebloatHighDialPlace })
    $ui.Root.Add_SizeChanged({
        # Short windows: the SAFETY summary makes room for the item list.
        $u = $script:Gui.Ui
        if ($u.Root.ActualHeight -lt 800) { $u.SafetyBox.Visibility = 'Collapsed'; $u.LogList.Height = 66; $u.RadarPort.MinHeight = 210 }
        else { $u.SafetyBox.Visibility = 'Visible'; $u.LogList.Height = 104; $u.RadarPort.MinHeight = 256 }
        # Narrow windows: a smaller radar for the status chips; the Windows name and the second
        # 'n selected' (it is also in BANK 2) make room, so no text is cut off.
        $narrow = $u.Root.ActualWidth -lt 1200
        $u.RadarCol.Width = New-Object System.Windows.GridLength $(if ($narrow) { 390 } else { 440 })
        $u.WindowsText.Visibility = $(if ($narrow) { 'Collapsed' } else { 'Visible' })
        $u.SelectedText.Visibility = $(if ($narrow) { 'Collapsed' } else { 'Visible' })
        $u.Progress.Width = $(if ($narrow) { 56 } else { 120 })
    })
    $win.Add_StateChanged({ Update-DebloatHighMotion })
    $win.Add_IsVisibleChanged({ Update-DebloatHighMotion })

    $win.Add_Closing({
        param($s, $e)
        if ($script:Gui.Busy) {
            $answer = [System.Windows.MessageBox]::Show('Changes are still being made. Closing now can leave an item half done. Close anyway?', 'Windows Debloat', 'YesNo', 'Warning')
            if ($answer -ne 'Yes') { $e.Cancel = $true }
        }
    })

    Add-DebloatHighLog -Level 'Header' -Text "Windows Debloat v$script:DebloatVersion HIGH - nothing is changed until you press Apply."
    if ($Preview) { Add-DebloatHighLog -Level 'Info' -Text 'Preview mode: made-up states. Apply and Undo are off.' }
    else { Add-DebloatHighLog -Level 'Info' -Text "Backups and logs: $script:DebloatDataDir" }
    if ($reduce) { Add-DebloatHighLog -Level 'Info' -Text 'Windows animations are off, so the background is paused. Press MOTION to start it.' }
    elseif ($software -and -not $Motion) { Add-DebloatHighLog -Level 'Info' -Text 'No graphics acceleration found, so motion starts CALM.' }
    Update-DebloatGuiCount
    Update-DebloatHighStats

    $win.Add_ContentRendered({
        Update-DebloatHighDialPlace
        Update-DebloatHighMotion
        [void](Start-DebloatHighScan)
        if ($script:GuiHigh.OnReady) { & $script:GuiHigh.OnReady $script:Gui.Window }
    })
}

function New-DebloatHighItemRow {
    param($Tweak)
    $c = $script:DebloatHighColors
    $t = $Tweak
    $row = [System.Windows.Controls.Border]::new()
    $row.Background = [System.Windows.Media.Brushes]::Transparent
    $row.BorderBrush = [System.Windows.Media.Brushes]::Transparent
    $row.BorderThickness = '2,0,0,0'
    $row.Padding = '6,5,4,6'
    $row.Margin = '0,0,0,2'
    $row.Cursor = 'Hand'
    $row.Tag = $t.Id

    $grid = [System.Windows.Controls.Grid]::new()
    foreach ($w in 26, 'Auto', '*', 92, 150) {
        $cd = [System.Windows.Controls.ColumnDefinition]::new()
        if ($w -eq '*') { $cd.Width = New-Object System.Windows.GridLength(1, 'Star') }
        elseif ($w -eq 'Auto') { $cd.Width = [System.Windows.GridLength]::Auto }
        else { $cd.Width = New-Object System.Windows.GridLength($w) }
        $grid.ColumnDefinitions.Add($cd)
    }
    foreach ($i in 1..3) { $grid.RowDefinitions.Add(([System.Windows.Controls.RowDefinition]@{ Height = [System.Windows.GridLength]::Auto })) }

    $check = [System.Windows.Controls.CheckBox]::new()
    $check.Tag = $t.Id
    $check.VerticalAlignment = 'Center'

    $model = ConvertTo-DebloatHighRow -Tweak $t -Status $null
    $name = [System.Windows.Controls.TextBlock]::new()
    $name.Text = $model.Key
    $name.FontWeight = 'Bold'
    $name.Foreground = Get-DebloatHighBrush $c.Text
    $name.VerticalAlignment = 'Center'
    [System.Windows.Controls.Grid]::SetColumn($name, 1)

    $dots = [System.Windows.Controls.TextBlock]::new()
    $dots.Text = '.' * 160
    $dots.Foreground = Get-DebloatHighBrush $c.Dots
    $dots.Margin = '8,0,8,0'
    $dots.ClipToBounds = $true
    $dots.VerticalAlignment = 'Center'
    [System.Windows.Controls.Grid]::SetColumn($dots, 2)

    $risk = [System.Windows.Controls.TextBlock]::new()
    $risk.Text = $model.Risk
    $risk.Foreground = Get-DebloatHighToneBrush $model.RiskTone
    $risk.VerticalAlignment = 'Center'
    $risk.FontSize = 12
    [System.Windows.Controls.Grid]::SetColumn($risk, 3)

    $status = [System.Windows.Controls.TextBlock]::new()
    $status.Text = $model.Value
    $status.Foreground = Get-DebloatHighToneBrush $model.Tone
    $status.FontWeight = 'Bold'
    $status.TextAlignment = 'Right'
    $status.VerticalAlignment = 'Center'
    [System.Windows.Controls.Grid]::SetColumn($status, 4)

    $desc = [System.Windows.Controls.TextBlock]::new()
    $desc.Text = $t.Description
    $desc.TextWrapping = 'Wrap'
    $desc.Foreground = Get-DebloatHighBrush $c.Dim
    $desc.FontSize = 12
    $desc.Margin = '0,2,0,0'
    [System.Windows.Controls.Grid]::SetRow($desc, 1)
    [System.Windows.Controls.Grid]::SetColumn($desc, 1)
    [System.Windows.Controls.Grid]::SetColumnSpan($desc, 4)

    foreach ($e in $check, $name, $dots, $risk, $status, $desc) { [void]$grid.Children.Add($e) }
    if ($t.Warning) {
        $warn = [System.Windows.Controls.TextBlock]::new()
        $warn.TextWrapping = 'Wrap'
        $warn.FontSize = 12
        $warn.Margin = '0,2,0,0'
        $r1 = New-Object System.Windows.Documents.Run '! NOTE: '
        $r1.Foreground = Get-DebloatHighBrush $c.Red
        $r2 = New-Object System.Windows.Documents.Run $t.Warning
        $r2.Foreground = Get-DebloatHighBrush $c.Hot
        $warn.Inlines.Add($r1)
        $warn.Inlines.Add($r2)
        [System.Windows.Controls.Grid]::SetRow($warn, 2)
        [System.Windows.Controls.Grid]::SetColumn($warn, 1)
        [System.Windows.Controls.Grid]::SetColumnSpan($warn, 4)
        [void]$grid.Children.Add($warn)
    }
    $row.Child = $grid

    $row.Add_MouseLeftButtonUp({
        param($s, $e)
        if ($e.OriginalSource -is [System.Windows.Controls.CheckBox]) { return }
        $r = $script:Gui.Rows[[string]$s.Tag]
        if ($r.Check.IsEnabled) { $r.Check.IsChecked = -not $r.Check.IsChecked; Update-DebloatGuiCount; Update-DebloatHighStats }
        Show-DebloatHighDetail ([string]$s.Tag)
    })
    $row.Add_MouseEnter({
        param($s, $e)
        if (-not $s.Tag) { return }
        if (-not $script:Gui.Rows[[string]$s.Tag].Check.IsChecked) { $s.Background = Get-DebloatHighBrush $script:DebloatHighColors.Text 0.07 }
        Show-DebloatHighDetail ([string]$s.Tag)
    })
    $row.Add_MouseLeave({
        param($s, $e)
        if (-not $script:Gui.Rows[[string]$s.Tag].Check.IsChecked) { $s.Background = [System.Windows.Media.Brushes]::Transparent }
    })
    $check.Add_Click({ Update-DebloatGuiCount; Update-DebloatHighStats })

    [void]$script:Gui.Ui.ItemPanel.Children.Add($row)
    $script:Gui.Rows[$t.Id] = @{
        Tweak  = $t
        Row    = $row
        Check  = $check
        Status = $status
        Search = ("$($t.Name) $($t.Description) $($t.Category)").ToLower()
    }
}

function Show-DebloatHighDetail {
    param([string]$Id)
    $r = $script:Gui.Rows[$Id]
    if (-not $r) { return }
    $t = $r.Tweak
    $m = ConvertTo-DebloatHighRow -Tweak $t -Status $script:Gui.Status[$Id]
    $ui = $script:Gui.Ui
    $d = $script:GuiHigh.Detail
    $ui.DetailTitle.Text = $m.Key
    $d['ID'].Text = $t.Id.ToUpper()
    $d['CATEGORY'].Text = ([string]$t.Category).ToUpper()
    $d['RISK'].Text = $m.Risk
    $d['RISK'].Foreground = Get-DebloatHighToneBrush $(if ($m.RiskTone -eq 'Alert') { 'Alert' } else { 'Good' })
    $d['PRESET'].Text = $m.Preset
    $d['STATE'].Text = $m.Value
    $d['STATE'].Foreground = Get-DebloatHighToneBrush $(if ($m.Tone -eq 'Alert') { 'Alert' } else { 'Good' })
    $d['UNDO'].Text = $m.Undo
    $d['UNDO'].Foreground = Get-DebloatHighToneBrush $(if ($m.UndoAlert) { 'Alert' } else { 'Good' })
    $d['AFTER'].Text = $m.After
    $ui.DetailText.Text = $t.Description
    if ($t.Warning) { $ui.DetailWarn.Text = "! $($t.Warning)" } else { $ui.DetailWarn.Text = '' }
    $st = $script:Gui.Status[$Id]
    if ($st -and $st.Detail -and $st.State -eq 'Unknown') { $ui.DetailWarn.Text = ("! Could not read it: $($st.Detail) " + $ui.DetailWarn.Text).Trim() }
}

function Update-DebloatHighStats {
    if (-not $script:Gui -or -not $script:Gui.Window) { return }
    $ui = $script:Gui.Ui
    $c = $script:DebloatHighColors
    $sel = @($script:Gui.Rows.Values | Where-Object { $_.Check.IsChecked } | ForEach-Object { $_.Tweak.Id })
    $s = Get-DebloatHighStats -Tweaks @(Get-DebloatTweaks) -Status $script:Gui.Status -SelectedIds $sel

    $ui.ChipAppliedText.Text = "APPLIED: $($s.Applied)"
    $ui.StatNotApplied.Text = "NOT APPLIED: $($s.NotApplied)"
    $ui.StatPartial.Text = "PARTIAL: $($s.Partial)"
    $ui.StatTotal.Text = "ITEMS: $($s.Total)"
    if ($s.Checking -gt 0) { $ui.StatTotal.Text = "CHECKING: $($s.Checking)" }
    $ui.ChipUnknownText.Text = "UNKNOWN: $($s.Unknown)"
    if ($s.Unknown -gt 0) { $ui.ChipUnknown.Background = Get-DebloatHighBrush $c.Red; $ui.ChipUnknownText.Foreground = Get-DebloatHighBrush $c.Bg }
    else { $ui.ChipUnknown.Background = $null; $ui.ChipUnknownText.Foreground = Get-DebloatHighBrush $c.Dim }
    $ui.ChipSelectedText.Text = "SELECTED: $($s.Selected)"
    if ($s.Selected -gt 0) { $ui.ChipSelected.Background = Get-DebloatHighBrush $c.Text; $ui.ChipSelectedText.Foreground = Get-DebloatHighBrush $c.Bg }
    else { $ui.ChipSelected.Background = $null; $ui.ChipSelectedText.Foreground = Get-DebloatHighBrush $c.Text }
    $ui.ChipAdvancedText.Text = "ADVANCED PICKED: $($s.SelectedAdvanced)"
    if ($s.SelectedAdvanced -gt 0) { $ui.ChipAdvanced.Background = Get-DebloatHighBrush $c.Red; $ui.ChipAdvancedText.Foreground = Get-DebloatHighBrush $c.Bg }
    else { $ui.ChipAdvanced.Background = $null; $ui.ChipAdvancedText.Foreground = Get-DebloatHighBrush $c.Dim }

    foreach ($r in $script:Gui.Rows.Values) {
        if ($r.Check.IsChecked) {
            $r.Row.Background = Get-DebloatHighBrush $c.Text 0.13
            $r.Row.BorderBrush = Get-DebloatHighBrush $c.Text
        } else {
            $r.Row.Background = [System.Windows.Media.Brushes]::Transparent
            $r.Row.BorderBrush = [System.Windows.Media.Brushes]::Transparent
        }
    }
    Update-DebloatHighBlips
}

function Start-DebloatHighPump {
    if ($script:GuiHigh -and $script:GuiHigh.Timer -and -not $script:GuiHigh.Timer.IsEnabled) { $script:GuiHigh.Timer.Start() }
}

function Receive-DebloatHighEvents {
    # Same events as the Light window (Gui.ps1, Receive-DebloatGuiEvents), drawn the HIGH way.
    $evt = $null
    $n = 0; $statusSeen = $false
    while ($n -lt 300 -and $script:Gui.Queue.TryDequeue([ref]$evt)) {
        $n++
        switch ($evt.Type) {
            'log'      { Add-DebloatGuiLog -Level $evt.Level -Text $evt.Text }
            'status'   { Set-DebloatHighStatus $evt.Status; $statusSeen = $true }
            'progress' {
                $p = $script:Gui.Ui.Progress
                $p.Maximum = [Math]::Max(1, $evt.Total)
                $p.Value = $evt.Done
                $script:Gui.Ui.ProgressText.Text = ([string]$evt.Text).ToUpper()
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
                }
                $statusSeen = $true
            }
        }
    }
    if ($statusSeen) { Update-DebloatHighStats }
    if (-not $script:Gui.Busy -and $script:Gui.Queue.IsEmpty) { $script:GuiHigh.Timer.Stop() }
}

# -----------------------------------------------------------------------------
# The living background
# -----------------------------------------------------------------------------

function Add-DebloatHighAnimation {
    # Remembers an endless animation; clocks are made from these in Update-DebloatHighMotion.
    param($Target, $Property, [double]$From, [double]$To, [double]$Seconds, [bool]$Reverse = $false)
    $script:GuiHigh.Specs.Add(@{ Target = $Target; Property = $Property; From = $From; To = $To; Seconds = $Seconds; Reverse = $Reverse })
}

function Initialize-DebloatHighBackdrop {
    $ui = $script:Gui.Ui
    $c = $script:DebloatHighColors
    $bd = $ui.Backdrop
    $rnd = New-Object System.Random 1979
    $sw = [Math]::Max(1600, [System.Windows.SystemParameters]::PrimaryScreenWidth)
    $sh = [Math]::Max(1000, [System.Windows.SystemParameters]::PrimaryScreenHeight)
    $tx = [System.Windows.Media.TranslateTransform]::XProperty
    $ty = [System.Windows.Media.TranslateTransform]::YProperty
    $op = [System.Windows.UIElement]::OpacityProperty

    # ---- nebula: big soft glows that drift and breathe slowly
    $blobs = @(
        @(0.16, 0.22, 1150, $c.Text, 0.32, 26, 31),
        @(0.86, 0.70, 1200, $c.Text, 0.28, 34, 23),
        @(0.42, 0.95, 950, $c.Brand, 0.34, 29, 37),
        @(0.70, 0.12, 700, $c.Hot, 0.12, 21, 27))
    $script:GuiHigh.Nebula = @()
    foreach ($b in $blobs) {
        $e = [System.Windows.Shapes.Ellipse]::new()
        $e.Width = $b[2]; $e.Height = $b[2] * 0.8
        $g = [System.Windows.Media.RadialGradientBrush]::new()
        $g.GradientStops.Add((New-Object System.Windows.Media.GradientStop ((Get-DebloatHighBrush $b[3] $b[4]).Color), 0))
        $g.GradientStops.Add((New-Object System.Windows.Media.GradientStop ((Get-DebloatHighBrush $b[3] ($b[4] * 0.35)).Color), 0.55))
        $g.GradientStops.Add((New-Object System.Windows.Media.GradientStop ((Get-DebloatHighBrush $b[3] 0).Color), 1))
        $g.Freeze()
        $e.Fill = $g
        $tt = [System.Windows.Media.TranslateTransform]::new()
        $e.RenderTransform = $tt
        $e.CacheMode = New-Object System.Windows.Media.BitmapCache 0.5
        [void]$bd.Children.Add($e)
        $script:GuiHigh.Nebula += , @{ Shape = $e; Fx = $b[0]; Fy = $b[1] }
        # one slow clock per glow (cheaper than two); neighbours drift on different axes
        if ($script:GuiHigh.Nebula.Count % 2) { Add-DebloatHighAnimation $tt $ty -70 70 $b[6] $true }
        else { Add-DebloatHighAnimation $tt $tx -110 110 $b[5] $true }
    }

    # ---- far rings and the cross hair around the dial (moved with the dial)
    $far = [System.Windows.Controls.Canvas]::new()
    $script:GuiHigh.Far = $far
    # Still shapes are kept as ready pictures (BitmapCache): WPF works out every ring and dash on the
    # CPU again for each frame otherwise. The clip keeps that picture at window size (the rings are huge).
    $farClip = [System.Windows.Controls.Canvas]::new()
    $farClip.ClipToBounds = $true
    [void]$farClip.Children.Add($far)
    $script:GuiHigh.FarClip = $farClip
    $farCache = [System.Windows.Controls.Canvas]::new()
    $farCache.CacheMode = [System.Windows.Media.BitmapCache]::new()
    [void]$farCache.Children.Add($farClip)
    [void]$bd.Children.Add($farCache)

    # ---- drifting block glyphs: two layers, each a tile drawn twice so it loops without a seam
    $glyphs = @(0x2591, 0x2592, 0x2593, 0x2588, 0x2580, 0x2584, 0x258C, 0x2590, 0x25A0, 0x25AA, 0x00B7) | ForEach-Object { [string][char]$_ }
    $glyphs += '0', '1', 'F', '7', 'A', 'X'
    $layers = @(@{ Count = 46; Sizes = @(14, 18); Seconds = 140; Alpha = 0.42 }, @{ Count = 26; Sizes = @(18, 24); Seconds = 85; Alpha = 0.55 })
    $flicker = 0
    foreach ($l in $layers) {
        $layer = [System.Windows.Controls.Canvas]::new()
        $layer.Width = $sw; $layer.Height = $sh * 2
        $lt = [System.Windows.Media.TranslateTransform]::new()
        $layer.RenderTransform = $lt
        $layer.CacheMode = [System.Windows.Media.BitmapCache]::new()
        # the few flickering ones drift along in their own layer, so the picture above stays valid
        $live = [System.Windows.Controls.Canvas]::new()
        $live.RenderTransform = $lt
        for ($i = 0; $i -lt $l.Count; $i++) {
            $x = $rnd.NextDouble() * $sw
            $y = $rnd.NextDouble() * $sh
            $ch = $glyphs[$rnd.Next($glyphs.Count)]
            $size = $l.Sizes[$rnd.Next($l.Sizes.Count)]
            $alpha = $l.Alpha * (0.45 + $rnd.NextDouble() * 0.55)
            $col = $c.Text; if ($rnd.NextDouble() -lt 0.12) { $col = $c.Hot }
            foreach ($copy in 0, 1) {
                $tb = [System.Windows.Controls.TextBlock]::new()
                $tb.Text = $ch
                $tb.FontSize = $size
                $tb.Foreground = Get-DebloatHighBrush $col $alpha
                [System.Windows.Controls.Canvas]::SetLeft($tb, $x)
                [System.Windows.Controls.Canvas]::SetTop($tb, $y + $copy * $sh)
                $parent = $layer
                if ($flicker -lt 4 -and $copy -eq 0 -and $rnd.NextDouble() -lt 0.2) {
                    $flicker++
                    $parent = $live
                    Add-DebloatHighAnimation $tb $op 1.0 0.15 (1.6 + $rnd.NextDouble() * 3.4) $true
                }
                [void]$parent.Children.Add($tb)
            }
        }
        [void]$bd.Children.Add($layer)
        [void]$bd.Children.Add($live)
        Add-DebloatHighAnimation $lt $ty 0 (-$sh) $l.Seconds $false
    }

    # ---- the radar dial (static parts, the sweep, the blips); placed under the radar port
    $dial = [System.Windows.Controls.Canvas]::new()
    $script:GuiHigh.DialCanvas = $dial
    $static = [System.Windows.Controls.Canvas]::new()
    $static.CacheMode = [System.Windows.Media.BitmapCache]::new()
    $script:GuiHigh.DialStatic = $static
    [void]$dial.Children.Add($static)
    $sweep = [System.Windows.Controls.Canvas]::new()
    $rot = [System.Windows.Media.RotateTransform]::new()
    $sweep.RenderTransform = $rot
    $sweep.CacheMode = [System.Windows.Media.BitmapCache]::new()
    $script:GuiHigh.Sweep = $sweep
    $script:GuiHigh.SweepRotate = $rot
    [void]$dial.Children.Add($sweep)
    $blipLayer = [System.Windows.Controls.Canvas]::new()
    $blipLayer.CacheMode = [System.Windows.Media.BitmapCache]::new()   # redrawn only when a state or tick changes
    $script:GuiHigh.BlipLayer = $blipLayer
    [void]$dial.Children.Add($blipLayer)
    [void]$bd.Children.Add($dial)
    Add-DebloatHighAnimation $rot ([System.Windows.Media.RotateTransform]::AngleProperty) 0 360 12 $false

    foreach ($b in Get-DebloatHighBlipLayout -Tweaks @(Get-DebloatTweaks) -Categories $script:DebloatCategories) {
        $e = [System.Windows.Shapes.Ellipse]::new()
        [void]$blipLayer.Children.Add($e)
        $script:GuiHigh.Blips[$b.Id] = @{ Shape = $e; Ring = $b.Ring; Degrees = $b.Degrees }
    }

    # ---- CRT roll band
    $band = [System.Windows.Shapes.Rectangle]::new()
    $band.Width = $sw; $band.Height = 180
    $lg = [System.Windows.Media.LinearGradientBrush]::new()
    $lg.StartPoint = '0,0'; $lg.EndPoint = '0,1'
    $lg.GradientStops.Add((New-Object System.Windows.Media.GradientStop ((Get-DebloatHighBrush $c.Text 0).Color), 0))
    $lg.GradientStops.Add((New-Object System.Windows.Media.GradientStop ((Get-DebloatHighBrush $c.Text 0.045).Color), 0.5))
    $lg.GradientStops.Add((New-Object System.Windows.Media.GradientStop ((Get-DebloatHighBrush $c.Text 0).Color), 1))
    $lg.Freeze()
    $band.Fill = $lg
    $bt = [System.Windows.Media.TranslateTransform]::new()
    $bt.Y = -200
    $band.RenderTransform = $bt
    [void]$ui.Overlay.Children.Add($band)
    Add-DebloatHighAnimation $bt $ty -200 ($sh + 200) 9 $false
}

function Update-DebloatHighDialPlace {
    # Keeps the dial right under the radar port and the nebula spread over the window.
    if (-not $script:GuiHigh -or -not $script:GuiHigh.DialCanvas) { return }
    $ui = $script:Gui.Ui
    $port = $ui.RadarPort
    if ($port.ActualWidth -lt 10) { return }
    $p = $port.TranslatePoint((New-Object System.Windows.Point 0, 0), $ui.Root)
    $w = $port.ActualWidth; $h = $port.ActualHeight - 28
    $cx = [Math]::Round($p.X + $w / 2); $cy = [Math]::Round($p.Y + $h / 2)
    $R = [Math]::Round([Math]::Max(60, [Math]::Min($w, $h) / 2 - 22))
    $d = $script:GuiHigh.Dial
    if ($d.X -eq $cx -and $d.Y -eq $cy -and $d.R -eq $R -and $d.W -eq $ui.Root.ActualWidth -and $d.H -eq $ui.Root.ActualHeight) { return }
    $sizeChanged = ($d.R -ne $R)
    $script:GuiHigh.Dial = @{ X = $cx; Y = $cy; R = $R; W = $ui.Root.ActualWidth; H = $ui.Root.ActualHeight }

    $dial = $script:GuiHigh.DialCanvas
    $box = $R + 26
    [System.Windows.Controls.Canvas]::SetLeft($dial, $cx - $box)
    [System.Windows.Controls.Canvas]::SetTop($dial, $cy - $box)
    $script:GuiHigh.FarClip.Width = $ui.Root.ActualWidth; $script:GuiHigh.FarClip.Height = $ui.Root.ActualHeight
    [System.Windows.Controls.Canvas]::SetLeft($script:GuiHigh.Far, $cx)
    [System.Windows.Controls.Canvas]::SetTop($script:GuiHigh.Far, $cy)
    foreach ($n in $script:GuiHigh.Nebula) {
        [System.Windows.Controls.Canvas]::SetLeft($n.Shape, $ui.Root.ActualWidth * $n.Fx - $n.Shape.Width / 2)
        [System.Windows.Controls.Canvas]::SetTop($n.Shape, $ui.Root.ActualHeight * $n.Fy - $n.Shape.Height / 2)
    }
    if ($sizeChanged) { Build-DebloatHighDial -R $R -Box $box }
}

function New-DebloatHighLine {
    param([double]$X1, [double]$Y1, [double]$X2, [double]$Y2, $Brush, [double]$Thickness = 1)
    $l = [System.Windows.Shapes.Line]::new()
    $l.X1 = $X1; $l.Y1 = $Y1; $l.X2 = $X2; $l.Y2 = $Y2
    $l.Stroke = $Brush; $l.StrokeThickness = $Thickness
    return $l
}

function New-DebloatHighRing {
    param([double]$Cx, [double]$Cy, [double]$Radius, $Brush, [double]$Thickness = 1, [string]$Dash = '')
    $e = [System.Windows.Shapes.Ellipse]::new()
    $e.Width = 2 * $Radius; $e.Height = 2 * $Radius
    $e.Stroke = $Brush; $e.StrokeThickness = $Thickness
    if ($Dash) { $e.StrokeDashArray = [System.Windows.Media.DoubleCollection]::Parse($Dash) }
    [System.Windows.Controls.Canvas]::SetLeft($e, $Cx - $Radius)
    [System.Windows.Controls.Canvas]::SetTop($e, $Cy - $Radius)
    return $e
}

function Get-DebloatHighPolar {
    param([double]$Cx, [double]$Cy, [double]$Degrees, [double]$Radius)
    $a = $Degrees * [Math]::PI / 180
    return New-Object System.Windows.Point ($Cx + [Math]::Sin($a) * $Radius), ($Cy - [Math]::Cos($a) * $Radius)
}

function Build-DebloatHighDial {
    param([double]$R, [double]$Box)
    $c = $script:DebloatHighColors
    $cx = $Box; $cy = $Box
    $rings = $script:DebloatCategories.Count

    # far rings + cross hair (in their own canvas, centred on the dial)
    $far = $script:GuiHigh.Far
    $far.Children.Clear()
    $k = 0
    foreach ($f in 1.45, 1.95, 2.6, 3.5, 4.7, 6.3) {
        $dash = ''; if ($k % 2) { $dash = '2 7' }
        [void]$far.Children.Add((New-DebloatHighRing 0 0 ($R * $f) (Get-DebloatHighBrush $c.Text (0.20 - $k * 0.025)) 1 $dash))
        $k++
    }
    [void]$far.Children.Add((New-DebloatHighLine -4000 0 4000 0 (Get-DebloatHighBrush $c.Text 0.07)))
    [void]$far.Children.Add((New-DebloatHighLine 0 -4000 0 4000 (Get-DebloatHighBrush $c.Text 0.07)))

    # static dial
    $s = $script:GuiHigh.DialStatic
    $s.Children.Clear()
    $disc = [System.Windows.Shapes.Ellipse]::new()
    $disc.Width = 2 * ($R + 8); $disc.Height = 2 * ($R + 8)
    $disc.Fill = Get-DebloatHighBrush $c.Bg 0.55
    [System.Windows.Controls.Canvas]::SetLeft($disc, $cx - $R - 8)
    [System.Windows.Controls.Canvas]::SetTop($disc, $cy - $R - 8)
    [void]$s.Children.Add($disc)
    for ($i = 0; $i -lt $rings; $i++) {
        $rr = Get-DebloatHighRingRadius -Ring $i -Rings $rings -Radius $R
        [void]$s.Children.Add((New-DebloatHighRing $cx $cy $rr (Get-DebloatHighBrush $c.Text 0.20) 1 '1 3'))
    }
    [void]$s.Children.Add((New-DebloatHighRing $cx $cy ($R + 8) (Get-DebloatHighBrush $c.Frame 0.9) 1.5))
    for ($deg = 0; $deg -lt 360; $deg += 10) {
        $long = ($deg % 30 -eq 0)
        $p1 = Get-DebloatHighPolar $cx $cy $deg ($R + 10)
        $p2 = Get-DebloatHighPolar $cx $cy $deg ($R + $(if ($long) { 19 } else { 14 }))
        $a = 0.45; if ($long) { $a = 0.8 }
        [void]$s.Children.Add((New-DebloatHighLine $p1.X $p1.Y $p2.X $p2.Y (Get-DebloatHighBrush $c.Text $a) 1))
        if ($deg % 30 -eq 0 -and $deg -ne 0) {
            $q1 = Get-DebloatHighPolar $cx $cy $deg ($R * 0.22)
            $q2 = Get-DebloatHighPolar $cx $cy $deg ($R + 2)
            [void]$s.Children.Add((New-DebloatHighLine $q1.X $q1.Y $q2.X $q2.Y (Get-DebloatHighBrush $c.Text 0.06) 1))
        }
    }
    # ring names in the gap at the top: the inner and the outer ring
    foreach ($pair in @(@(0, 'UPD'), @(($rings - 1), 'APPS'))) {
        $rr = Get-DebloatHighRingRadius -Ring $pair[0] -Rings $rings -Radius $R
        $tb = [System.Windows.Controls.TextBlock]::new()
        $tb.Text = $pair[1]; $tb.FontSize = 10; $tb.Foreground = Get-DebloatHighBrush $c.Text 0.85
        [System.Windows.Controls.Canvas]::SetLeft($tb, $cx - 4 * $pair[1].Length + 1)
        [System.Windows.Controls.Canvas]::SetTop($tb, $cy - $rr - 7)
        [void]$s.Children.Add($tb)
    }
    $dot = [System.Windows.Shapes.Ellipse]::new()
    $dot.Width = 6; $dot.Height = 6; $dot.Fill = Get-DebloatHighBrush $c.Hot
    [System.Windows.Controls.Canvas]::SetLeft($dot, $cx - 3); [System.Windows.Controls.Canvas]::SetTop($dot, $cy - 3)
    [void]$s.Children.Add($dot)

    # the sweep: an 80 degree fading wedge behind a bright arm; the whole canvas turns
    $sw = $script:GuiHigh.Sweep
    $sw.Children.Clear()
    $sw.Width = 2 * $Box; $sw.Height = 2 * $Box
    $script:GuiHigh.SweepRotate.CenterX = $cx
    $script:GuiHigh.SweepRotate.CenterY = $cy
    $slices = @()
    for ($i = 0; $i -lt 12; $i++) { $slices += , @(($i * 3.0), ($i * 3.0 + 3.0)) }
    for ($i = 0; $i -lt 8; $i++) { $slices += , @((36.0 + $i * 5.5), (36.0 + ($i + 1) * 5.5)) }
    $rad = $R + 8
    foreach ($sl in $slices) {
        $alpha = Get-DebloatHighWedgeAlpha -S ((($sl[0] + $sl[1]) / 2) / 80.0)
        $g = [System.Windows.Media.StreamGeometry]::new()
        $ctx = $g.Open()
        $ctx.BeginFigure((New-Object System.Windows.Point $cx, $cy), $true, $true)
        $ctx.LineTo((Get-DebloatHighPolar $cx $cy (-$sl[1] - 0.15) $rad), $true, $false)
        $ctx.ArcTo((Get-DebloatHighPolar $cx $cy (-$sl[0]) $rad), (New-Object System.Windows.Size $rad, $rad), 0, $false, [System.Windows.Media.SweepDirection]::Clockwise, $true, $false)
        $ctx.Close()
        $g.Freeze()
        $path = [System.Windows.Shapes.Path]::new()
        $path.Data = $g
        $path.Fill = Get-DebloatHighBrush $c.Text $alpha
        [void]$sw.Children.Add($path)
    }
    [void]$sw.Children.Add((New-DebloatHighLine $cx $cy $cx ($cy - $rad) (Get-DebloatHighBrush $c.Hot 0.18) 7))
    [void]$sw.Children.Add((New-DebloatHighLine $cx $cy $cx ($cy - $rad) (Get-DebloatHighBrush $c.Hot 0.95) 2))

    # blips
    foreach ($id in $script:GuiHigh.Blips.Keys) {
        $b = $script:GuiHigh.Blips[$id]
        $b.Point = Get-DebloatHighPolar $cx $cy $b.Degrees (Get-DebloatHighRingRadius -Ring $b.Ring -Rings $rings -Radius $R)
    }
    Update-DebloatHighBlips
}

function Update-DebloatHighBlips {
    if (-not $script:GuiHigh -or -not $script:GuiHigh.Blips) { return }
    $c = $script:DebloatHighColors
    foreach ($id in $script:GuiHigh.Blips.Keys) {
        $b = $script:GuiHigh.Blips[$id]
        if (-not $b.Point) { continue }
        $st = $script:Gui.Status[$id]
        $state = 'Checking'; if ($st) { $state = $st.State }
        $size = 4.0; $fill = Get-DebloatHighBrush $c.Line
        switch ($state) {
            'Applied'    { $size = 6.0; $fill = Get-DebloatHighBrush $c.Hot }
            'NotApplied' { $size = 4.0; $fill = Get-DebloatHighBrush $c.Dim 0.85 }
            'Partial'    { $size = 5.0; $fill = Get-DebloatHighBrush $c.Text }
            'Unknown'    { $size = 7.0; $fill = Get-DebloatHighBrush $c.Red }
        }
        $e = $b.Shape
        $r = $script:Gui.Rows[$id]
        $picked = ($r -and $r.Check.IsChecked)
        if ($picked) {
            $size += 5
            if ($r.Tweak.Risk -eq 'Advanced') { $e.Stroke = Get-DebloatHighBrush $c.Red } else { $e.Stroke = Get-DebloatHighBrush $c.Hot }
            $e.StrokeThickness = 1.5
        } else { $e.Stroke = $null }
        $e.Width = $size; $e.Height = $size
        $e.Fill = $fill
        [System.Windows.Controls.Canvas]::SetLeft($e, $b.Point.X - $size / 2)
        [System.Windows.Controls.Canvas]::SetTop($e, $b.Point.Y - $size / 2)
    }
}

# ---- motion clocks ------------------------------------------------------------------

function Stop-DebloatHighMotion {
    if (-not $script:GuiHigh) { return }
    foreach ($k in $script:GuiHigh.Clocks) {
        $now = $k.Target.GetValue($k.Property)            # keep the picture where it is
        $k.Target.ApplyAnimationClock($k.Property, $null)
        $k.Target.SetValue($k.Property, $now)
    }
    $script:GuiHigh.Clocks.Clear()
    if ($script:GuiHigh.RootClock) { $script:GuiHigh.RootClock.Controller.Remove() }   # a detached clock would keep ticking
    $script:GuiHigh.RootClock = $null
    $script:GuiHigh.Fps = 0
}

function Update-DebloatHighMotion {
    if (-not $script:GuiHigh -or -not $script:Gui.Window) { return }
    $win = $script:Gui.Window
    $g = $script:GuiHigh
    $minimized = ($win.WindowState -eq 'Minimized') -or (-not $win.IsVisible)
    $plan = Get-DebloatHighMotionPlan -Motion $g.Motion -Minimized $minimized
    $script:Gui.Ui.MotionButton.Content = 'MOTION: ' + (Get-DebloatHighMotionLabel $g.Motion)

    # Simulated time, so the picture continues where it stopped.
    if ($g.RootClock -and $null -ne $g.RootClock.CurrentTime) { $g.Sim = $g.RootClock.CurrentTime.TotalSeconds }

    if (-not $plan.Run) {
        # Remove the clocks (a paused clock still wakes WPF every frame). The simulated
        # time is kept, so the picture continues from the same moment later.
        Stop-DebloatHighMotion
        return
    }
    if ($g.Fps -eq $plan.Fps -and $g.RootClock) { return }

    # One parent clock for everything. Separate clocks each keep their own frame rhythm, so together
    # they redraw the window on almost every screen refresh, whatever frame rate is asked for.
    Stop-DebloatHighMotion
    $group = [System.Windows.Media.Animation.ParallelTimeline]::new()
    $group.Duration = [System.Windows.Duration]::Forever
    [System.Windows.Media.Animation.Timeline]::SetDesiredFrameRate($group, $plan.Fps)
    foreach ($s in $g.Specs) {
        $a = [System.Windows.Media.Animation.DoubleAnimation]::new()
        $a.From = $s.From; $a.To = $s.To
        $a.Duration = New-Object System.Windows.Duration ([TimeSpan]::FromSeconds($s.Seconds))
        $a.AutoReverse = $s.Reverse
        $a.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
        $group.Children.Add($a)
    }
    $root = $group.CreateClock()
    for ($i = 0; $i -lt $g.Specs.Count; $i++) {
        $s = $g.Specs[$i]
        $s.Target.ApplyAnimationClock($s.Property, $root.Children[$i])
        $g.Clocks.Add(@{ Target = $s.Target; Property = $s.Property })
    }
    $root.Controller.SpeedRatio = $plan.Speed
    $root.Controller.Seek([TimeSpan]::FromSeconds($g.Sim), [System.Windows.Media.Animation.TimeSeekOrigin]::BeginTime)
    $g.RootClock = $root
    $g.Fps = $plan.Fps
}

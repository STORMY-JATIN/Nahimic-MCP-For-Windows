$ErrorActionPreference = "Stop"

[Console]::InputEncoding = [System.Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)

Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes

$script:UIA = [System.Windows.Automation.AutomationElement]
$script:TreeScope = [System.Windows.Automation.TreeScope]
$script:PropCond = [System.Windows.Automation.PropertyCondition]
$script:TrueCond = [System.Windows.Automation.Condition]::TrueCondition

$script:BandMap = [ordered]@{
  "32"    = @{ Aid = "EqualizerSlider1";  Label = "32Hz" }
  "64"    = @{ Aid = "EqualizerSlider2";  Label = "64Hz" }
  "125"   = @{ Aid = "EqualizerSlider3";  Label = "125Hz" }
  "250"   = @{ Aid = "EqualizerSlider4";  Label = "250Hz" }
  "500"   = @{ Aid = "EqualizerSlider5";  Label = "500Hz" }
  "1k"    = @{ Aid = "EqualizerSlider6";  Label = "1000Hz" }
  "1000"  = @{ Aid = "EqualizerSlider6";  Label = "1000Hz" }
  "2k"    = @{ Aid = "EqualizerSlider7";  Label = "2000Hz" }
  "2000"  = @{ Aid = "EqualizerSlider7";  Label = "2000Hz" }
  "4k"    = @{ Aid = "EqualizerSlider8";  Label = "4000Hz" }
  "4000"  = @{ Aid = "EqualizerSlider8";  Label = "4000Hz" }
  "8k"    = @{ Aid = "EqualizerSlider9";  Label = "8000Hz" }
  "8000"  = @{ Aid = "EqualizerSlider9";  Label = "8000Hz" }
  "16k"   = @{ Aid = "EqualizerSlider10"; Label = "16000Hz" }
  "16000" = @{ Aid = "EqualizerSlider10"; Label = "16000Hz" }
}

$script:UniqueBands = @(
  @{ Aid = "EqualizerSlider1";  Label = "32Hz" }
  @{ Aid = "EqualizerSlider2";  Label = "64Hz" }
  @{ Aid = "EqualizerSlider3";  Label = "125Hz" }
  @{ Aid = "EqualizerSlider4";  Label = "250Hz" }
  @{ Aid = "EqualizerSlider5";  Label = "500Hz" }
  @{ Aid = "EqualizerSlider6";  Label = "1000Hz" }
  @{ Aid = "EqualizerSlider7";  Label = "2000Hz" }
  @{ Aid = "EqualizerSlider8";  Label = "4000Hz" }
  @{ Aid = "EqualizerSlider9";  Label = "8000Hz" }
  @{ Aid = "EqualizerSlider10"; Label = "16000Hz" }
)

function Find-ByAid($root, [string]$aid) {
  if (-not $root) { return $null }
  $cond = New-Object $script:PropCond($script:UIA::AutomationIdProperty, $aid)
  return $root.FindFirst($script:TreeScope::Descendants, $cond)
}

function Find-NahimicWindow {
  $cond = New-Object $script:PropCond($script:UIA::NameProperty, "Nahimic")
  return $script:UIA::RootElement.FindFirst($script:TreeScope::Children, $cond)
}

function Get-NahimicAppId {
  try {
    $pkg = Get-AppxPackage "*Nahimic*" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pkg -and $pkg.PackageFamilyName) {
      return "shell:AppsFolder\$($pkg.PackageFamilyName)!App"
    }
  } catch {}
  return "shell:AppsFolder\A-Volute.Nahimic_w2gh52qy24etm!App"
}

function Launch-Nahimic {
  Start-Process "explorer.exe" (Get-NahimicAppId) | Out-Null
  $deadline = (Get-Date).AddSeconds(8)
  while ((Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 250
    $w = Find-NahimicWindow
    if ($w) {
      $audioItem = Find-ByAid $w "AudioItem"
      if ($audioItem -and $audioItem.Current.IsEnabled) { return $w }
    }
  }
  return $null
}

function Navigate-Page($win, [string]$navAid, [string]$expectedAid) {
  $nav = Find-ByAid $win $navAid
  if (-not $nav) { throw "Navigation item '$navAid' not found." }
  if (-not $nav.Current.IsEnabled) { throw "Navigation item '$navAid' is disabled." }
  $already = if ($expectedAid) { Find-ByAid $win $expectedAid } else { $null }
  if (-not $already) {
    try {
      $nav.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
    } catch {
      $nav.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    }
    $deadline = (Get-Date).AddSeconds(4)
    while ((Get-Date) -lt $deadline) {
      Start-Sleep -Milliseconds 150
      if (Find-ByAid $win "RpcErrorTextBlockHead") {
        throw "Nahimic UI RPC error encountered while switching page."
      }
      if (-not $expectedAid -or (Find-ByAid $win $expectedAid)) { return }
    }
  }
}

function Ensure-NahimicReady {
  $win = Find-NahimicWindow
  $audioItem = if ($win) { Find-ByAid $win "AudioItem" } else { $null }
  $rpcErr = if ($win) { Find-ByAid $win "RpcErrorTextBlockHead" } else { $null }

  if ($rpcErr) {
    Stop-Process -Name "Nahimic3" -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 800
    $win = $null
    $audioItem = $null
  }

  if (-not $win -or -not $audioItem -or -not $audioItem.Current.IsEnabled) {
    $win = Launch-Nahimic
    $audioItem = if ($win) { Find-ByAid $win "AudioItem" } else { $null }
  }

  if (-not $win -or -not $audioItem -or -not $audioItem.Current.IsEnabled) {
    throw "Nahimic window could not be activated or UIA tree was unavailable."
  }

  return $win
}

function Get-TextByAid($win, [string]$aid) {
  $el = Find-ByAid $win $aid
  if (-not $el) { return $null }
  return $el.Current.Name
}

function Get-ToggleState($win, [string]$aid) {
  $el = Find-ByAid $win $aid
  if (-not $el) { return $null }
  $tp = $el.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern)
  return ($tp.Current.ToggleState -eq [System.Windows.Automation.ToggleState]::On)
}

function Set-ToggleState($win, [string]$aid, [bool]$desired) {
  $el = Find-ByAid $win $aid
  if (-not $el) { throw "Control '$aid' is not present on the active view." }
  if (-not $el.Current.IsEnabled) { throw "Control '$aid' is currently disabled." }
  $tp = $el.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern)
  $isOn = ($tp.Current.ToggleState -eq [System.Windows.Automation.ToggleState]::On)
  if ($isOn -ne $desired) {
    $tp.Toggle()
    Start-Sleep -Milliseconds 120
  }
  $tp2 = $el.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern)
  return ($tp2.Current.ToggleState -eq [System.Windows.Automation.ToggleState]::On)
}

function Get-SliderValue($win, [string]$aid) {
  $el = Find-ByAid $win $aid
  if (-not $el) { return $null }
  $rv = $el.GetCurrentPattern([System.Windows.Automation.RangeValuePattern]::Pattern)
  return [int][Math]::Round($rv.Current.Value)
}

function Set-SliderValue($win, [string]$aid, [double]$val) {
  $el = Find-ByAid $win $aid
  if (-not $el) { throw "Slider '$aid' is not present on the active view." }
  if (-not $el.Current.IsEnabled) { throw "Slider '$aid' is currently disabled." }
  $rv = $el.GetCurrentPattern([System.Windows.Automation.RangeValuePattern]::Pattern)
  $clamped = [Math]::Max($rv.Current.Minimum, [Math]::Min($rv.Current.Maximum, $val))
  $rv.SetValue($clamped)
  Start-Sleep -Milliseconds 60
  return [int][Math]::Round($rv.Current.Value)
}

function Get-ActiveProfile($win) {
  $list = Find-ByAid $win "itemListView"
  if (-not $list) { return $null }
  $items = $list.FindAll($script:TreeScope::Children, $script:TrueCond)
  foreach ($it in $items) {
    try {
      $sel = $it.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
      if ($sel.Current.IsSelected) { return $it.Current.Name }
    } catch {}
  }
  return $null
}

function Select-Profile($win, [string]$profileName) {
  $norm = $profileName.Trim().ToLowerInvariant()
  $target = switch ($norm) {
    "music" { "Music" }
    "movie" { "Movie" }
    "movies" { "Movie" }
    "communication" { "Communication" }
    "comm" { "Communication" }
    "gaming" { "Gaming" }
    "game" { "Gaming" }
    "smart" { "SMART" }
    default { throw "Unknown profile '$profileName'. Valid profiles: Music, Movie, Communication, Gaming, SMART." }
  }
  $list = Find-ByAid $win "itemListView"
  if (-not $list) { throw "Profile list not found." }
  $items = $list.FindAll($script:TreeScope::Children, $script:TrueCond)
  foreach ($it in $items) {
    if ($it.Current.Name -eq $target) {
      $sel = $it.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
      if (-not $sel.Current.IsSelected) {
        $sel.Select()
        Start-Sleep -Milliseconds 250
      }
      return $target
    }
  }
  throw "Profile '$target' item was not found in UI."
}

function Open-EqualizerPopup($win) {
  $closeBtn = Find-ByAid $win "CloseButton"
  if ($closeBtn) { return }
  $eqBtn = Find-ByAid $win "EqualizerButton"
  if (-not $eqBtn) { throw "Equalizer button is not available on the current profile." }
  if (-not $eqBtn.Current.IsEnabled) { throw "Equalizer button is disabled." }
  $eqBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
  $deadline = (Get-Date).AddSeconds(3)
  while ((Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 100
    if (Find-ByAid $win "EqualizerSlider1") { return }
  }
  throw "Timed out waiting for Equalizer popup to open."
}

function Close-EqualizerPopup($win) {
  $closeBtn = Find-ByAid $win "CloseButton"
  if ($closeBtn) {
    $closeBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    Start-Sleep -Milliseconds 150
  }
}

function Read-EqualizerState($win) {
  $openedHere = -not (Find-ByAid $win "CloseButton")
  Open-EqualizerPopup $win
  try {
    $enabled = Get-ToggleState $win "StateCheckbox"
    $cb = Find-ByAid $win "EQPresetComboBox"
    $selectedPreset = $null
    $presets = @()
    if ($cb) {
      try {
        $selPat = $cb.GetCurrentPattern([System.Windows.Automation.SelectionPattern]::Pattern)
        $cur = $selPat.Current.GetSelection()
        if ($cur.Length -gt 0) { $selectedPreset = $cur[0].Current.Name }
      } catch {}
      try {
        $exp = $cb.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
        $exp.Expand()
        Start-Sleep -Milliseconds 120
        $items = $cb.FindAll($script:TreeScope::Descendants, $script:TrueCond)
        foreach ($it in $items) {
          if ($it.Current.ControlType -eq [System.Windows.Automation.ControlType]::ListItem) {
            $presets += $it.Current.Name
          }
        }
        $exp.Collapse()
        Start-Sleep -Milliseconds 80
      } catch {}
    }
    $bands = [ordered]@{}
    foreach ($b in $script:UniqueBands) {
      $bands[$b.Label] = Get-SliderValue $win $b.Aid
    }
    return [ordered]@{
      enabled           = $enabled
      preset            = $selectedPreset
      available_presets = $presets
      bands_db          = $bands
    }
  } finally {
    if ($openedHere) { Close-EqualizerPopup $win }
  }
}

function Read-MainState($win, [bool]$includeEq) {
  $out = [ordered]@{
    device            = (Get-TextByAid $win "DeviceNameText")
    profile           = (Get-ActiveProfile $win)
    effects_on        = (Get-ToggleState $win "CommonAllEffectsCheckbox")
    mute              = (Get-ToggleState $win "MuteCheckBox")
    volume            = (Get-SliderValue $win "VolumeSlider")
    surround_sound    = (Get-ToggleState $win "SurroundStateCheckbox")
    volume_stabilizer = (Get-ToggleState $win "VolumeStabilizerCheckBox")
    night_mode        = (Get-ToggleState $win "QuietOnButton")
    voices            = [ordered]@{
      enabled = (Get-ToggleState $win "VoiceClarityCheckBox")
      db      = (Get-SliderValue $win "VoiceClaritySlider")
    }
    bass              = [ordered]@{
      enabled = (Get-ToggleState $win "BassBoostCheckBox")
      db      = (Get-SliderValue $win "BassBoostSlider")
    }
    treble            = [ordered]@{
      enabled = (Get-ToggleState $win "TrebleEnhancerCheckBox")
      db      = (Get-SliderValue $win "TrebleEnhancerSlider")
    }
  }
  if ($includeEq) {
    $out["equalizer"] = Read-EqualizerState $win
  }
  return $out
}

function Apply-EqualizerChanges($win, $req) {
  Open-EqualizerPopup $win
  try {
    if ($null -ne $req.eq_enabled) {
      [void](Set-ToggleState $win "StateCheckbox" ([bool]$req.eq_enabled))
    }
    if ($null -ne $req.eq_preset -and $req.eq_preset -ne "") {
      $cb = Find-ByAid $win "EQPresetComboBox"
      if (-not $cb) { throw "EQ preset selector not found." }
      $exp = $cb.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
      $exp.Expand()
      Start-Sleep -Milliseconds 150
      $items = $cb.FindAll($script:TreeScope::Descendants, $script:TrueCond)
      $found = $false
      foreach ($it in $items) {
        if ($it.Current.ControlType -eq [System.Windows.Automation.ControlType]::ListItem -and
            $it.Current.Name.Equals([string]$req.eq_preset, [System.StringComparison]::InvariantCultureIgnoreCase)) {
          $it.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
          $found = $true
          Start-Sleep -Milliseconds 150
          break
        }
      }
      try { $exp.Collapse() } catch {}
      if (-not $found) { throw "EQ preset '$($req.eq_preset)' not found for current profile." }
    }
    if ($null -ne $req.bands) {
      foreach ($prop in $req.bands.PSObject.Properties) {
        $k = $prop.Name.Trim().ToLowerInvariant().Replace("hz", "").Replace(" ", "")
        if (-not $script:BandMap.Contains($k)) {
          throw "Invalid EQ band '$($prop.Name)'. Valid bands: 32Hz, 64Hz, 125Hz, 250Hz, 500Hz, 1kHz/1000Hz, 2kHz/2000Hz, 4kHz/4000Hz, 8kHz/8000Hz, 16kHz/16000Hz."
        }
        $aid = $script:BandMap[$k].Aid
        [void](Set-SliderValue $win $aid ([double]$prop.Value))
      }
    }
    return Read-EqualizerState $win
  } finally {
    Close-EqualizerPopup $win
  }
}

function Apply-AudioChanges($win, $req) {
  if ($null -ne $req.effects_on) {
    [void](Set-ToggleState $win "CommonAllEffectsCheckbox" ([bool]$req.effects_on))
  }
  if ($null -ne $req.mute) {
    [void](Set-ToggleState $win "MuteCheckBox" ([bool]$req.mute))
  }
  if ($null -ne $req.volume) {
    [void](Set-SliderValue $win "VolumeSlider" ([double]$req.volume))
  }
  if ($null -ne $req.surround_sound) {
    [void](Set-ToggleState $win "SurroundStateCheckbox" ([bool]$req.surround_sound))
  }
  if ($null -ne $req.volume_stabilizer) {
    [void](Set-ToggleState $win "VolumeStabilizerCheckBox" ([bool]$req.volume_stabilizer))
  }
  if ($null -ne $req.night_mode) {
    $quiet = Find-ByAid $win "QuietOnButton"
    if (-not $quiet -or -not $quiet.Current.IsEnabled) {
      throw "Night Mode cannot be changed while Volume Stabilizer is OFF."
    }
    [void](Set-ToggleState $win "QuietOnButton" ([bool]$req.night_mode))
  }
  if ($null -ne $req.voices_enabled) {
    [void](Set-ToggleState $win "VoiceClarityCheckBox" ([bool]$req.voices_enabled))
  }
  if ($null -ne $req.voices_db) {
    [void](Set-SliderValue $win "VoiceClaritySlider" ([double]$req.voices_db))
  }
  if ($null -ne $req.bass_enabled) {
    [void](Set-ToggleState $win "BassBoostCheckBox" ([bool]$req.bass_enabled))
  }
  if ($null -ne $req.bass_db) {
    [void](Set-SliderValue $win "BassBoostSlider" ([double]$req.bass_db))
  }
  if ($null -ne $req.treble_enabled) {
    [void](Set-ToggleState $win "TrebleEnhancerCheckBox" ([bool]$req.treble_enabled))
  }
  if ($null -ne $req.treble_db) {
    [void](Set-SliderValue $win "TrebleEnhancerSlider" ([double]$req.treble_db))
  }
}

function Read-Theme($win) {
  foreach ($pair in @(
    @{ Name = "Dark"; Aid = "DarkThemeButton" },
    @{ Name = "Light"; Aid = "LightThemeButton" },
    @{ Name = "System"; Aid = "SystemThemeButton" }
  )) {
    $rb = Find-ByAid $win $pair.Aid
    if ($rb) {
      try {
        $sel = $rb.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
        if ($sel.Current.IsSelected) { return $pair.Name }
      } catch {}
    }
  }
  return $null
}

function Read-Features($win) {
  $easy = [ordered]@{}
  $sharing = [ordered]@{}
  $settings = [ordered]@{}

  try {
    Navigate-Page $win "BtLinkItem" "BtLinkCheckBox"
    $easy["enabled"] = Get-ToggleState $win "BtLinkCheckBox"
    $easy["front_volume"] = Get-SliderValue $win "FrontVolumeSlider"
    $easy["rear_volume"] = Get-SliderValue $win "RearVolumeSlider"
    $easy["latency"] = Get-SliderValue $win "LatencySlider"
  } catch {
    $easy["error"] = $_.Exception.Message
  }

  try {
    Navigate-Page $win "AudioMirroringItem" "LeftDeviceMuteCheckBox"
    $sharing["enabled"] = Get-ToggleState $win "PART_CheckBox"
    $sharing["device1_mute"] = Get-ToggleState $win "LeftDeviceMuteCheckBox"
    $sharing["device1_volume"] = Get-SliderValue $win "LeftDeviceVolumeSlider"
    $sharing["device2_mute"] = Get-ToggleState $win "RightDeviceMuteCheckBox"
    $sharing["device2_volume"] = Get-SliderValue $win "RightDeviceVolumeSlider"
  } catch {
    $sharing["error"] = $_.Exception.Message
  }

  try {
    Navigate-Page $win "SettingsItem" "SettingsPageTitleTextBlock"
    $radarBtn = Find-ByAid $win "RadarEngineButton"
    $radarText = if ($radarBtn) { $radarBtn.Current.Name } else { $null }
    $settings["sound_tracker_engine"] = $radarText
    $settings["theme"] = Read-Theme $win
    $settings["app_version"] = Get-TextByAid $win "NahimicVersionTextblock"
    $settings["audio_driver_version"] = Get-TextByAid $win "APOSWCVersionTextblock"
  } catch {
    $settings["error"] = $_.Exception.Message
  }

  # Always return to Audio page cleanly
  try { Navigate-Page $win "AudioItem" "CommonAllEffectsCheckbox" } catch {}

  return [ordered]@{
    easy_surround = $easy
    sound_sharing = $sharing
    settings      = $settings
  }
}

function Apply-FeatureChanges($win, $req) {
  if ($null -ne $req.easy_surround) {
    Navigate-Page $win "BtLinkItem" "BtLinkCheckBox"
    [void](Set-ToggleState $win "BtLinkCheckBox" ([bool]$req.easy_surround))
  }
  if ($null -ne $req.sound_sharing) {
    Navigate-Page $win "AudioMirroringItem" "LeftDeviceMuteCheckBox"
    [void](Set-ToggleState $win "PART_CheckBox" ([bool]$req.sound_sharing))
  }
  if (($null -ne $req.theme -and $req.theme -ne "") -or ($null -ne $req.sound_tracker_engine)) {
    Navigate-Page $win "SettingsItem" "SettingsPageTitleTextBlock"
    if ($null -ne $req.theme -and $req.theme -ne "") {
      $aid = switch ($req.theme.Trim().ToLowerInvariant()) {
        "dark" { "DarkThemeButton" }
        "light" { "LightThemeButton" }
        "system" { "SystemThemeButton" }
        default { throw "Invalid theme '$($req.theme)'. Valid themes: Dark, Light, System." }
      }
      $rb = Find-ByAid $win $aid
      if (-not $rb) { throw "Theme option '$aid' not found." }
      $rb.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
      Start-Sleep -Milliseconds 150
    }
    if ($null -ne $req.sound_tracker_engine) {
      $radarBtn = Find-ByAid $win "RadarEngineButton"
      if (-not $radarBtn) { throw "Sound Tracker Engine toggle button not found." }
      if (-not $radarBtn.Current.IsEnabled) { throw "Sound Tracker Engine toggle is disabled." }
      $isEnabled = ($radarBtn.Current.Name -match "Enabled")
      $wantEnabled = [bool]$req.sound_tracker_engine
      if ($isEnabled -ne $wantEnabled) {
        $radarBtn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
        Start-Sleep -Milliseconds 250
      }
    }
  }
  return Read-Features $win
}

function Minimize-IfRequested($win, $req) {
  if ($req.minimize_after -eq $true) {
    try {
      $wp = $win.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
      $wp.SetWindowVisualState([System.Windows.Automation.WindowVisualState]::Minimized)
    } catch {}
  }
}

[Console]::Out.WriteLine('{"ready":true}')
[Console]::Out.Flush()

while ($null -ne ($line = [Console]::In.ReadLine())) {
  if ([string]::IsNullOrWhiteSpace($line)) { continue }
  try {
    $req = $line | ConvertFrom-Json
    $win = Ensure-NahimicReady
    Close-EqualizerPopup $win

    $result = $null
    switch ($req.action) {
      "get_state" {
        Navigate-Page $win "AudioItem" "CommonAllEffectsCheckbox"
        $incEq = ($req.include_eq -eq $true)
        $result = Read-MainState $win $incEq
      }
      "set_profile" {
        Navigate-Page $win "AudioItem" "CommonAllEffectsCheckbox"
        [void](Select-Profile $win ([string]$req.profile))
        $incEq = ($req.include_eq -eq $true)
        $result = Read-MainState $win $incEq
      }
      "set_audio_controls" {
        Navigate-Page $win "AudioItem" "CommonAllEffectsCheckbox"
        Apply-AudioChanges $win $req
        $result = Read-MainState $win $false
      }
      "set_equalizer" {
        Navigate-Page $win "AudioItem" "CommonAllEffectsCheckbox"
        $eqState = Apply-EqualizerChanges $win $req
        $result = [ordered]@{
          profile   = (Get-ActiveProfile $win)
          equalizer = $eqState
        }
      }
      "apply_tuning" {
        Navigate-Page $win "AudioItem" "CommonAllEffectsCheckbox"
        if ($null -ne $req.profile -and $req.profile -ne "") {
          [void](Select-Profile $win ([string]$req.profile))
        }
        Apply-AudioChanges $win $req
        $hasEq = ($null -ne $req.eq_enabled) -or ($null -ne $req.eq_preset -and $req.eq_preset -ne "") -or ($null -ne $req.bands)
        if ($hasEq) {
          [void](Apply-EqualizerChanges $win $req)
        }
        $result = Read-MainState $win $hasEq
      }
      "reset" {
        if ($req.confirm -ne $true) {
          throw "Refusing destructive reset without confirm=true."
        }
        Navigate-Page $win "AudioItem" "CommonAllEffectsCheckbox"
        $target = if ($req.target) { [string]$req.target } else { "profile" }
        if ($target -eq "equalizer") {
          Open-EqualizerPopup $win
          try {
            $rst = Find-ByAid $win "ResetButton"
            if (-not $rst) { throw "Equalizer Reset button not found." }
            $rst.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
            Start-Sleep -Milliseconds 250
          } finally {
            Close-EqualizerPopup $win
          }
          $result = Read-MainState $win $true
        } elseif ($target -eq "profile") {
          $rst = Find-ByAid $win "ResetButton"
          if (-not $rst) { throw "Profile Reset button not found." }
          $rst.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
          Start-Sleep -Milliseconds 250
          $result = Read-MainState $win $false
        } else {
          throw "Invalid reset target '$target'. Use 'profile' or 'equalizer'."
        }
      }
      "get_features" {
        $result = Read-Features $win
      }
      "set_features" {
        $result = Apply-FeatureChanges $win $req
      }
      default {
        throw "Unknown action '$($req.action)'."
      }
    }

    Minimize-IfRequested $win $req
    $resp = [ordered]@{ ok = $true; data = $result } | ConvertTo-Json -Depth 8 -Compress
    [Console]::Out.WriteLine($resp)
    [Console]::Out.Flush()
  } catch {
    $errResp = [ordered]@{ ok = $false; error = $_.Exception.Message } | ConvertTo-Json -Depth 4 -Compress
    [Console]::Out.WriteLine($errResp)
    [Console]::Out.Flush()
  }
}

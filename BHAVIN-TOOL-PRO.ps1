<#
  BHAVIN TOOL PRO v1.1 - all-in-one Windows utility dashboard
  Tabs: Install | Config | Fixes | Legacy Panels | Updates

  Requirements: Windows 10/11, Windows PowerShell 5.1, internet for package installs.
  Run:  double-click START-BHAVIN-TOOL-PRO.bat, or right-click > Run with PowerShell.
  The dashboard requests Administrator permission when needed.

  Long-running jobs open in their own console window so the dashboard stays responsive.
#>

# ---------------------------------------------------------------- elevation
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    if ($PSCommandPath) {
        Start-Process -FilePath (Get-Process -Id $PID).Path -Verb RunAs -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-WindowStyle','Hidden','-File',"`"$PSCommandPath`"")
    } else {
        Write-Host 'Please run BHAVIN TOOL PRO from an elevated PowerShell window.' -ForegroundColor Yellow
    }
    exit
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

function E([int]$cp) { [char]::ConvertFromUtf32($cp) }
function Q([string]$s) { "'" + ($s -replace "'", "''") + "'" }
function X([string]$s) { [Security.SecurityElement]::Escape($s) }

$Arch = if ([Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq [Runtime.InteropServices.Architecture]::Arm64) { 'arm64' } else { 'x64' }

# ---------------------------------------------------------------- child-process prelude
# Everything in here runs inside the console window that executes a job.
$Prelude = @'
$ErrorActionPreference = 'Continue'
function Write-Step($m) { Write-Host ""; Write-Host "=== $m ===" -ForegroundColor Cyan }
function Test-WingetReady {
    $cmd = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $cmd) {
        Write-Host 'winget not found - trying to register App Installer...' -ForegroundColor Yellow
        try { Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -ErrorAction Stop } catch {
            Write-Host "App Installer registration: $($_.Exception.Message)" -ForegroundColor DarkYellow
        }
        $env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
        $cmd = Get-Command winget.exe -ErrorAction SilentlyContinue
    }
    if (-not $cmd) {
        $alias = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
        if (Test-Path $alias) { $env:Path += ";$(Split-Path $alias)" }
        $cmd = Get-Command winget.exe -ErrorAction SilentlyContinue
    }
    if (-not $cmd) {
        Write-Host 'winget is unavailable. Use Fixes > Reinstall Winget, then try again.' -ForegroundColor Red
        [void](Read-Host 'Press Enter to close')
        exit 1
    }
    & winget.exe --version
}
function Invoke-Winget {
    param(
        [ValidateSet('install','upgrade','uninstall')]
        [string]$Mode,
        [string]$Name,
        [string[]]$Ids,
        [string]$Source = 'winget',
        [string[]]$Extra = @()
    )
    Write-Step "$Mode : $Name"
    $lastCode = 1
    foreach ($id in $Ids) {
        $w = @($Mode, '--id', $id, '--exact', '--source', $Source, '--accept-source-agreements')
        if ($Mode -ne 'uninstall') { $w += '--accept-package-agreements' }
        $w += @('--silent', '--disable-interactivity')
        if ($Extra) { $w += $Extra }
        Write-Host "Running: winget $($w -join ' ')" -ForegroundColor DarkGray
        try {
            & winget.exe @w | Out-Host
            $lastCode = $LASTEXITCODE
        } catch {
            $lastCode = 1
            Write-Host "[fail] $id : $($_.Exception.Message)" -ForegroundColor Red
        }
        if ($lastCode -eq 0) {
            Write-Host "[ok] $Name (package ID: $id)" -ForegroundColor Green
            return $true
        }
        Write-Host "[!] $id returned exit code $lastCode; trying next matching package ID, if available." -ForegroundColor Yellow
    }
    Write-Host "[fail] $Name - all package IDs failed. Last exit code: $lastCode" -ForegroundColor Red
    return $false
}
function Install-NodeMajor([int]$Major) {
    Write-Step "install : Node.js $Major"
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $idx = Invoke-RestMethod 'https://nodejs.org/dist/index.json' -UseBasicParsing
        $v = $idx | Where-Object { $_.version -like "v$Major.*" } | Select-Object -First 1
        if (-not $v) { throw "No Node.js $Major release found on nodejs.org" }
        $arch = if ([Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq [Runtime.InteropServices.Architecture]::Arm64) { 'arm64' } else { 'x64' }
        $url = "https://nodejs.org/dist/$($v.version)/node-$($v.version)-$arch.msi"
        $f = Join-Path $env:TEMP "node-$($v.version)-$arch.msi"
        Write-Host "Downloading $url"
        Invoke-WebRequest $url -OutFile $f -UseBasicParsing -ErrorAction Stop
        $p = Start-Process msiexec.exe -ArgumentList "/i `"$f`" /qn /norestart" -Wait -PassThru
        if ($p.ExitCode -in 0, 3010) {
            Write-Host "[ok] Node.js $($v.version) (msiexec exit $($p.ExitCode))" -ForegroundColor Green
            if ($p.ExitCode -eq 3010) { Write-Host 'A Windows restart is required to finish installation.' -ForegroundColor Yellow }
        } else {
            throw "Node.js MSI failed with exit code $($p.ExitCode)"
        }
        Write-Host 'Note: the Node.js MSI replaces another installed major version. Use NVM for Windows to manage versions side by side.' -ForegroundColor Yellow
        return $true
    } catch {
        Write-Host "[fail] Node.js $Major : $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}
function Install-FromUrl($Name, $Url, $File, $Silent) {
    Write-Step "install : $Name"
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $f = Join-Path $env:TEMP $File
        Invoke-WebRequest $Url -OutFile $f -UseBasicParsing -ErrorAction Stop
        $p = Start-Process $f -ArgumentList $Silent -Wait -PassThru
        if ($p.ExitCode -notin 0, 3010) { throw "Installer failed with exit code $($p.ExitCode)" }
        Write-Host "[ok] $Name (installer exit $($p.ExitCode))" -ForegroundColor Green
        if ($p.ExitCode -eq 3010) { Write-Host 'A Windows restart is required to finish installation.' -ForegroundColor Yellow }
    } catch { Write-Host "[fail] $Name : $($_.Exception.Message)" -ForegroundColor Red }
}
function Set-Feature([string[]]$Names, [bool]$Enable) {
    foreach ($n in $Names) {
        $f = Get-WindowsOptionalFeature -Online -FeatureName $n -ErrorAction SilentlyContinue
        if (-not $f) { Write-Host "[skip] $n is not available on this edition of Windows" -ForegroundColor Yellow; continue }
        try {
            if ($Enable) { Enable-WindowsOptionalFeature -Online -FeatureName $n -All -NoRestart -ErrorAction Stop | Out-Null }
            else { Disable-WindowsOptionalFeature -Online -FeatureName $n -NoRestart -ErrorAction Stop | Out-Null }
            Write-Host "[ok] $n" -ForegroundColor Green
        } catch { Write-Host "[fail] $n : $($_.Exception.Message)" -ForegroundColor Red }
    }
    Write-Host ""
    Write-Host 'A restart may be required for the change to take effect.' -ForegroundColor Yellow
}
function Set-Reg($Path, $Name, $Value, $Type = 'DWord') {
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
}
function Set-UpdateTasks([bool]$Enable) {
    foreach ($p in '\Microsoft\Windows\WindowsUpdate\', '\Microsoft\Windows\UpdateOrchestrator\', '\Microsoft\Windows\WaaSMedic\') {
        Get-ScheduledTask -TaskPath $p -ErrorAction SilentlyContinue | ForEach-Object {
            try {
                if ($Enable) { Enable-ScheduledTask -InputObject $_ -ErrorAction Stop | Out-Null } else { Disable-ScheduledTask -InputObject $_ -ErrorAction Stop | Out-Null }
                Write-Host ("  {0} {1}" -f $(if ($Enable) { 'enabled ' } else { 'disabled' }), $_.TaskName)
            } catch { Write-Host "  (skipped protected task $($_.TaskName))" -ForegroundColor DarkGray }
        }
    }
}
function Set-ServiceStart($Name, [int]$Start) {
    $p = "HKLM:\SYSTEM\CurrentControlSet\Services\$Name"
    try { Set-ItemProperty -Path $p -Name Start -Value $Start -ErrorAction Stop }
    catch {
        $mode = switch ($Start) { 2 { 'auto' } 3 { 'demand' } 4 { 'disabled' } default { 'demand' } }
        & sc.exe config $Name start= $mode | Out-Null
    }
}
function Reset-UpdateSettings {
    Write-Step 'Removing Windows Update policies'
    $pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    if (Test-Path $pol) { Remove-Item $pol -Recurse -Force -ErrorAction SilentlyContinue; Write-Host 'Removed the Windows Update policy key.' }
    $ux = 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'
    foreach ($v in 'PauseFeatureUpdatesStartTime','PauseFeatureUpdatesEndTime','PauseQualityUpdatesStartTime','PauseQualityUpdatesEndTime','PauseUpdatesStartTime','PauseUpdatesExpiryTime','DeferFeatureUpdatesPeriodInDays','DeferQualityUpdatesPeriodInDays') {
        Remove-ItemProperty -Path $ux -Name $v -ErrorAction SilentlyContinue
    }
    Write-Step 'Restoring update service startup types'
    Set-ServiceStart 'wuauserv' 3
    Set-ServiceStart 'UsoSvc' 2
    Set-ServiceStart 'WaaSMedicSvc' 3
    Start-Service -Name UsoSvc -ErrorAction SilentlyContinue
    Write-Step 'Re-enabling Windows Update scheduled tasks'
    Set-UpdateTasks $true
}
'@

# ---------------------------------------------------------------- job launcher
function Start-Task([string]$Title, [string]$Body) {
    $script = $Prelude + "`r`n" +
        "`$Host.UI.RawUI.WindowTitle = " + (Q "BHAVIN TOOL PRO - $Title") + "`r`n" +
        "Write-Host " + (Q $Title) + " -ForegroundColor Magenta`r`n" +
        $Body + "`r`n" +
        "Write-Host ''`r`nWrite-Host 'Finished. Press Enter to close this window.' -ForegroundColor Green`r`n[void](Read-Host)`r`n"
    $f = Join-Path $env:TEMP ('bhavintoolpro_{0}.ps1' -f [guid]::NewGuid().ToString('N'))
    try {
        Set-Content -Path $f -Value $script -Encoding UTF8 -ErrorAction Stop
        Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$f`"") -ErrorAction Stop
        Set-Status "Launched: $Title"
    } catch {
        Set-Status "Could not launch: $Title"
        [void][Windows.MessageBox]::Show("Could not launch task:`n$($_.Exception.Message)", 'BHAVIN TOOL PRO', 'OK', 'Error')
    }
}

# ---------------------------------------------------------------- data: apps
function App($N, $I, $Id, $S = 'winget', $X = @()) { @{ T = 'winget'; N = $N; I = $I; Id = @($Id); S = $S; X = @($X) } }
function NodeApp($v) { @{ T = 'node'; N = "Node.js $v"; I = 0x1F7E2; V = $v } }
function UrlApp($N, $I, $Url, $File, $Silent) { @{ T = 'dl'; N = $N; I = $I; Url = $Url; File = $File; Silent = $Silent } }

$Categories = @(
    @{ Name = 'Browsers & Communications'; Icon = 0x1F310; Pal = 0; Apps = @(
        (App 'Google Chrome' 0x1F310 'Google.Chrome'),
        (App 'Firefox' 0x1F98A 'Mozilla.Firefox'),
        (App 'Brave' 0x1F981 'Brave.Brave'),
        (App 'Zoom' 0x1F4F9 'Zoom.Zoom'),
        (App 'Discord' 0x1F3A7 'Discord.Discord'),
        (App 'Microsoft Teams' 0x1F465 'Microsoft.Teams'),
        (App 'Slack' 0x1F4E2 'SlackTechnologies.Slack'),
        (App 'Telegram' 0x1F4E8 'Telegram.TelegramDesktop'),
        (App 'WhatsApp' 0x1F4F1 '9NKSQGP7F2NH' 'msstore'),
        (App 'Pidgin' 0x1F54A 'Pidgin.Pidgin'),
        (App 'Thunderbird' 0x1F4E7 'Mozilla.Thunderbird'),
        (App 'Trillian' 0x1F4AD 'CeruleanStudios.Trillian')
    ) },
    @{ Name = 'Development'; Icon = 0x1F4BB; Pal = 2; Apps = @(
        (App "Python 3 ($Arch)" 0x1F40D @('Python.Python.3.14', 'Python.Python.3.13') 'winget' @('--architecture', $Arch)),
        (App 'GitHub Desktop' 0x1F419 'GitHub.GitHubDesktop'),
        (App 'Docker Desktop' 0x1F433 'Docker.DockerDesktop'),
        (NodeApp 22),
        (NodeApp 24),
        (NodeApp 26),
        (App 'NVM for Windows' 0x1F500 'CoreyButler.NVMforWindows'),
        (App 'FileZilla' 0x1F4C1 'TimKosse.FileZilla.Client'),
        (App 'Notepad++' 0x1F4DD 'Notepad++.Notepad++'),
        (App 'Sublime Text 4' 0x1F4C4 'SublimeHQ.SublimeText.4'),
        (App 'WinSCP' 0x1F512 'WinSCP.WinSCP'),
        (App 'PuTTY' 0x1F5A5 'PuTTY.PuTTY'),
        (App 'Eclipse IDE' 0x1F311 @('EclipseFoundation.EclipseIDE', 'EclipseFoundation.EclipseIDEforJavaDevelopers')),
        (App 'Visual Studio Code' 0x1F4BB 'Microsoft.VisualStudioCode'),
        (App 'Cursor' 0x1F3AF 'Anysphere.Cursor')
    ) },
    @{ Name = 'Media'; Icon = 0x1F3AC; Pal = 3; Apps = @(
        (App 'VLC' 0x1F4FA 'VideoLAN.VLC'),
        (App 'foobar2000' 0x1F3B6 'PeterPawlowski.foobar2000'),
        (App 'Winamp' 0x1F3B5 'Winamp.Winamp'),
        (App 'Audacity' 0x1F399 'Audacity.Audacity'),
        (App 'K-Lite Codec Pack' 0x1F39E 'CodecGuide.K-LiteCodecPack.Standard'),
        (App 'Spotify' 0x1F3A7 'Spotify.Spotify'),
        (App 'MediaMonkey' 0x1F435 'VentisMedia.MediaMonkey'),
        (App 'OBS Studio' 0x1F3A5 'OBSProject.OBSStudio')
    ) },
    @{ Name = 'Games'; Icon = 0x1F3AE; Pal = 1; Apps = @(
        (App 'Steam' 0x1F3AE 'Valve.Steam'),
        (App 'Epic Games Launcher' 0x1F3AF 'EpicGames.EpicGamesLauncher'),
        (App 'GOG Galaxy' 0x1F47E 'GOGcom.GOGGalaxy'),
        (App 'EA app' 0x1F3C6 'ElectronicArts.EADesktop'),
        (App 'Battle.net' 0x2694 'Blizzard.BattleNet'),
        (App 'Ubisoft Connect' 0x1F3B2 'Ubisoft.Connect'),
        (App 'Playnite' 0x1F579 'Playnite.Playnite'),
        (App 'Heroic Games Launcher' 0x1F9B8 'HeroicGamesLauncher.HeroicGamesLauncher')
    ) },
    @{ Name = 'Microsoft Tools'; Icon = 0x1FA9F; Pal = 5; Apps = @(
        (App 'PowerShell 7' 0x1F4DF 'Microsoft.PowerShell'),
        (App 'Windows Terminal' 0x1F4BB 'Microsoft.WindowsTerminal'),
        (App 'Visual Studio 2022 Community' 0x1F9F0 'Microsoft.VisualStudio.2022.Community'),
        (App 'Sysinternals Suite' 0x1F52C 'Microsoft.Sysinternals.Suite'),
        (App 'Microsoft 365 (Office)' 0x1F4CA 'Microsoft.Office'),
        (App 'OneDrive' 0x2601 'Microsoft.OneDrive'),
        (App 'Microsoft Edge' 0x1F30A 'Microsoft.Edge'),
        (App 'Azure CLI' 0x2601 'Microsoft.AzureCLI'),
        (App 'Visual C++ Redistributable (x64)' 0x1F9E9 'Microsoft.VCRedist.2015+.x64')
    ) },
    @{ Name = 'Self-hosted Tools'; Icon = 0x1F3E0; Pal = 4; Apps = @(
        (App 'LocalSend' 0x1F4E4 'LocalSend.LocalSend'),
        (App 'Kodi Media Center' 0x1F4FD 'XBMCFoundation.Kodi'),
        (App 'Plex Media Server' 0x1F5C4 'Plex.PlexMediaServer'),
        (App 'Plex Desktop' 0x1F4FA 'Plex.Plex')
    ) },
    @{ Name = 'Utilities'; Icon = 0x1F6E0; Pal = 7; Apps = @(
        (App 'Wireshark' 0x1F988 'WiresharkFoundation.Wireshark'),
        (App 'PowerToys' 0x26A1 'Microsoft.PowerToys'),
        (App 'AnyDesk' 0x1F5A5 'AnyDeskSoftwareGmbH.AnyDesk'),
        (App 'TeamViewer' 0x1F4E1 'TeamViewer.TeamViewer'),
        (App 'Windows App' 0x1FA9F '9N1F85V9T8BN' 'msstore'),
        (App 'RustDesk' 0x1F980 'RustDesk.RustDesk'),
        (App 'WireGuard' 0x1F409 'WireGuard.WireGuard'),
        (App 'TeraCopy' 0x1F4CB 'CodeSector.TeraCopy'),
        (App 'Revo Uninstaller' 0x1F9F9 'RevoUninstaller.RevoUninstaller'),
        (App 'InfraRecorder' 0x1F4BF @('InfraRecorder.InfraRecorder', 'InfraRecorder')),
        (App 'Open-Shell' 0x1F4D1 'Open-Shell.Open-Shell-Menu'),
        (App '7-Zip' 0x1F5DC '7zip.7zip'),
        (App 'WinRAR' 0x1F4DA 'RARLab.WinRAR'),
        (App 'Cloudflare WARP' 0x2601 'Cloudflare.Warp'),
        (App 'Rufus' 0x1F4BE 'Rufus.Rufus'),
        (App 'Internet Download Manager' 0x1F4E5 'Tonec.InternetDownloadManager'),
        (App 'Free Download Manager' 0x1F4E5 'SoftDeluxe.FreeDownloadManager'),
        (App 'JDownloader' 0x1F4E5 'AppWork.JDownloader'),
        (App 'Motrix' 0x1F4E5 'agalwood.Motrix'),
        (App '.NET Desktop Runtime 8' 0x1F7E3 'Microsoft.DotNet.DesktopRuntime.8'),
        (App '.NET Desktop Runtime 9' 0x1F7E3 'Microsoft.DotNet.DesktopRuntime.9'),
        (App '.NET Desktop Runtime 10' 0x1F7E3 'Microsoft.DotNet.DesktopRuntime.10')
    ) }
)

$Palette = @(
    @('#7F5AF0', '#2CB1FF'),
    @('#FF6B6B', '#FFA43C'),
    @('#00B4A0', '#2D7FF9'),
    @('#F857A6', '#E03A4E'),
    @('#12A08A', '#38C172'),
    @('#E5527A', '#6A82FB'),
    @('#F7971E', '#F9573B'),
    @('#4776E6', '#8E54E9')
)

# ---------------------------------------------------------------- main window XAML
$MainXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="BHAVIN TOOL PRO - Windows Utility Dashboard" Width="1200" Height="820" MinWidth="900" MinHeight="620"
        WindowStartupLocation="CenterScreen" Background="#0A1128" FontFamily="Segoe UI" FontSize="13">
  <Window.Resources>
    <Style TargetType="ScrollBar">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Grid Width="10" Background="Transparent">
              <Track x:Name="PART_Track" IsDirectionReversed="True">
                <Track.DecreaseRepeatButton><RepeatButton Command="ScrollBar.PageUpCommand" Opacity="0"/></Track.DecreaseRepeatButton>
                <Track.Thumb>
                  <Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border CornerRadius="5" Background="#3B5BB0" Margin="2,0"/></ControlTemplate></Thumb.Template></Thumb>
                </Track.Thumb>
                <Track.IncreaseRepeatButton><RepeatButton Command="ScrollBar.PageDownCommand" Opacity="0"/></Track.IncreaseRepeatButton>
              </Track>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="TabControl">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="Padding" Value="0"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TabControl">
            <Grid>
              <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
              <Border Grid.Row="0" Background="#0E1736" Padding="14,10,14,10" BorderBrush="#1B2A5C" BorderThickness="0,0,0,1">
                <TabPanel IsItemsHost="True"/>
              </Border>
              <ContentPresenter Grid.Row="1" ContentSource="SelectedContent"/>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="TabItem">
      <Setter Property="Foreground" Value="#9FB2E8"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TabItem">
            <Border x:Name="B" CornerRadius="10" Padding="18,9" Margin="0,0,8,0" Background="Transparent">
              <ContentPresenter ContentSource="Header" TextElement.Foreground="{TemplateBinding Foreground}"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Background" Value="#1A2A60"/></Trigger>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="B" Property="Background">
                  <Setter.Value>
                    <LinearGradientBrush StartPoint="0,0" EndPoint="1,1"><GradientStop Color="#4F8CFF" Offset="0"/><GradientStop Color="#8E54E9" Offset="1"/></LinearGradientBrush>
                  </Setter.Value>
                </Setter>
                <Setter Property="Foreground" Value="White"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Btn" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Padding" Value="16,9"/>
      <Setter Property="Margin" Value="0,0,8,0"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="B" Background="{TemplateBinding Background}" CornerRadius="10" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Opacity" Value="0.85"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="B" Property="Opacity" Value="0.7"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Switch" TargetType="ToggleButton">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ToggleButton">
            <Grid Width="52" Height="28">
              <Border x:Name="Track" CornerRadius="14" Background="#55000000" BorderBrush="#88FFFFFF" BorderThickness="1.5"/>
              <Ellipse x:Name="Thumb" Width="20" Height="20" Fill="White" HorizontalAlignment="Left" Margin="4,0,0,0"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Thumb" Property="HorizontalAlignment" Value="Right"/>
                <Setter TargetName="Thumb" Property="Margin" Value="0,0,4,0"/>
                <Setter TargetName="Track" Property="Background" Value="#1DD1A1"/>
                <Setter TargetName="Track" Property="BorderBrush" Value="#CCFFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Grid>
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>

    <!-- scenic mountain header -->
    <Border Grid.Row="0" Height="150" ClipToBounds="True">
      <Grid>
        <Viewbox Stretch="UniformToFill" VerticalAlignment="Bottom">
          <Canvas Width="1200" Height="160">
            <Rectangle Width="1200" Height="160">
              <Rectangle.Fill>
                <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                  <GradientStop Color="#070B26" Offset="0"/><GradientStop Color="#27195C" Offset="0.45"/>
                  <GradientStop Color="#9B3FA6" Offset="0.8"/><GradientStop Color="#FF8A5C" Offset="1"/>
                </LinearGradientBrush>
              </Rectangle.Fill>
            </Rectangle>
            <Ellipse Width="2" Height="2" Fill="White" Canvas.Left="60" Canvas.Top="18" Opacity="0.9"/>
            <Ellipse Width="3" Height="3" Fill="White" Canvas.Left="140" Canvas.Top="40" Opacity="0.7"/>
            <Ellipse Width="2" Height="2" Fill="White" Canvas.Left="250" Canvas.Top="14" Opacity="0.8"/>
            <Ellipse Width="2" Height="2" Fill="White" Canvas.Left="330" Canvas.Top="36" Opacity="0.6"/>
            <Ellipse Width="3" Height="3" Fill="White" Canvas.Left="470" Canvas.Top="20" Opacity="0.9"/>
            <Ellipse Width="2" Height="2" Fill="White" Canvas.Left="560" Canvas.Top="46" Opacity="0.7"/>
            <Ellipse Width="2" Height="2" Fill="White" Canvas.Left="690" Canvas.Top="12" Opacity="0.8"/>
            <Ellipse Width="3" Height="3" Fill="White" Canvas.Left="780" Canvas.Top="34" Opacity="0.7"/>
            <Ellipse Width="2" Height="2" Fill="White" Canvas.Left="880" Canvas.Top="16" Opacity="0.9"/>
            <Ellipse Width="2" Height="2" Fill="White" Canvas.Left="1120" Canvas.Top="30" Opacity="0.8"/>
            <Ellipse Width="2" Height="2" Fill="White" Canvas.Left="1170" Canvas.Top="60" Opacity="0.6"/>
            <Ellipse Width="40" Height="40" Fill="#FFF1CC" Canvas.Left="990" Canvas.Top="22">
              <Ellipse.Effect><DropShadowEffect Color="#FFF1CC" BlurRadius="30" ShadowDepth="0" Opacity="0.8"/></Ellipse.Effect>
            </Ellipse>
            <Polygon Fill="#43307F" Points="0,160 0,112 80,72 150,106 240,56 340,112 430,82 520,116 620,62 720,106 820,76 930,116 1040,70 1130,106 1200,86 1200,160"/>
            <Polygon Fill="#2A1D63" Points="0,160 0,132 120,92 200,126 330,76 430,126 560,96 680,132 800,86 900,126 1010,94 1100,132 1200,106 1200,160"/>
            <Polygon Fill="#E9E4FF" Opacity="0.85" Points="330,76 306,96 320,93 330,101 342,93 356,97"/>
            <Polygon Fill="#E9E4FF" Opacity="0.85" Points="800,86 778,104 790,102 800,108 812,101 824,105"/>
            <Polygon Fill="#E9E4FF" Opacity="0.85" Points="1010,94 992,108 1002,106 1010,111 1020,106 1030,109"/>
            <Polygon Fill="#130E38" Points="0,160 0,142 150,112 260,142 400,120 520,146 700,114 820,144 980,117 1100,146 1200,126 1200,160"/>
            <Rectangle Width="1200" Height="46" Canvas.Top="114">
              <Rectangle.Fill>
                <LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#000A1128" Offset="0"/><GradientStop Color="#FF0A1128" Offset="1"/></LinearGradientBrush>
              </Rectangle.Fill>
            </Rectangle>
          </Canvas>
        </Viewbox>
        <StackPanel VerticalAlignment="Center" Margin="34,0,0,6">
          <TextBlock Text="BHAVIN TOOL PRO" FontSize="42" FontWeight="Bold">
            <TextBlock.Foreground>
              <LinearGradientBrush StartPoint="0,0" EndPoint="1,0"><GradientStop Color="#FFFFFF" Offset="0"/><GradientStop Color="#8FD3FF" Offset="1"/></LinearGradientBrush>
            </TextBlock.Foreground>
            <TextBlock.Effect><DropShadowEffect Color="#000000" BlurRadius="14" ShadowDepth="2" Opacity="0.7"/></TextBlock.Effect>
          </TextBlock>
          <TextBlock Text="Install  -  Configure  -  Repair  -  Update   |   your all-in-one Windows utility" FontSize="14" Foreground="#D6E4FF">
            <TextBlock.Effect><DropShadowEffect Color="#000000" BlurRadius="8" ShadowDepth="1" Opacity="0.8"/></TextBlock.Effect>
          </TextBlock>
        </StackPanel>
      </Grid>
    </Border>

    <TabControl Grid.Row="1" x:Name="Tabs">
      <TabItem Header="&#x1F4E6;  Install">
        <Grid Margin="18,14,8,0">
          <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
          <DockPanel Margin="0,0,10,12">
            <StackPanel Orientation="Horizontal" DockPanel.Dock="Right" VerticalAlignment="Center">
              <TextBlock Text="&#x1F50D;" FontFamily="Segoe UI Emoji" Foreground="#9FB2E8" VerticalAlignment="Center" Margin="0,0,6,0"/>
              <TextBox x:Name="TxtSearch" Width="230" Padding="8,6" Background="#16224A" Foreground="White" BorderBrush="#2C3C75" CaretBrush="White" ToolTip="Filter apps"/>
            </StackPanel>
            <StackPanel Orientation="Horizontal">
              <Button x:Name="BtnInstall" Style="{StaticResource Btn}" Background="#2D7FF9" Content="&#x2B07;  Install Selected"/>
              <Button x:Name="BtnUpgrade" Style="{StaticResource Btn}" Background="#12A08A" Content="&#x1F504;  Upgrade Selected"/>
              <Button x:Name="BtnUninstall" Style="{StaticResource Btn}" Background="#E03A4E" Content="&#x1F5D1;  Uninstall Selected"/>
              <Button x:Name="BtnClear" Style="{StaticResource Btn}" Background="#3A4A80" Content="Clear Selection"/>
            </StackPanel>
          </DockPanel>
          <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
            <StackPanel x:Name="InstallHost" Margin="0,0,12,18"/>
          </ScrollViewer>
        </Grid>
      </TabItem>
      <TabItem Header="&#x2699;  Config">
        <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel x:Name="ConfigHost" Margin="22,16,26,22"/>
        </ScrollViewer>
      </TabItem>
      <TabItem Header="&#x1F527;  Fixes">
        <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel x:Name="FixesHost" Margin="22,16,26,22"/>
        </ScrollViewer>
      </TabItem>
      <TabItem Header="&#x1F5A5;  Legacy Panels">
        <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel x:Name="LegacyHost" Margin="22,16,26,22"/>
        </ScrollViewer>
      </TabItem>
      <TabItem Header="&#x1F504;  Updates">
        <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
          <StackPanel x:Name="UpdatesHost" Margin="22,16,26,22"/>
        </ScrollViewer>
      </TabItem>
    </TabControl>

    <Border Grid.Row="2" Background="#0E1736" BorderBrush="#1B2A5C" BorderThickness="0,1,0,0" Padding="18,7">
      <DockPanel>
        <TextBlock x:Name="StatusSel" DockPanel.Dock="Right" Foreground="#9FB2E8" Text="0 selected"/>
        <TextBlock x:Name="StatusText" Foreground="#C7D6FF" Text="Ready"/>
      </DockPanel>
    </Border>
  </Grid>
</Window>
'@

try {
    $Window = [Windows.Markup.XamlReader]::Parse($MainXaml)
} catch {
    [void][Windows.MessageBox]::Show("The dashboard interface could not be created:`n$($_.Exception.Message)", 'BHAVIN TOOL PRO - Startup Error', 'OK', 'Error')
    throw
}
function N($name) { $Window.FindName($name) }
$Tabs = N 'Tabs'; $InstallHost = N 'InstallHost'; $ConfigHost = N 'ConfigHost'; $FixesHost = N 'FixesHost'
$LegacyHost = N 'LegacyHost'; $UpdatesHost = N 'UpdatesHost'
$StatusText = N 'StatusText'; $StatusSel = N 'StatusSel'; $TxtSearch = N 'TxtSearch'

function Set-Status([string]$t) { $StatusText.Text = $t }

# ---------------------------------------------------------------- UI helpers
function New-Gradient([string]$c1, [string]$c2) {
    "<LinearGradientBrush StartPoint=`"0,0`" EndPoint=`"1,1`"><GradientStop Color=`"$c1`" Offset=`"0`"/><GradientStop Color=`"$c2`" Offset=`"1`"/></LinearGradientBrush>"
}
$NS = 'xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"'

function New-SectionHeader([string]$icon, [string]$title, [string]$sub = '') {
    $sp = New-Object Windows.Controls.StackPanel
    $sp.Margin = New-Object Windows.Thickness 0, 14, 0, 8
    $x = "<StackPanel $NS><StackPanel Orientation=`"Horizontal`"><TextBlock Text=`"$(X $icon)`" FontFamily=`"Segoe UI Emoji`" FontSize=`"20`" Margin=`"0,0,10,0`"/><TextBlock Text=`"$(X $title)`" FontSize=`"19`" FontWeight=`"Bold`" Foreground=`"White`"/></StackPanel>"
    if ($sub) { $x += "<TextBlock Text=`"$(X $sub)`" Foreground=`"#8FA3D8`" TextWrapping=`"Wrap`" Margin=`"30,3,0,0`"/>" }
    $x += "<Border Height=`"2`" Margin=`"0,8,0,0`" CornerRadius=`"1`" HorizontalAlignment=`"Stretch`"><Border.Background><LinearGradientBrush StartPoint=`"0,0`" EndPoint=`"1,0`"><GradientStop Color=`"#4F8CFF`" Offset=`"0`"/><GradientStop Color=`"#00104F8C`" Offset=`"1`"/></LinearGradientBrush></Border.Background></Border></StackPanel>"
    [Windows.Markup.XamlReader]::Parse($x)
}

function New-ActionButton([string]$text, [string]$color, [scriptblock]$onClick) {
    $b = New-Object Windows.Controls.Button
    $b.Style = $Window.FindResource('Btn')
    $b.Content = $text
    $b.Background = (New-Object Windows.Media.BrushConverter).ConvertFromString($color)
    $b.Add_Click($onClick)
    $b
}

function New-Tile($title, $desc, [int]$icon, [int]$pal, $action) {
    $c = $Palette[$pal % $Palette.Count]
    $x = "<Border $NS Width=`"262`" Height=`"108`" Margin=`"6`" CornerRadius=`"14`" Cursor=`"Hand`" Opacity=`"0.92`"><Border.Background>$(New-Gradient $c[0] $c[1])</Border.Background><Border.Effect><DropShadowEffect Color=`"#000000`" BlurRadius=`"14`" ShadowDepth=`"3`" Opacity=`"0.45`"/></Border.Effect><Grid Margin=`"14,10`"><Grid.ColumnDefinitions><ColumnDefinition Width=`"54`"/><ColumnDefinition Width=`"*`"/></Grid.ColumnDefinitions><TextBlock Text=`"$(X (E $icon))`" FontFamily=`"Segoe UI Emoji`" FontSize=`"34`" VerticalAlignment=`"Center`"/><StackPanel Grid.Column=`"1`" VerticalAlignment=`"Center`"><TextBlock Text=`"$(X $title)`" FontSize=`"15`" FontWeight=`"Bold`" Foreground=`"White`" TextWrapping=`"Wrap`"/><TextBlock Text=`"$(X $desc)`" FontSize=`"11.5`" Foreground=`"#E8EEFF`" TextWrapping=`"Wrap`" Margin=`"0,3,0,0`"/></StackPanel></Grid></Border>"
    $t = [Windows.Markup.XamlReader]::Parse($x)
    $t.Tag = $action
    $t.Add_MouseEnter({ param($s, $e) $s.Opacity = 1 })
    $t.Add_MouseLeave({ param($s, $e) $s.Opacity = 0.92 })
    $t.Add_MouseLeftButtonUp({ param($s, $e) Invoke-TileAction $s.Tag })
    $t
}

function Invoke-TileAction($a) {
    switch ($a.Mode) {
        'task' { Start-Task $a.Title $a.Body }
        'run'  {
            try {
                if ($a.Args) { Start-Process -FilePath $a.Exe -ArgumentList $a.Args } else { Start-Process -FilePath $a.Exe }
                Set-Status "Opened: $($a.Title)"
            } catch { [void][Windows.MessageBox]::Show("Could not open $($a.Title):`n$($_.Exception.Message)", 'BHAVIN TOOL PRO', 'OK', 'Warning') }
        }
    }
}

function New-Wrap { $w = New-Object Windows.Controls.WrapPanel; $w }

# ---------------------------------------------------------------- INSTALL tab
$script:Cards = New-Object System.Collections.ArrayList
$script:CatPanels = New-Object System.Collections.ArrayList

function Update-SelCount {
    $n = @($script:Cards | Where-Object { $_.Tag.Sel }).Count
    $StatusSel.Text = "$n selected"
}
function Set-CardSel($card, [bool]$sel) {
    $card.Tag.Sel = $sel
    $card.Opacity = if ($sel) { 1 } else { 0.6 }
    $card.BorderBrush = if ($sel) { [Windows.Media.Brushes]::White } else { [Windows.Media.Brushes]::Transparent }
    $card.Tag.Chk.Text = if ($sel) { (E 0x2713) } else { '' }
}
function New-AppCard($app, [int]$pal) {
    $c = $Palette[$pal % $Palette.Count]
    $x = "<Border $NS Width=`"208`" Height=`"60`" Margin=`"5`" CornerRadius=`"12`" BorderThickness=`"2`" Cursor=`"Hand`"><Border.Background>$(New-Gradient $c[0] $c[1])</Border.Background><Grid Margin=`"10,0`"><Grid.ColumnDefinitions><ColumnDefinition Width=`"40`"/><ColumnDefinition Width=`"*`"/><ColumnDefinition Width=`"22`"/></Grid.ColumnDefinitions><TextBlock Text=`"$(X (E $app.I))`" FontFamily=`"Segoe UI Emoji`" FontSize=`"22`" VerticalAlignment=`"Center`"/><TextBlock Grid.Column=`"1`" Text=`"$(X $app.N)`" Foreground=`"White`" FontWeight=`"SemiBold`" FontSize=`"13`" VerticalAlignment=`"Center`" TextWrapping=`"Wrap`"/><TextBlock x:Name=`"Chk`" Grid.Column=`"2`" Foreground=`"White`" FontSize=`"17`" FontWeight=`"Bold`" VerticalAlignment=`"Center`"/></Grid></Border>"
    $b = [Windows.Markup.XamlReader]::Parse($x)
    $b.Tag = @{ App = $app; Sel = $false; Name = $app.N.ToLower(); Chk = $b.FindName('Chk') }
    Set-CardSel $b $false
    $b.Add_MouseLeftButtonUp({ param($s, $e) Set-CardSel $s (-not $s.Tag.Sel); Update-SelCount })
    $b
}

foreach ($cat in $Categories) {
    $head = New-Object Windows.Controls.DockPanel
    $head.Margin = New-Object Windows.Thickness 0, 12, 0, 4
    $link = New-Object Windows.Controls.TextBlock
    $link.Text = 'select all'
    $link.Foreground = (New-Object Windows.Media.BrushConverter).ConvertFromString('#7FB0FF')
    $link.Cursor = [Windows.Input.Cursors]::Hand
    $link.VerticalAlignment = 'Center'
    [Windows.Controls.DockPanel]::SetDock($link, 'Right')
    [void]$head.Children.Add($link)
    [void]$head.Children.Add((New-SectionHeader (E $cat.Icon) $cat.Name))
    [void]$InstallHost.Children.Add($head)

    $wrap = New-Wrap
    $cards = New-Object System.Collections.ArrayList
    foreach ($app in $cat.Apps) {
        $card = New-AppCard $app $cat.Pal
        [void]$wrap.Children.Add($card)
        [void]$script:Cards.Add($card)
        [void]$cards.Add($card)
    }
    [void]$InstallHost.Children.Add($wrap)
    $link.Tag = $cards
    $link.Add_MouseLeftButtonUp({
        param($s, $e)
        $all = @($s.Tag | Where-Object { -not $_.Tag.Sel }).Count -eq 0
        foreach ($c in $s.Tag) { Set-CardSel $c (-not $all) }
        Update-SelCount
    })
    [void]$script:CatPanels.Add(@{ Head = $head; Wrap = $wrap; Cards = $cards })
}

$TxtSearch.Add_TextChanged({
    $q = $TxtSearch.Text.Trim().ToLower()
    foreach ($cp in $script:CatPanels) {
        $any = $false
        foreach ($c in $cp.Cards) {
            $show = ($q -eq '') -or $c.Tag.Name.Contains($q)
            $c.Visibility = if ($show) { 'Visible' } else { 'Collapsed' }
            if ($show) { $any = $true }
        }
        $v = if ($any) { 'Visible' } else { 'Collapsed' }
        $cp.Head.Visibility = $v; $cp.Wrap.Visibility = $v
    }
})

function Build-AppBody($apps, [string]$mode) {
    $l = New-Object 'System.Collections.Generic.List[string]'
    $l.Add('Test-WingetReady')
    $l.Add('$script:InstallFailures = 0')
    foreach ($a in $apps) {
        switch ($a.T) {
            'winget' {
                $ids = ($a.Id | ForEach-Object { Q $_ }) -join ','
                $xs = ($a.X | ForEach-Object { Q $_ }) -join ','
                $l.Add("if (-not (Invoke-Winget -Mode $(Q $mode) -Name $(Q $a.N) -Ids @($ids) -Source $(Q $a.S) -Extra @($xs))) { `$script:InstallFailures++ }")
            }
            'node' {
                if ($mode -eq 'uninstall') { $l.Add("Write-Host 'Node.js $($a.V): remove it from Settings > Apps (it is installed from the official MSI).' -ForegroundColor Yellow") }
                else { $l.Add("if (-not (Install-NodeMajor $($a.V))) { `$script:InstallFailures++ }") }
            }
            'dl' {
                if ($mode -eq 'uninstall') { $l.Add("Write-Host '$($a.N): remove it from Settings > Apps.' -ForegroundColor Yellow") }
                else { $l.Add("Install-FromUrl -Name $(Q $a.N) -Url $(Q $a.Url) -File $(Q $a.File) -Silent $(Q $a.Silent)") }
            }
        }
    }
    if ($mode -ne 'uninstall') {
        $l.Add("Write-Host ''")
        $l.Add("if (`$script:InstallFailures -gt 0) { Write-Host (`"$(`$script:InstallFailures) package(s) failed. Review the messages above.`") -ForegroundColor Red } else { Write-Host 'All selected installer commands completed successfully.' -ForegroundColor Green }")
    }
    $l -join "`r`n"
}
function Get-SelectedApps { @($script:Cards | Where-Object { $_.Tag.Sel } | ForEach-Object { $_.Tag.App }) }

function Invoke-AppAction([string]$mode, [string]$label) {
    $sel = Get-SelectedApps
    if ($sel.Count -eq 0) { [void][Windows.MessageBox]::Show('Pick at least one app first (click a card).', 'BHAVIN TOOL PRO', 'OK', 'Information'); return }
    if ($mode -eq 'install' -and @($sel | Where-Object { $_.T -eq 'node' }).Count -gt 1) {
        $r = [Windows.MessageBox]::Show("You selected several Node.js versions. The official installer replaces the previous major version, so only the last one installed (highest number) will stay active.`n`nContinue?", 'BHAVIN TOOL PRO', 'YesNo', 'Question')
        if ($r -ne 'Yes') { return }
    }
    if ($mode -eq 'uninstall') {
        $r = [Windows.MessageBox]::Show("Uninstall $($sel.Count) selected app(s)? Apps installed through winget will be removed. Node.js and any manually downloaded apps must be removed from Settings > Apps.", 'BHAVIN TOOL PRO', 'YesNo', 'Warning')
        if ($r -ne 'Yes') { return }
    }
    Start-Task "$label $($sel.Count) app(s)" (Build-AppBody $sel $mode)
}
(N 'BtnInstall').Add_Click({ Invoke-AppAction 'install' 'Install' })
(N 'BtnUpgrade').Add_Click({ Invoke-AppAction 'upgrade' 'Upgrade' })
(N 'BtnUninstall').Add_Click({ Invoke-AppAction 'uninstall' 'Uninstall' })
(N 'BtnClear').Add_Click({ foreach ($c in $script:Cards) { Set-CardSel $c $false }; Update-SelCount })

# ---------------------------------------------------------------- CONFIG tab
function FeatBody([string[]]$names, [bool]$on) {
    $list = ($names | ForEach-Object { Q $_ }) -join ','
    $enabled = if ($on) { '$true' } else { '$false' }
    "Set-Feature @($list) $enabled"
}

$RegBackupOn = @'
Write-Step 'Enabling registry backup'
Set-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Configuration Manager' 'EnablePeriodicBackup' 1
$a = New-ScheduledTaskAction -Execute 'schtasks.exe' -Argument '/Run /TN "\Microsoft\Windows\Registry\RegIdleBackup"'
$t = New-ScheduledTaskTrigger -Daily -At ([datetime]'00:30')
$p = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
Register-ScheduledTask -TaskName 'BhavinToolPro-RegistryBackup' -Action $a -Trigger $t -Principal $p -Description 'Daily registry backup at 12:30 AM (BHAVIN TOOL PRO)' -Force | Out-Null
Write-Host '[ok] Registry backups enabled; a daily task runs at 12:30 AM.' -ForegroundColor Green
Write-Host 'Backups are written to C:\Windows\System32\config\RegBack.'
'@
$RegBackupOff = @'
Write-Step 'Disabling registry backup'
Unregister-ScheduledTask -TaskName 'BhavinToolPro-RegistryBackup' -Confirm:$false -ErrorAction SilentlyContinue
Set-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Configuration Manager' 'EnablePeriodicBackup' 0
Write-Host '[ok] Registry backup task removed and periodic backup disabled.' -ForegroundColor Green
'@
$MediaOn = (FeatBody @('MediaPlayback', 'WindowsMediaPlayer', 'LegacyComponents', 'DirectPlay') $true) + @'

Write-Step 'Windows Media Player capability (Windows 11)'
Get-WindowsCapability -Online -Name 'Media.WindowsMediaPlayer*' -ErrorAction SilentlyContinue | Where-Object State -ne 'Installed' | ForEach-Object { Add-WindowsCapability -Online -Name $_.Name | Out-Null; Write-Host "[ok] $($_.Name)" -ForegroundColor Green }
Test-WingetReady
Invoke-Winget -Mode 'install' -Name 'DirectX End-User Runtime' -Ids @('Microsoft.DirectX')
'@
$WslOn = (FeatBody @('Microsoft-Windows-Subsystem-Linux', 'VirtualMachinePlatform') $true) + @'

Write-Step 'WSL update and default version'
try { wsl.exe --update; wsl.exe --set-default-version 2 } catch { Write-Host 'Run "wsl --install" after restarting.' -ForegroundColor Yellow }
Write-Host 'After the restart run: wsl --install -d Ubuntu' -ForegroundColor Cyan
'@

$Features = @(
    @{ N = '.NET Framework 2 / 3 / 4'; D = 'NetFx3 (2.0-3.5) plus .NET 4.x advanced services and ASP.NET.'; I = 0x1F7E3; Pal = 5; Names = @('NetFx3', 'NetFx4-AdvSrvs', 'NetFx4Extended-ASPNET45'); On = (FeatBody @('NetFx3', 'NetFx4-AdvSrvs', 'NetFx4Extended-ASPNET45') $true); Off = (FeatBody @('NetFx3', 'NetFx4-AdvSrvs', 'NetFx4Extended-ASPNET45') $false) },
    @{ N = 'Hyper-V'; D = 'Microsoft hypervisor and management tools (Pro / Enterprise / Education).'; I = 0x1F5A5; Pal = 2; Names = @('Microsoft-Hyper-V-All'); On = (FeatBody @('Microsoft-Hyper-V-All') $true); Off = (FeatBody @('Microsoft-Hyper-V-All') $false) },
    @{ N = 'F8 Boot Recovery Menu'; D = 'Legacy boot menu policy so F8 opens Advanced Boot Options / Safe Mode.'; I = 0x1F6A8; Pal = 1
       Check = { (& bcdedit.exe /enum '{current}' 2>$null | Out-String) -match 'bootmenupolicy\s+Legacy' }
       On = "bcdedit /set '{current}' bootmenupolicy legacy`r`nWrite-Host 'F8 boot menu enabled.' -ForegroundColor Green"
       Off = "bcdedit /set '{current}' bootmenupolicy standard`r`nWrite-Host 'F8 boot menu disabled (standard policy).' -ForegroundColor Green" },
    @{ N = 'Media Components'; D = 'Windows Media Player, DirectX runtime, DirectPlay and legacy media components.'; I = 0x1F3AC; Pal = 3; Names = @('MediaPlayback', 'WindowsMediaPlayer', 'LegacyComponents', 'DirectPlay'); On = $MediaOn; Off = (FeatBody @('MediaPlayback', 'WindowsMediaPlayer', 'LegacyComponents', 'DirectPlay') $false) },
    @{ N = 'Network File System (NFS)'; D = 'NFS client, infrastructure and administration tools.'; I = 0x1F4C2; Pal = 7; Names = @('ServicesForNFS-ClientOnly', 'ClientForNFS-Infrastructure', 'NFS-Administration'); On = (FeatBody @('ServicesForNFS-ClientOnly', 'ClientForNFS-Infrastructure', 'NFS-Administration') $true); Off = (FeatBody @('ServicesForNFS-ClientOnly', 'ClientForNFS-Infrastructure', 'NFS-Administration') $false) },
    @{ N = 'Registry Backup'; D = 'Turns on periodic registry hive backups and runs them daily at 12:30 AM.'; I = 0x1F4BE; Pal = 4
       Check = { [bool](Get-ScheduledTask -TaskName 'BhavinToolPro-RegistryBackup' -ErrorAction SilentlyContinue) }
       On = $RegBackupOn; Off = $RegBackupOff },
    @{ N = 'Windows Sandbox'; D = 'Disposable, isolated desktop for testing untrusted software.'; I = 0x1F9EA; Pal = 0; Names = @('Containers-DisposableClientVM'); On = (FeatBody @('Containers-DisposableClientVM') $true); Off = (FeatBody @('Containers-DisposableClientVM') $false) },
    @{ N = 'Windows Subsystem for Linux'; D = 'WSL plus Virtual Machine Platform for WSL 2 distributions.'; I = 0x1F427; Pal = 6; Names = @('Microsoft-Windows-Subsystem-Linux', 'VirtualMachinePlatform'); On = $WslOn; Off = (FeatBody @('Microsoft-Windows-Subsystem-Linux', 'VirtualMachinePlatform') $false) }
)

function New-FeatureCard($f) {
    $c = $Palette[$f.Pal % $Palette.Count]
    $x = "<Border $NS Width=`"420`" Height=`"104`" Margin=`"6`" CornerRadius=`"14`"><Border.Background>$(New-Gradient $c[0] $c[1])</Border.Background><Border.Effect><DropShadowEffect Color=`"#000000`" BlurRadius=`"14`" ShadowDepth=`"3`" Opacity=`"0.45`"/></Border.Effect><Grid Margin=`"16,10`"><Grid.ColumnDefinitions><ColumnDefinition Width=`"54`"/><ColumnDefinition Width=`"*`"/><ColumnDefinition Width=`"Auto`"/></Grid.ColumnDefinitions><TextBlock Text=`"$(X (E $f.I))`" FontFamily=`"Segoe UI Emoji`" FontSize=`"32`" VerticalAlignment=`"Center`"/><StackPanel Grid.Column=`"1`" VerticalAlignment=`"Center`" Margin=`"0,0,10,0`"><TextBlock Text=`"$(X $f.N)`" FontSize=`"15`" FontWeight=`"Bold`" Foreground=`"White`" TextWrapping=`"Wrap`"/><TextBlock Text=`"$(X $f.D)`" FontSize=`"11.5`" Foreground=`"#E8EEFF`" TextWrapping=`"Wrap`" Margin=`"0,3,0,0`"/></StackPanel><ContentControl x:Name=`"Slot`" Grid.Column=`"2`" VerticalAlignment=`"Center`"/></Grid></Border>"
    $card = [Windows.Markup.XamlReader]::Parse($x)
    $tg = New-Object Windows.Controls.Primitives.ToggleButton
    $tg.Style = $Window.FindResource('Switch')
    $tg.Tag = $f
    $tg.ToolTip = 'Toggle to enable / disable. A console window shows progress.'
    $tg.Add_Click({
        param($s, $e)
        $feat = $s.Tag
        $on = [bool]$s.IsChecked
        $verb = if ($on) { 'Enable' } else { 'Disable' }
        Start-Task "$verb $($feat.N)" $(if ($on) { $feat.On } else { $feat.Off })
    })
    $card.FindName('Slot').Content = $tg
    $f.Toggle = $tg
    $card
}

function Invoke-FeatureScan {
    $Window.Cursor = [Windows.Input.Cursors]::Wait
    Set-Status 'Scanning current Windows feature state...'
    $Window.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::Render)
    try {
        $st = @{}
        Get-WindowsOptionalFeature -Online -ErrorAction SilentlyContinue | ForEach-Object { $st[$_.FeatureName] = [string]$_.State }
        foreach ($f in $Features) {
            $on = $false
            if ($f.Check) { $on = [bool](& $f.Check) }
            else {
                $present = @($f.Names | Where-Object { $st.ContainsKey($_) })
                $on = ($present.Count -gt 0) -and (@($present | Where-Object { $st[$_] -ne 'Enabled' }).Count -eq 0)
            }
            $f.Toggle.IsChecked = $on
        }
        Set-Status 'Feature state refreshed.'
    } catch { Set-Status "Scan failed: $($_.Exception.Message)" }
    finally { $Window.Cursor = $null }
}

[void]$ConfigHost.Children.Add((New-SectionHeader (E 0x2699) 'Windows Features' 'Flip a switch to enable or disable a feature - each change runs in its own console window. Use Scan to read the current state.'))
$bar = New-Object Windows.Controls.StackPanel
$bar.Orientation = 'Horizontal'
$bar.Margin = New-Object Windows.Thickness 6, 0, 0, 8
[void]$bar.Children.Add((New-ActionButton ((E 0x1F50E) + '  Scan current state') '#2D7FF9' { Invoke-FeatureScan }))
[void]$bar.Children.Add((New-ActionButton ((E 0x1F9E9) + '  Open Windows Features') '#8E54E9' { Start-Process optionalfeatures.exe }))
[void]$ConfigHost.Children.Add($bar)
$fw = New-Wrap
foreach ($f in $Features) { [void]$fw.Children.Add((New-FeatureCard $f)) }
[void]$ConfigHost.Children.Add($fw)

# ---------------------------------------------------------------- FIXES tab
$SfcBody = @'
Write-Step 'SFC scan (1/3)'
sfc /scannow
Write-Step 'DISM RestoreHealth (2/3)'
DISM /Online /Cleanup-Image /RestoreHealth
Write-Step 'SFC scan (3/3)'
sfc /scannow
Write-Host 'System file check complete. Restart if repairs were made.' -ForegroundColor Green
'@
$NetBody = @'
Write-Step 'Flushing DNS cache'
ipconfig /flushdns
Write-Step 'Resetting Winsock catalog'
netsh winsock reset
Write-Step 'Resetting TCP/IP stack'
netsh int ip reset
Write-Step 'Opening the network diagnostics'
try { if (Get-Command msdt.exe -ErrorAction Stop) { Start-Process msdt.exe -ArgumentList '-skip','TRUE','-id','NetworkDiagnosticsNetworkAdapter' } }
catch { Start-Process 'ms-settings:network-status' }
Write-Host 'Restart Windows to finish the network reset.' -ForegroundColor Yellow
'@
$WuBody = @'
Write-Step 'Asking Windows Update to scan, download and install'
foreach ($a in 'StartScan', 'StartDownload', 'StartInstall') {
    try { Start-Process -FilePath UsoClient.exe -ArgumentList $a -Wait -ErrorAction Stop; Write-Host "UsoClient $a sent" } catch { Write-Host "UsoClient $a failed: $($_.Exception.Message)" -ForegroundColor Yellow }
}
Start-Process 'ms-settings:windowsupdate'
Write-Host 'Windows Update opened in Settings - check there for progress.' -ForegroundColor Green
'@
$WingetResetBody = @'
Write-Step 'Resetting the App Installer package'
try { Get-AppxPackage -Name Microsoft.DesktopAppInstaller | Reset-AppxPackage } catch { Write-Host $_.Exception.Message -ForegroundColor Yellow }
Write-Step 'Resetting winget sources'
winget source reset --force
winget source update
Write-Host 'Winget reset finished.' -ForegroundColor Green
'@
$WingetReinstallBody = @'
Write-Step 'Reinstalling winget'
$ok = $false
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Install-PackageProvider -Name NuGet -Force -ErrorAction Stop | Out-Null
    Install-Module -Name Microsoft.WinGet.Client -Force -Repository PSGallery -ErrorAction Stop
    Import-Module Microsoft.WinGet.Client
    Repair-WinGetPackageManager -AllUsers -Force -Latest
    $ok = $true
} catch { Write-Host "Module route failed: $($_.Exception.Message)" -ForegroundColor Yellow }
if (-not $ok) {
    try {
        $f = Join-Path $env:TEMP 'Microsoft.DesktopAppInstaller.msixbundle'
        Invoke-WebRequest 'https://aka.ms/getwinget' -OutFile $f -UseBasicParsing
        Add-AppxPackage -Path $f -ForceApplicationShutdown
        $ok = $true
    } catch { Write-Host "Direct download failed: $($_.Exception.Message)" -ForegroundColor Red }
}
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
if (Get-Command winget -ErrorAction SilentlyContinue) { winget --version; Write-Host 'winget is ready.' -ForegroundColor Green } else { Write-Host 'winget still missing - sign out/in and try again.' -ForegroundColor Red }
'@

[void]$FixesHost.Children.Add((New-SectionHeader (E 0x1F527) 'System Fixes' 'Troubleshooters, repair tools and winget maintenance.'))
$fx = New-Wrap
[void]$fx.Children.Add((New-Tile 'Run Troubleshooter' 'Open the Windows troubleshooters page.' 0x1FA7A 0 @{ Mode = 'run'; Title = 'Troubleshooters'; Exe = 'ms-settings:troubleshoot' }))
[void]$fx.Children.Add((New-Tile 'Network Troubleshooter' 'Flush DNS, reset Winsock + TCP/IP, open network diagnostics.' 0x1F4E1 2 @{ Mode = 'task'; Title = 'Network troubleshooter'; Body = $NetBody }))
[void]$fx.Children.Add((New-Tile 'System Corruption Scan' 'SFC + DISM RestoreHealth + SFC to repair system files.' 0x1F6E1 4 @{ Mode = 'task'; Title = 'System corruption scan'; Body = $SfcBody }))
[void]$fx.Children.Add((New-Tile 'Run Windows Update' 'Scan, download and install pending updates now.' 0x1F504 5 @{ Mode = 'task'; Title = 'Run Windows Update'; Body = $WuBody }))
[void]$fx.Children.Add((New-Tile 'Reset Winget' 'Reset App Installer and winget sources.' 0x1F9F9 6 @{ Mode = 'task'; Title = 'Reset Winget'; Body = $WingetResetBody }))
[void]$fx.Children.Add((New-Tile 'Reinstall Winget' 'Repair or reinstall the winget package manager.' 0x1F4E5 1 @{ Mode = 'task'; Title = 'Reinstall Winget'; Body = $WingetReinstallBody }))
[void]$FixesHost.Children.Add($fx)

# ---------------------------------------------------------------- LEGACY tab
function Panel($t, $d, $i, $p, $exe, $a = $null) { New-Tile $t $d $i $p @{ Mode = 'run'; Title = $t; Exe = $exe; Args = $a } }

[void]$LegacyHost.Children.Add((New-SectionHeader (E 0x1F5A5) 'Legacy Windows Panels' 'Classic control panels, one click away.'))
$lp = New-Wrap
$panels = @(
    (Panel 'Computer Management' 'Event Viewer, Disk Management, Services...' 0x1F5A5 0 'compmgmt.msc'),
    (Panel 'Control Panel' 'The classic Control Panel.' 0x1F39B 1 'control.exe'),
    (Panel 'Mouse Properties' 'Pointer, buttons and wheel settings.' 0x1F5B1 2 'main.cpl'),
    (Panel 'Network Connections' 'Network adapters and their settings.' 0x1F310 3 'ncpa.cpl'),
    (Panel 'Power Panel' 'Power plans and sleep options.' 0x1F50B 4 'powercfg.cpl'),
    (Panel 'Printer Panel' 'Devices and printers.' 0x1F5A8 5 'control.exe' 'printers'),
    (Panel 'Programs and Features' 'Uninstall or change programs.' 0x1F4E6 6 'appwiz.cpl'),
    (Panel 'Region' 'Formats, location and language.' 0x1F30D 7 'intl.cpl'),
    (Panel 'Security and Maintenance' 'Action Center messages and status.' 0x1F6E1 0 'control.exe' '/name Microsoft.ActionCenter'),
    (Panel 'Sound Settings' 'Playback, recording and sounds.' 0x1F50A 1 'mmsys.cpl'),
    (Panel 'System Properties' 'Computer name, performance, restore.' 0x2699 2 'sysdm.cpl'),
    (Panel 'Date and Time' 'Clock, time zone and internet time.' 0x1F4C5 3 'timedate.cpl'),
    (Panel 'Windows Defender Firewall' 'Inbound / outbound firewall rules.' 0x1F525 4 'firewall.cpl'),
    (Panel 'Windows Restore' 'System Restore wizard.' 0x23EA 5 'rstrui.exe')
)
foreach ($p in $panels) { [void]$lp.Children.Add($p) }
[void]$LegacyHost.Children.Add($lp)

# PowerShell profile
$ProfileText = @'
# >>> BHAVIN TOOL PRO profile <<<
# Installed by BHAVIN TOOL PRO. Remove it from the BHAVIN TOOL PRO dashboard (Legacy Panels > PowerShell Profile).
if (Get-Module -ListAvailable PSReadLine) {
    Set-PSReadLineOption -EditMode Windows -BellStyle None -HistoryNoDuplicates
    Set-PSReadLineOption -PredictionSource HistoryAndPlugin -PredictionViewStyle ListView -ErrorAction SilentlyContinue
    Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
    Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
    Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
}
function Test-Admin { ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) }
function Get-GitBranch {
    if (Get-Command git -ErrorAction SilentlyContinue) {
        $b = git rev-parse --abbrev-ref HEAD 2>$null
        if ($b) { " ($b)" }
    }
}
function prompt {
    if (Test-Admin) { Write-Host '[ADMIN] ' -NoNewline -ForegroundColor Red }
    Write-Host "$env:USERNAME@$env:COMPUTERNAME " -NoNewline -ForegroundColor Green
    Write-Host (Get-Location) -NoNewline -ForegroundColor Cyan
    Write-Host (Get-GitBranch) -NoNewline -ForegroundColor Magenta
    "`n> "
}
function ll { Get-ChildItem -Force @args | Format-Table -AutoSize }
function .. { Set-Location .. }
function ... { Set-Location ..\.. }
function touch($f) { if (Test-Path $f) { (Get-Item $f).LastWriteTime = Get-Date } else { New-Item $f -ItemType File | Out-Null } }
function which($n) { (Get-Command $n -ErrorAction SilentlyContinue).Source }
function mkcd($d) { New-Item $d -ItemType Directory -Force | Out-Null; Set-Location $d }
function Get-PubIP { Invoke-RestMethod https://api.ipify.org }
function Update-All { winget upgrade --all }
'@
$ProfileB64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($ProfileText))

$ProfileInstallBody = @"
`$b64 = '$ProfileB64'
"@ + @'

Write-Step 'Locating PowerShell 7'
$pw = Get-Command pwsh -ErrorAction SilentlyContinue
if (-not $pw) {
    Write-Host 'PowerShell 7 not found - installing it with winget...' -ForegroundColor Yellow
    Test-WingetReady
    Invoke-Winget -Mode 'install' -Name 'PowerShell 7' -Ids @('Microsoft.PowerShell')
    $env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
    $pw = Get-Command pwsh -ErrorAction SilentlyContinue
}
if (-not $pw) { Write-Host 'PowerShell 7 is still unavailable - open a new window and try again.' -ForegroundColor Red; return }
$path = (& $pw.Source -NoProfile -Command '$PROFILE.CurrentUserCurrentHost').Trim()
Write-Host "Profile path: $path"
$dir = Split-Path $path
if (-not (Test-Path $dir)) { New-Item $dir -ItemType Directory -Force | Out-Null }
$marker = '# >>> BHAVIN TOOL PRO profile <<<'
if ((Test-Path $path) -and -not ((Get-Content $path -Raw) -like "*$marker*")) {
    Copy-Item $path "$path.bhavintoolpro.bak" -Force
    Write-Host "Existing profile backed up to $path.bhavintoolpro.bak" -ForegroundColor Yellow
}
[IO.File]::WriteAllText($path, [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b64)), (New-Object Text.UTF8Encoding $true))
Write-Host '[ok] PowerShell 7 profile installed. Open a new pwsh window to use it.' -ForegroundColor Green
'@
$ProfileRemoveBody = @'
Write-Step 'Removing PowerShell 7 profile'
$pw = Get-Command pwsh -ErrorAction SilentlyContinue
if (-not $pw) { Write-Host 'PowerShell 7 is not installed - nothing to remove.' -ForegroundColor Yellow; return }
$path = (& $pw.Source -NoProfile -Command '$PROFILE.CurrentUserCurrentHost').Trim()
$marker = '# >>> BHAVIN TOOL PRO profile <<<'
if ((Test-Path $path) -and ((Get-Content $path -Raw) -like "*$marker*")) {
    if (Test-Path "$path.bhavintoolpro.bak") { Move-Item "$path.bhavintoolpro.bak" $path -Force; Write-Host '[ok] Your previous profile was restored.' -ForegroundColor Green }
    else { Remove-Item $path -Force; Write-Host '[ok] BHAVIN TOOL PRO profile removed.' -ForegroundColor Green }
} else { Write-Host 'No BHAVIN TOOL PRO profile found - leaving your profile untouched.' -ForegroundColor Yellow }
'@

[void]$LegacyHost.Children.Add((New-SectionHeader (E 0x1F4DF) 'PowerShell Profile (PowerShell 7 only)' 'A tidy profile: predictive IntelliSense, git-aware prompt and handy aliases. Existing profiles are backed up.'))
$pp = New-Wrap
[void]$pp.Children.Add((New-Tile 'Install PowerShell Profile' 'Installs pwsh 7 if needed, then writes the profile.' 0x2705 4 @{ Mode = 'task'; Title = 'Install PowerShell profile'; Body = $ProfileInstallBody }))
[void]$pp.Children.Add((New-Tile 'Remove PowerShell Profile' 'Removes it and restores your old profile.' 0x1F5D1 3 @{ Mode = 'task'; Title = 'Remove PowerShell profile'; Body = $ProfileRemoveBody }))
[void]$LegacyHost.Children.Add($pp)

# Remote access
$SshOn = @'
Write-Step 'Installing and starting OpenSSH Server'
$cap = Get-WindowsCapability -Online -Name 'OpenSSH.Server*' | Select-Object -First 1
if ($cap.State -ne 'Installed') { Add-WindowsCapability -Online -Name $cap.Name | Out-Null }
Set-Service -Name sshd -StartupType Automatic
Start-Service sshd
if (-not (Get-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -DisplayName 'OpenSSH Server (sshd)' -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22 | Out-Null
}
Get-Service sshd | Format-Table Name, Status, StartType -AutoSize
Write-Host "[ok] OpenSSH Server is running. Connect with: ssh $env:USERNAME@$env:COMPUTERNAME" -ForegroundColor Green
Write-Host 'Only expose port 22 on networks you trust, and prefer key-based authentication.' -ForegroundColor Yellow
'@
$SshOff = @'
Write-Step 'Stopping OpenSSH Server'
Stop-Service sshd -ErrorAction SilentlyContinue
Set-Service -Name sshd -StartupType Disabled -ErrorAction SilentlyContinue
Remove-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -ErrorAction SilentlyContinue
Write-Host '[ok] OpenSSH Server stopped, disabled and its firewall rule removed.' -ForegroundColor Green
'@
[void]$LegacyHost.Children.Add((New-SectionHeader (E 0x1F511) 'Remote Access (OpenSSH Server)' 'Let other machines connect to this PC over SSH.'))
$ra = New-Wrap
[void]$ra.Children.Add((New-Tile 'Enable OpenSSH Server' 'Install, start on boot and open port 22.' 0x1F513 2 @{ Mode = 'task'; Title = 'Enable OpenSSH Server'; Body = $SshOn }))
[void]$ra.Children.Add((New-Tile 'Disable OpenSSH Server' 'Stop the service and close the firewall rule.' 0x1F512 3 @{ Mode = 'task'; Title = 'Disable OpenSSH Server'; Body = $SshOff }))
[void]$LegacyHost.Children.Add($ra)

# ---------------------------------------------------------------- UPDATES tab
$RecommendedBody = @'
Reset-UpdateSettings
Write-Step 'Applying the Recommended profile (Security and Stability)'
$wu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
Set-Reg $wu 'DeferFeatureUpdates' 1
Set-Reg $wu 'DeferFeatureUpdatesPeriodInDays' 365
Set-Reg $wu 'DeferQualityUpdates' 1
Set-Reg $wu 'DeferQualityUpdatesPeriodInDays' 4
Set-Reg $wu 'ExcludeWUDriversInQualityUpdate' 1
Set-Reg "$wu\AU" 'NoAutoUpdate' 0
Set-Reg "$wu\AU" 'AUOptions' 3
Write-Host '[ok] Feature updates deferred 365 days, quality updates 4 days, drivers excluded, notify before install.' -ForegroundColor Green
Write-Host 'Restart Windows for the profile to take effect.' -ForegroundColor Yellow
'@
$DefaultsBody = @'
Reset-UpdateSettings
Write-Host '[ok] Windows defaults restored. Control returned to Windows.' -ForegroundColor Green
Write-Host 'Restart Windows for the change to take effect.' -ForegroundColor Yellow
'@
$DisableBody = @'
Write-Step 'Applying Disable Updates profile'
$wu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
Set-Reg "$wu\AU" 'NoAutoUpdate' 1
Set-Reg "$wu\AU" 'AUOptions' 1
Write-Step 'Stopping and disabling update services'
foreach ($s in 'wuauserv', 'UsoSvc', 'WaaSMedicSvc') {
    Stop-Service -Name $s -Force -ErrorAction SilentlyContinue
    Set-ServiceStart $s 4
    Write-Host "  $s disabled"
}
Write-Step 'Disabling scheduled update tasks'
Set-UpdateTasks $false
Write-Step 'Clearing downloaded update files'
Remove-Item "$env:SystemRoot\SoftwareDistribution\Download\*" -Recurse -Force -ErrorAction SilentlyContinue
Write-Host '[ok] Updates are disabled. Security updates will NOT install until you apply Recommended or Restore Defaults.' -ForegroundColor Yellow
Write-Host 'Restart Windows for the profile to take effect.' -ForegroundColor Yellow
'@

function New-UpdateCard($title, $desc, $badge, [int]$pal, $btnText, $handler) {
    $c = $Palette[$pal % $Palette.Count]
    $bd = if ($badge) { "<Border Background=`"#33FFFFFF`" CornerRadius=`"8`" Padding=`"8,2`" Margin=`"10,0,0,0`" VerticalAlignment=`"Center`"><TextBlock Text=`"$(X $badge)`" FontSize=`"10.5`" FontWeight=`"Bold`" Foreground=`"White`"/></Border>" } else { '' }
    $x = "<Border $NS Margin=`"6,6,6,10`" CornerRadius=`"16`" Padding=`"22,16`"><Border.Background>$(New-Gradient $c[0] $c[1])</Border.Background><Border.Effect><DropShadowEffect Color=`"#000000`" BlurRadius=`"16`" ShadowDepth=`"3`" Opacity=`"0.45`"/></Border.Effect><Grid><Grid.ColumnDefinitions><ColumnDefinition Width=`"*`"/><ColumnDefinition Width=`"Auto`"/></Grid.ColumnDefinitions><StackPanel Margin=`"0,0,20,0`"><StackPanel Orientation=`"Horizontal`"><TextBlock Text=`"$(X $title)`" FontSize=`"18`" FontWeight=`"Bold`" Foreground=`"White`"/>$bd</StackPanel><TextBlock Text=`"$(X $desc)`" Foreground=`"#EEF3FF`" TextWrapping=`"Wrap`" Margin=`"0,8,0,0`" LineHeight=`"20`"/></StackPanel><ContentControl x:Name=`"Slot`" Grid.Column=`"1`" VerticalAlignment=`"Center`"/></Grid></Border>"
    $card = [Windows.Markup.XamlReader]::Parse($x)
    $btn = New-ActionButton $btnText '#CC0A1128' $handler
    $btn.Margin = New-Object Windows.Thickness 0
    $btn.Padding = New-Object Windows.Thickness 22, 12, 22, 12
    $card.FindName('Slot').Content = $btn
    $card
}

[void]$UpdatesHost.Children.Add((New-SectionHeader (E 0x1F504) 'Windows Update Profiles' 'Profiles decide how Windows receives updates. Each profile replaces the update settings otherwise managed by you. Changes apply system-wide - restart Windows after switching profiles.'))

[void]$UpdatesHost.Children.Add((New-UpdateCard 'Recommended: Security and Stability' (
    "Defers feature updates for 365 days and quality updates for 4 days, excludes drivers from quality updates, and notifies you when downloaded updates are ready to install.`n" +
    "Available on Windows Pro, Enterprise and Education. Applying it first restores Windows defaults, removes update policies set by other tools, restores service startup types and re-enables scheduled update tasks.") 'RECOMMENDED' 4 'Apply Recommended' {
    $ed = [string](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').EditionID
    if ($ed -like 'Core*') {
        [void][Windows.MessageBox]::Show("Update deferral policies are honored only on Windows Pro, Enterprise and Education.`nThis PC is running: $ed.`n`nUse 'Restore Defaults' instead.", 'BHAVIN TOOL PRO', 'OK', 'Information')
        return
    }
    $r = [Windows.MessageBox]::Show('Apply the Recommended (Security and Stability) update profile?', 'BHAVIN TOOL PRO', 'YesNo', 'Question')
    if ($r -eq 'Yes') { Start-Task 'Updates: Recommended profile' $RecommendedBody }
}))

[void]$UpdatesHost.Children.Add((New-UpdateCard 'Restore Defaults' (
    "Returns control to Windows: removes Windows Update policies applied by other tools, restores update service startup settings and re-enables scheduled update tasks. Use this to undo the Recommended or Disable profiles.") $null 2 'Restore Defaults' {
    Start-Task 'Updates: Restore defaults' $DefaultsBody
}))

[void]$UpdatesHost.Children.Add((New-UpdateCard 'Disable Updates (Advanced Use Only)' (
    "Disables automatic update policies, stops update services and scheduled tasks, and clears downloaded update files. Security updates will NOT be installed while this profile is active. Use Restore Defaults to undo.") 'ADVANCED' 3 'Disable Updates' {
    $r = [Windows.MessageBox]::Show("Disabling Windows Update means this PC will not receive security patches.`n`nOnly continue if you understand the risk and will manage updates yourself.`n`nDisable updates?", 'BHAVIN TOOL PRO - Warning', 'YesNo', 'Warning')
    if ($r -eq 'Yes') { Start-Task 'Updates: Disable updates' $DisableBody }
}))

# ---------------------------------------------------------------- go
Set-Status "Ready - $(([Environment]::OSVersion).VersionString) ($Arch)"
[void]$Window.ShowDialog()

param([string]$Screenshot, [string]$UserDataDir, [string]$DataDir)
$ErrorActionPreference = 'Stop'
$script:AppDir = $PSScriptRoot
# màn khởi động hiện trước mọi thứ khác (không dùng khi chụp kiểm tra bố cục)
. (Join-Path $PSScriptRoot 'src\UI.Splash.ps1')
if (-not $Screenshot) { try { Start-Splash $PSScriptRoot } catch { } }
Set-SplashText 'Đang nạp chương trình…'
. (Join-Path $PSScriptRoot 'src\Profiles.ps1')
. (Join-Path $PSScriptRoot 'src\Tasks.ps1')
. (Join-Path $PSScriptRoot 'src\Content.ps1')
. (Join-Path $PSScriptRoot 'src\ProfileKit.ps1')
. (Join-Path $PSScriptRoot 'src\Friends.ps1')
. (Join-Path $PSScriptRoot 'src\UI.Friends.ps1')
. (Join-Path $PSScriptRoot 'src\UI.ps1')
. (Join-Path $PSScriptRoot 'src\Theme.ps1')
. (Join-Path $PSScriptRoot 'src\UI.Content.ps1')
. (Join-Path $PSScriptRoot 'src\UI.Kit.ps1')
. (Join-Path $PSScriptRoot 'src\UI.Viewer.ps1')
. (Join-Path $PSScriptRoot 'src\UI.Due.ps1')
. (Join-Path $PSScriptRoot 'src\UI.Loading.ps1')
. (Join-Path $PSScriptRoot 'src\UI.Generate.ps1')
. (Join-Path $PSScriptRoot 'src\UI.Busy.ps1')
. (Join-Path $PSScriptRoot 'src\Rollover.ps1')
. (Join-Path $PSScriptRoot 'src\N8nError.ps1')
. (Join-Path $PSScriptRoot 'src\UI.Snap.ps1')
. (Join-Path $PSScriptRoot 'src\UI.Effects.ps1')
if (-not $UserDataDir) { $UserDataDir = Get-DefaultUserDataDir }
if (-not $DataDir) { $DataDir = Get-DefaultDataDir }
$script:SlotTimes = Get-SlotSettings $DataDir
Set-SplashText 'Đang mở giao diện…'
Start-SmockUI -UserDataDir $UserDataDir -DataDir $DataDir -Screenshot $Screenshot

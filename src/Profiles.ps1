# Quản lý hồ sơ Chrome. Chỉ ĐỌC "Local State" và kiểm thư mục hồ sơ; không ghi gì vào dữ liệu Chrome.
$script:AppName = 'SmockPoster'

function Get-DefaultUserDataDir { Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data' }
function Get-DefaultDataDir { Join-Path $env:LOCALAPPDATA $script:AppName }

# Thư mục dự án (anh-dang-bai, tools, thiet-ke): ghi trong project-root.txt cạnh app; không có thì là 2 cấp phía trên app
function Get-ProjectRoot([string]$AppDir) {
    $f = Join-Path $AppDir 'project-root.txt'
    if (Test-Path -LiteralPath $f) { $p = ([IO.File]::ReadAllText($f)).Trim(); if ($p -and (Test-Path -LiteralPath $p)) { return $p } }
    [IO.Path]::GetFullPath((Join-Path $AppDir '..\..'))
}

function Read-TextShared([string]$Path) {
    # Chrome có thể đang mở file → mở với FileShare ReadWrite
    $fs = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]'ReadWrite,Delete')
    try { (New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8)).ReadToEnd() } finally { $fs.Dispose() }
}

function ConvertFrom-JsonLoose([string]$Text) {
    # ConvertFrom-Json của PS 5.1 hỏng với một số khoá trong Local State → dùng JavaScriptSerializer (trả Dictionary)
    Add-Type -AssemblyName System.Web.Extensions
    $s = New-Object System.Web.Script.Serialization.JavaScriptSerializer
    $s.MaxJsonLength = [int]::MaxValue
    $s.DeserializeObject($Text)
}

function Save-Json([string]$Path, $Object) {
    $dir = Split-Path $Path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
    $tmp = "$Path.tmp"
    [IO.File]::WriteAllText($tmp, (ConvertTo-Json -InputObject $Object -Depth 8), (New-Object Text.UTF8Encoding $false))
    Move-Item -LiteralPath $tmp -Destination $Path -Force
}

function Read-Json([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    try { (Read-TextShared $Path) | ConvertFrom-Json } catch {
        # file hỏng: giữ bản hỏng lại để không mất dữ liệu
        Copy-Item -LiteralPath $Path "$Path.hong" -Force; $null
    }
}

function Get-CustomNames([string]$DataDir = (Get-DefaultDataDir)) {
    $h = @{}
    $j = Read-Json (Join-Path $DataDir 'profiles.json')
    if ($j) { foreach ($p in $j.PSObject.Properties) { $h[$p.Name] = [string]$p.Value } }
    $h
}

function Set-CustomName([string]$Key, [string]$Name, [string]$DataDir = (Get-DefaultDataDir)) {
    $h = Get-CustomNames $DataDir
    if ([string]::IsNullOrWhiteSpace($Name)) { $h.Remove($Key) } else { $h[$Key] = $Name.Trim() }
    Save-Json (Join-Path $DataDir 'profiles.json') $h
}

# ---- QUY TẮC LOẠI DUY NHẤT: tên gốc hoặc tên tuỳ chỉnh chứa "die" (không phân biệt hoa thường) ----
function Test-DieName([string[]]$Names) {
    foreach ($n in $Names) { if ($n -and $n.IndexOf('die', [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true } }
    $false
}

function Get-DefaultEdgeDir { Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\User Data' }

# Đọc hồ sơ của 1 trình duyệt (chỉ đọc). Edge có định danh "edge:<thư mục>" để không trùng với Chrome.
function Read-BrowserProfiles([string]$UserDataDir, [string]$Browser, [string]$Prefix) {
    $state = Join-Path $UserDataDir 'Local State'
    if (-not (Test-Path -LiteralPath $state)) { return }
    $json = ConvertFrom-JsonLoose (Read-TextShared $state)
    $cache = $null
    if ($json -and $json['profile']) { $cache = $json['profile']['info_cache'] }
    if (-not $cache) { return }
    foreach ($dir in @($cache.Keys)) {
        if ($dir -in @('Guest Profile', 'System Profile') -or $dir -match '[\\/:]|^\.') { continue }
        if (-not (Test-Path -LiteralPath (Join-Path $UserDataDir $dir) -PathType Container)) { continue }
        $orig = [string]$cache[$dir]['name']; if (-not $orig) { $orig = $dir }
        [pscustomobject]@{ Key = "$Prefix$dir"; Dir = $dir; Browser = $Browser; ChromeName = $orig }
    }
}

# ---- Hồ sơ người dùng tự loại trừ (excluded.json: danh sách định danh) ----
function Get-ExcludedKeys([string]$DataDir = (Get-DefaultDataDir)) { @(Read-Json (Join-Path $DataDir 'excluded.json') | ForEach-Object { $_ } | Where-Object { $_ }) }
function Set-ExcludedKeys([string[]]$Keys, [string]$DataDir = (Get-DefaultDataDir)) { Save-Json (Join-Path $DataDir 'excluded.json') @($Keys | Where-Object { $_ }) }

# Danh sách đã lọc (die + loại trừ). Mọi nơi (danh sách, chọn ngẫu nhiên, kiểm trước khi chạy) đều phải đi qua hàm này.
# -IncludeExcluded chỉ dùng cho hộp thoại chọn hồ sơ loại trừ.
function Get-ChromeProfiles([string]$UserDataDir = (Get-DefaultUserDataDir), [string]$DataDir = (Get-DefaultDataDir), [string]$EdgeDir, [switch]$IncludeExcluded) {
    if (-not $PSBoundParameters.ContainsKey('EdgeDir')) { $EdgeDir = if ($UserDataDir -eq (Get-DefaultUserDataDir)) { Get-DefaultEdgeDir } else { '' } }
    $raw = @(Read-BrowserProfiles $UserDataDir 'Chrome' '')
    if ($EdgeDir) { $raw += @(Read-BrowserProfiles $EdgeDir 'Edge' 'edge:') }
    if (-not (Test-Path -LiteralPath (Join-Path $UserDataDir 'Local State')) -and -not $raw.Count) { throw "Không tìm thấy file Local State: $(Join-Path $UserDataDir 'Local State')" }
    $custom = Get-CustomNames $DataDir
    $excluded = Get-ExcludedKeys $DataDir
    $list = @()
    foreach ($r in $raw) {
        $name = if ($custom.ContainsKey($r.Key)) { $custom[$r.Key] } else { $r.ChromeName }
        if (Test-DieName @($r.ChromeName, $name)) { continue }
        $isOut = $excluded -ccontains $r.Key
        if ($isOut -and -not $IncludeExcluded) { continue }
        $list += [pscustomobject]@{ Key = $r.Key; Dir = $r.Dir; Browser = $r.Browser; ChromeName = $r.ChromeName; Name = $name; Display = $name; Excluded = $isOut }
    }
    foreach ($g in ($list | Group-Object { $_.Name.ToLowerInvariant() })) {
        if ($g.Count -gt 1) { foreach ($p in $g.Group) { $p.Display = "$($p.Name) [$($p.Dir)]" } }
    }
    foreach ($p in $list) { if ($p.Browser -eq 'Edge') { $p.Display += ' · Edge' } }
    @($list | Sort-Object Name, Key)
}

# Kiểm ngay trước khi chạy tác vụ: quét lại từ đĩa, trả hồ sơ nếu còn hợp lệ, ngược lại $null
function Resolve-UsableProfile([string]$Key, [string]$UserDataDir = (Get-DefaultUserDataDir), [string]$DataDir = (Get-DefaultDataDir), [string]$EdgeDir) {
    $a = @{}; if ($PSBoundParameters.ContainsKey('EdgeDir')) { $a.EdgeDir = $EdgeDir }
    Get-ChromeProfiles $UserDataDir $DataDir @a | Where-Object { $_.Key -ceq $Key } | Select-Object -First 1
}

function Get-BrowserPath([string]$Browser = 'Chrome') {
    $exe = if ($Browser -eq 'Edge') { 'msedge.exe' } else { 'chrome.exe' }
    $sub = if ($Browser -eq 'Edge') { 'Microsoft\Edge\Application\msedge.exe' } else { 'Google\Chrome\Application\chrome.exe' }
    foreach ($root in 'HKCU:', 'HKLM:') {
        $k = "$root\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$exe"
        if (Test-Path $k) { $p = (Get-ItemProperty $k).'(default)'; if ($p -and (Test-Path -LiteralPath $p)) { return $p } }
    }
    foreach ($b in $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:LOCALAPPDATA) {
        if ($b) { $p = Join-Path $b $sub; if (Test-Path -LiteralPath $p) { return $p } }
    }
    $null
}

function Open-InProfile([string]$Key, [string]$Url) {
    $p = Resolve-UsableProfile $Key
    if (-not $p) { throw "Hồ sơ '$Key' không còn hợp lệ (đã mất, bị loại trừ, tên có 'die'…). Hãy bấm Quét hồ sơ." }
    if ($Url -notmatch '^https://([\w-]+\.)*facebook\.com(/|$)') { throw "Chỉ mở link https của facebook.com: $Url" }
    $exe = Get-BrowserPath $p.Browser; if (-not $exe) { throw "Không tìm thấy $($p.Browser)" }
    Start-Process -FilePath $exe -ArgumentList "--profile-directory=`"$($p.Dir)`"", "`"$($Url -replace '"','%22')`""
}

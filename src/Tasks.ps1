# Logic tác vụ: hàng đợi bài đăng, gói bài, danh sách group, nhịp chia sẻ, khoá khi Facebook chặn.
$script:PhaseSize = 5          # số group mỗi đợt
$script:MaxPerPost = 10        # tối đa 2 đợt cho 1 bài
$script:PauseBase = 180        # nghỉ giữa 2 đợt: 3 phút ± 33 giây
$script:PauseJitter = 33

function Get-Queue([string]$DataDir = (Get-DefaultDataDir)) {
    $j = Read-Json (Join-Path $DataDir 'queue.json')
    @($j | ForEach-Object { $_ } | Where-Object { $_ -and $_.Id })
}
function Save-Queue($Items, [string]$DataDir = (Get-DefaultDataDir)) { Save-Json (Join-Path $DataDir 'queue.json') @($Items) }

function Read-PostPackage([string]$Folder) {
    if (-not (Test-Path -LiteralPath $Folder -PathType Container)) { throw "Không thấy thư mục gói bài: $Folder" }
    $remakeCap = Join-Path $Folder 'caption-remake.txt'
    $cap = if (Test-Path -LiteralPath $remakeCap) { $remakeCap } else { Join-Path $Folder 'caption.txt' }
    if (-not (Test-Path -LiteralPath $cap)) { throw "Thư mục không có caption-remake.txt hoặc caption.txt: $Folder" }
    $imgDir = Join-Path $Folder 'remake'
    if (-not (Test-Path -LiteralPath $imgDir)) { $imgDir = $Folder }
    $images = @(Get-ChildItem -LiteralPath $imgDir -File | Where-Object { $_.Extension -match '^\.(jpe?g|png|webp)$' } | Sort-Object Name | ForEach-Object FullName)
    [pscustomobject]@{
        Caption = ([IO.File]::ReadAllText($cap, [Text.Encoding]::UTF8)).Trim()
        Images = $images; ImageDir = $imgDir
        IsRemake = ($cap -eq $remakeCap) -and ($imgDir -ne $Folder)
    }
}

function New-QueueItem([string]$ProfileKey, [string]$Folder, [datetime]$When = (Get-Date)) {
    $null = Read-PostPackage $Folder
    $rv = Read-Json (Join-Path $Folder 'duyet.json')
    if ($rv -and $rv.Status -ne 'Đã duyệt') { throw "Bài $(Split-Path $Folder -Leaf) chưa được duyệt ($($rv.Status))." }
    [pscustomobject]@{
        Id = [guid]::NewGuid().ToString('N').Substring(0, 8)
        ProfileKey = $ProfileKey; Folder = $Folder; Code = (Split-Path $Folder -Leaf)
        When = $When.ToString('yyyy-MM-dd HH:mm'); Status = 'Chờ đăng'; PostUrl = ''; Shared = @()
    }
}

# Bài nên mở khi chọn một hồ sơ: bài chờ đăng sắp tới, rồi bài chờ gần nhất, cuối cùng là bài mới nhất
function Get-ProfileItem($Items, [string]$ProfileKey, [datetime]$Now = (Get-Date)) {
    $mine = @($Items | Where-Object { $_.ProfileKey -ceq $ProfileKey } | Sort-Object When)
    $wait = @($mine | Where-Object { $_.Status -eq 'Chờ đăng' })
    $next = $wait | Where-Object { $_.When -ge $Now.ToString('yyyy-MM-dd HH:mm') } | Select-Object -First 1
    if ($next) { $next } elseif ($wait.Count) { $wait[-1] } elseif ($mine.Count) { $mine[-1] }
}

# Link bài Facebook trong clipboard (bạn vừa bấm Copy link trên bài), hoặc rỗng
function Get-ClipboardPostUrl {
    try { $t = ([Windows.Forms.Clipboard]::GetText()).Trim() } catch { return '' }
    if ($t -match '^https://([\w-]+\.)*facebook\.com/\S+$' -and $t -match '/(posts|permalink|photo|videos|reel|story\.php|share/p)\b|pfbid|[?&]story_fbid=') { $t } else { '' }
}
function Set-WallPosted($Item, [string]$PostUrl) {
    if ($PostUrl -notmatch '^https://([\w-]+\.)*facebook\.com/\S+$') { throw 'Dán link bài Facebook (https://…facebook.com/…) trước khi đánh dấu đã đăng.' }
    $Item.PostUrl = $PostUrl.Trim(); $Item.Status = 'Đã đăng tường'
}

# ---- Danh sách group theo hồ sơ ----
function Get-Groups([string]$ProfileKey, [string]$DataDir = (Get-DefaultDataDir)) {
    $j = Read-Json (Join-Path $DataDir 'groups.json')
    if (-not $j -or -not $j.PSObject.Properties[$ProfileKey]) { return @() }
    @($j.$ProfileKey | ForEach-Object { $_ } | Where-Object { $_.Url })
}
function Save-Groups([string]$ProfileKey, $Groups, [string]$DataDir = (Get-DefaultDataDir)) {
    $h = @{}; $j = Read-Json (Join-Path $DataDir 'groups.json')
    if ($j) { foreach ($p in $j.PSObject.Properties) { $h[$p.Name] = @($p.Value) } }
    $h[$ProfileKey] = @($Groups)
    Save-Json (Join-Path $DataDir 'groups.json') $h
}
# Mỗi dòng: "Tên group | link" hoặc chỉ link
function ConvertFrom-GroupText([string]$Text) {
    $seen = @{}
    foreach ($line in ($Text -split "`r?`n")) {
        $m = [regex]::Match($line, 'https://(?:[\w-]+\.)*facebook\.com/groups/[^\s|/?#]+')
        if (-not $m.Success -or $seen[$m.Value]) { continue }
        $seen[$m.Value] = $true
        $name = ($line.Substring(0, $m.Index) -replace '[|\t]+\s*$', '').Trim()
        if (-not $name) { $name = ($m.Value -split '/')[-1] }
        [pscustomobject]@{ Name = $name; Url = $m.Value + '/' }
    }
}
# Lấy group "đã join" của nick SMxx từ tab Join Group SM (đọc công khai, không đăng nhập)
function Get-SheetGroups([string]$Nick, [string]$SheetId) {
    $cols = @{ SM01 = 3; SM02 = 4; SM03 = 5; SM04 = 8; SM05 = 9; SM06 = 10; SM07 = 11; SM08 = 12 }
    if (-not $cols.ContainsKey($Nick)) { throw "Tên hiển thị phải bắt đầu bằng SM01…SM08 để lấy group từ sheet (đang là '$Nick')." }
    $u = "https://docs.google.com/spreadsheets/d/$SheetId/gviz/tq?tqx=out:csv&headers=0&sheet=" + [uri]::EscapeDataString('Join Group SM') + '&range=A2:M500'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $bytes = (Invoke-WebRequest $u -UseBasicParsing -TimeoutSec 30).RawContentStream.ToArray()
    $rows = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Csv -Header (0..12 | ForEach-Object { "c$_" })
    foreach ($r in $rows) {
        if ($r."c$($cols[$Nick])" -notmatch 'đã join' -or $r.c6 -match '^Loại') { continue }
        $g = @(ConvertFrom-GroupText "$($r.c1) | $($r.c2)")
        if ($g.Count) { $g[0] }
    }
}

# ---- Khoá chia sẻ trong ngày khi Facebook chặn / cảnh báo ----
function Set-ShareBlocked([string]$ProfileKey, [string]$DataDir = (Get-DefaultDataDir), [datetime]$Now = (Get-Date)) {
    $h = @{}; $j = Read-Json (Join-Path $DataDir 'blocked.json')
    if ($j) { foreach ($p in $j.PSObject.Properties) { $h[$p.Name] = $p.Value } }
    $h[$ProfileKey] = $Now.ToString('yyyy-MM-dd')
    Save-Json (Join-Path $DataDir 'blocked.json') $h
}
function Test-ShareBlocked([string]$ProfileKey, [string]$DataDir = (Get-DefaultDataDir), [datetime]$Now = (Get-Date)) {
    $j = Read-Json (Join-Path $DataDir 'blocked.json')
    [bool]($j -and $j.PSObject.Properties[$ProfileKey] -and $j.$ProfileKey -eq $Now.ToString('yyyy-MM-dd'))
}

# Trạng thái chia sẻ của 1 bài: được chia sẻ tiếp không, đợt mấy, còn phải nghỉ bao lâu
function Get-ShareState($Item, [datetime]$Now = (Get-Date), [string]$DataDir = (Get-DefaultDataDir)) {
    $done = @($Item.Shared).Count
    $wait = 0
    if ($Item.PSObject.Properties['ResumeAt'] -and $Item.ResumeAt) { $wait = [Math]::Max(0, [int][Math]::Ceiling(([datetime]$Item.ResumeAt - $Now).TotalSeconds)) }
    $why = ''
    if (Test-ShareBlocked $Item.ProfileKey $DataDir $Now) { $why = 'Hồ sơ đã bị đánh dấu Facebook chặn hôm nay.' }
    elseif (-not $Item.PostUrl) { $why = 'Chưa có link bài tường.' }
    elseif ($done -ge $script:MaxPerPost) { $why = "Bài đã chia sẻ đủ $($script:MaxPerPost) group." }
    elseif ($wait -gt 0) { $why = "Đang nghỉ giữa 2 đợt: còn $wait giây." }
    [pscustomobject]@{ Done = $done; Wait = $wait; Phase = [Math]::Min(2, [int][Math]::Floor($done / $script:PhaseSize) + 1); CanShare = -not $why; Reason = $why }
}

function Add-SharedGroup($Item, [string]$GroupUrl, [datetime]$Now = (Get-Date), [string]$DataDir = (Get-DefaultDataDir)) {
    $st = Get-ShareState $Item $Now $DataDir
    if (-not $st.CanShare) { throw $st.Reason }
    if (@($Item.Shared) -contains $GroupUrl) { throw 'Group này đã được chia sẻ cho bài này.' }
    $Item.Shared = @(@($Item.Shared) + $GroupUrl)
    $n = $Item.Shared.Count
    if ($n -eq $script:PhaseSize) {
        $sec = $script:PauseBase + (Get-Random -Minimum (-$script:PauseJitter) -Maximum ($script:PauseJitter + 1))
        $Item | Add-Member -NotePropertyName ResumeAt -NotePropertyValue $Now.AddSeconds($sec).ToString('o') -Force
    }
    $Item.Status = if ($n -ge $script:MaxPerPost) { 'Xong' } else { "Đã chia sẻ $n" }
}

# Ghi Nhật Ký SM qua tool có sẵn của dự án (chỉ khi app nằm trong thư mục dự án). Trả chuỗi kết quả.
function Write-SmockLog([string]$AppDir, [string]$Nick, [string]$Place, [string]$Content, [int]$Count, [string]$Url = '', [string]$Status = 'Xong', [int]$LichRow = 0, [string]$Kind = 'Đăng bài') {
    $tool = Join-Path (Get-ProjectRoot $AppDir) 'tools\ghi-log-webhook.ps1'
    if ($Nick -notmatch '^SM0[1-8]$') { return 'Không ghi nhật ký: tên hiển thị không bắt đầu bằng SMxx.' }
    if (-not (Test-Path -LiteralPath $tool)) { return 'Không ghi nhật ký: không thấy tools\ghi-log-webhook.ps1.' }
    $p = @{}; if ($Url) { $p.Url = $Url; $p.CheDo = 'Công khai' }; if ($LichRow -gt 0) { $p.LichRow = $LichRow }
    (& $tool $Nick $Kind $Place $Content $Status $Count @p) -join ' '
}

# ---- Hẹn giờ: đến giờ app tự mở hồ sơ, chép caption, hiện cửa sổ nhắc. Người bấm Đăng. ----
$script:LateMinutes = 30    # trễ quá mức này (máy tắt, app đóng) thì không tự mở nữa
function Set-ItemSchedule($Item, [datetime]$When, [datetime]$Now = (Get-Date)) {
    if ($Item.Status -ne 'Chờ đăng') { throw "$($Item.Code) không còn ở trạng thái Chờ đăng." }
    if ($When -lt $Now.AddMinutes(-1)) { throw 'Giờ hẹn đã qua.' }
    $Item.When = $When.ToString('yyyy-MM-dd HH:mm')
    $Item | Add-Member -NotePropertyName Armed -NotePropertyValue $true -Force
    $Item | Add-Member -NotePropertyName Missed -NotePropertyValue $false -Force
}
function Clear-ItemSchedule($Item) { $Item | Add-Member -NotePropertyName Armed -NotePropertyValue $false -Force }
# Trả bài đến giờ sớm nhất (Due) và các bài vừa bị lỡ giờ (Missed). Bài trả ra được tắt hẹn để không nổ lại.
function Step-Schedule($Items, [datetime]$Now = (Get-Date)) {
    $missed = @(); $due = $null
    foreach ($i in @($Items | Where-Object { $_.PSObject.Properties['Armed'] -and $_.Armed -and $_.Status -eq 'Chờ đăng' } | Sort-Object When)) {
        $when = [datetime]::ParseExact($i.When, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture)
        if ($when -gt $Now) { continue }
        if (($Now - $when).TotalMinutes -ge $script:LateMinutes) { Clear-ItemSchedule $i; $i.Missed = $true; $missed += $i }
        elseif (-not $due) { Clear-ItemSchedule $i; $due = $i }
    }
    [pscustomobject]@{ Due = $due; Missed = $missed }
}

# 3 khung giờ đăng (giờ VN). Mặc định như cũ; người dùng chỉnh được, lưu ở slots.json
$script:DefaultSlots = @(@('06:00', '08:00'), @('09:00', '11:00'), @('19:00', '22:00'))
$script:SlotTimes = $script:DefaultSlots
function ConvertTo-Minutes([string]$T) { if ($T -notmatch '^([01]?\d|2[0-3]):([0-5]\d)$') { throw "Giờ không hợp lệ: $T (dạng HH:mm)." }; [int]$Matches[1] * 60 + [int]$Matches[2] }
function Test-SlotTimes($Times) {
    if (@($Times).Count -ne 3) { throw 'Cần đúng 3 khung giờ.' }
    $prev = -1; $n = 0
    foreach ($t in $Times) { $n++; $a = ConvertTo-Minutes $t[0]; $b = ConvertTo-Minutes $t[1]
        if ($b - $a -lt 60) { throw "Khung $n phải dài ít nhất 60 phút." }
        if ($a -le $prev) { throw "Khung $n phải bắt đầu sau khi khung trước kết thúc." }
        $prev = $b }
}
function Get-SlotSettings([string]$DataDir = (Get-DefaultDataDir)) {
    $j = Read-Json (Join-Path $DataDir 'slots.json')
    if ($j -and $j.slots) { try { $t = @($j.slots | ForEach-Object { , @([string]$_.from, [string]$_.to) }); Test-SlotTimes $t; return , $t } catch { } }
    , $script:DefaultSlots
}
function Save-SlotSettings($Times, [string]$DataDir = (Get-DefaultDataDir)) {
    Test-SlotTimes $Times
    Save-Json (Join-Path $DataDir 'slots.json') @{ slots = @($Times | ForEach-Object { @{ from = $_[0]; to = $_[1] } }) }
    $script:SlotTimes = $Times
}
function Get-SlotLabel([int]$N) { "Khung $N · $($script:SlotTimes[$N - 1][0])–$($script:SlotTimes[$N - 1][1])" }
function ConvertTo-When([string]$Text) { $d = [datetime]::MinValue; if ($Text -and [datetime]::TryParse($Text, [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) { $d } }
# 'Khung 1' | 'Khung 2' | 'Khung 3' | 'Khác'. Trong khung trước, rồi mới nới 30 phút hai đầu.
function Get-Slot([string]$When) {
    $d = ConvertTo-When $When; if (-not $d) { return 'Khác' }
    $m = $d.Hour * 60 + $d.Minute
    foreach ($pad in 0, 30) { for ($n = 0; $n -lt 3; $n++) {
        if ($m -ge (ConvertTo-Minutes $script:SlotTimes[$n][0]) - $pad -and $m -le (ConvertTo-Minutes $script:SlotTimes[$n][1]) + $pad) { return "Khung $($n + 1)" } } }
    'Khác'
}
# Bài đã duyệt tự hẹn đúng giờ trong Lịch SM (nếu giờ đó chưa qua). Trả $true nếu vừa hẹn.
function Set-AutoSchedule($Item, [string]$When, [datetime]$Now = (Get-Date)) {
    $d = ConvertTo-When $When
    if (-not $d -or $Item.Status -ne 'Chờ đăng' -or $d -le $Now) { return $false }
    Set-ItemSchedule $Item $d $Now; $true
}

# Kho bài viết: tạo gói (ảnh KE Studio), gửi Copilot viết caption, nhận kết quả, duyệt; đồng bộ lịch n8n.
$script:WA = '+84 855 555 490'
$script:Footer = @(
    '—————————', '📲 Contact us for wholesale & custom production:', "WhatsApp / Phone: $script:WA", "👉 https://wa.me/$($script:WA -replace '\D','')",
    '—————————', '🌐 Website: https://k-embroidery.com', '💌 Instagram: k_embroidery_smockedclothing', '📍 Facebook: K-Embroidery Factory') -join "`n"

function Get-ProjectPaths([string]$AppDir) {
    $root = Get-ProjectRoot $AppDir
    [pscustomobject]@{
        Root = $root; Packs = Join-Path $root 'anh-dang-bai'
        Remake = Join-Path $root 'tools\ke-studio-remake.mjs'; Cover = Join-Path $root 'thiet-ke\anh-bia\tao_anh_bia.py'
        Copilot = 'C:\smock-level2-copilot'
    }
}

function Get-Review([string]$Folder) { Read-Json (Join-Path $Folder 'duyet.json') }
function Save-Review([string]$Folder, $Review) {
    $Review.Updated = (Get-Date).ToString('yyyy-MM-dd HH:mm'); Save-Json (Join-Path $Folder 'duyet.json') $Review
}
function New-Review([string]$Nick = '', [int]$LichRow = 0) {
    [pscustomobject]@{ Status = 'Chờ caption'; TaskId = ''; Variants = @(); Nick = $Nick; LichRow = $LichRow; Updated = '' }
}
function Get-Packages([string]$PacksDir) {
    if (-not (Test-Path -LiteralPath $PacksDir)) { return @() }
    @(Get-ChildItem -LiteralPath $PacksDir -Directory | ForEach-Object {
        $r = Get-Review $_.FullName
        if ($r) {
            $status = $r.Status
            if ($status -notin 'Đã duyệt', 'Bỏ', 'Đang đổi content' -and -not @(Get-PackageImages $_.FullName).Count) { $status = 'Chờ ảnh' }
            [pscustomobject]@{ Code = $_.Name; Folder = $_.FullName; Status = $status; Nick = $r.Nick; Review = $r }
        }
    } | Sort-Object Code -Descending)
}
function Get-PackageImages([string]$Folder) {
    $d = Join-Path $Folder 'remake'
    if (-not (Test-Path -LiteralPath $d)) { return @() }
    @(Get-ChildItem -LiteralPath $d -File | Where-Object { $_.Extension -match '^\.(jpe?g|png|webp)$' } | Sort-Object Name | ForEach-Object FullName)
}

# Tạo gói mới từ thư mục ảnh gốc + caption nguồn
function New-Package([string]$PacksDir, [string]$SourceDir, [string]$SourceCaption) {
    $imgs = @(Get-ChildItem -LiteralPath $SourceDir -File | Where-Object { $_.Extension -match '^\.(jpe?g|png|webp|heic)$' } | Select-Object -First 12)
    if (-not $imgs.Count) { throw 'Thư mục nguồn không có ảnh.' }
    if ([string]::IsNullOrWhiteSpace($SourceCaption)) { throw 'Cần caption nguồn để Copilot viết lại.' }
    $base = 'A' + (Get-Date -Format 'MMdd'); $n = 1
    while (Test-Path (Join-Path $PacksDir "$base-$n")) { $n++ }
    $dir = Join-Path $PacksDir "$base-$n"
    New-Item -ItemType Directory -Force $dir | Out-Null
    $imgs | Copy-Item -Destination $dir
    [IO.File]::WriteAllText((Join-Path $dir 'caption.txt'), $SourceCaption, (New-Object Text.UTF8Encoding $false))
    Save-Review $dir (New-Review)
    $dir
}

# Bỏ phần liên hệ khỏi caption nguồn trước khi gửi Copilot (repo cấp 2 không nhận số điện thoại / email)
function Remove-Contacts([string]$Text) {
    (($Text -split "`r?`n") | Where-Object { $_ -notmatch '(\+?\d[\d\s.\-]{8,}\d)|[\w.+-]+@[\w-]+\.\w+|wa\.me|https?://|WhatsApp|Instagram|Facebook:|\{\{MA_BAI\}\}|code K\d{3}' }) -join "`n"
}

# Ghép caption Copilot viết vào cấu trúc cố định (thân bài + khối liên hệ + hashtag)
function Format-Caption([string]$Variant) {
    $lines = ($Variant -replace '[^.!?\n]*\{\{MA_BAI\}\}[^.!?\n]*[.!?]?', '') -split "`r?`n"
    $tags = @($lines | Where-Object { $_ -match '^\s*(#\w+\s*)+$' })
    $body = (@($lines | Where-Object { $_ -notmatch '^\s*(#\w+\s*)+$' }) -join "`n").Trim()
    $body = $body -replace '\b30 (pieces|pcs)\b', '15 $1'
    $out = "$body`n`n$script:Footer"
    if ($tags.Count) { $out += "`n`n" + (($tags -join ' ').Trim()) } else { $out += "`n`n#KEmbroidery #SmockedClothing #WholesaleKidsClothing #CustomKidsClothing" }
    $out
}

function Get-NextTaskId([string]$Repo, [datetime]$Now = (Get-Date)) {
    $d = $Now.ToString('yyyyMMdd')
    $used = @(Get-ChildItem -Path "$Repo\inbox\captions", "$Repo\done", "$Repo\outbox\captions" -Filter "CAP-$d-*.json" -ErrorAction SilentlyContinue |
        ForEach-Object { if ($_.BaseName -match '-(\d{3})$') { [int]$Matches[1] } })
    $n = 500; while ($used -contains $n) { $n++ }   # 500+ dành cho app, n8n dùng số nhỏ
    'CAP-{0}-{1:000}' -f $d, $n
}

# Viết file việc vào inbox repo cấp 2 (chưa chạy git)
function New-CaptionJob([string]$Folder, [string]$Repo) {
    if (-not (Test-Path -LiteralPath "$Repo\inbox")) { throw "Không thấy repo Copilot: $Repo" }
    $src = Join-Path $Folder 'caption.txt'
    if (-not (Test-Path -LiteralPath $src)) { throw 'Gói không có caption.txt (caption nguồn).' }
    $r = Get-Review $Folder; if (-not $r) { $r = New-Review }
    $id = Get-NextTaskId $Repo
    $job = [ordered]@{ task_id = $id; kind = 'caption'; sheet_row = 2; source_code = (Split-Path $Folder -Leaf)
        source_caption = (Remove-Contacts ([IO.File]::ReadAllText($src, [Text.Encoding]::UTF8))).Trim(); type = 'wall'; image_link = ''; variants = 3 }
    New-Item -ItemType Directory -Force "$Repo\inbox\captions" | Out-Null
    [IO.File]::WriteAllText("$Repo\inbox\captions\$id.json", (ConvertTo-Json $job), (New-Object Text.UTF8Encoding $false))
    $r.TaskId = $id; $r.Status = 'Đã gửi Copilot'; Save-Review $Folder $r
    $id
}

# Đọc kết quả Copilot (outbox, hoặc done nếu n8n đã chuyển). Trả $true nếu vừa nhận được.
function Receive-Caption([string]$Folder, [string]$Repo) {
    $r = Get-Review $Folder
    if (-not $r -or -not $r.TaskId -or $r.Status -ne 'Đã gửi Copilot') { return $false }
    foreach ($p in "$Repo\outbox\captions\$($r.TaskId).json", "$Repo\done\$($r.TaskId).json") {
        if (-not (Test-Path -LiteralPath $p)) { continue }
        $o = Read-Json $p
        if (-not $o -or $o.source_code -ne (Split-Path $Folder -Leaf)) { continue }
        $r.Variants = @($o.variants | ForEach-Object { Format-Caption $_.caption })
        $r.Status = 'Chờ duyệt'; Save-Review $Folder $r
        return $true
    }
    $false
}

function Approve-Package([string]$Folder, [string]$Caption) {
    if ((Get-Review $Folder).Status -eq 'Đang đổi content') { throw 'Bài đang đổi content, chờ xong đã.' }
    if (-not @(Get-PackageImages $Folder).Count) { throw 'Gói chưa có ảnh remake.' }
    if ([string]::IsNullOrWhiteSpace($Caption)) { throw 'Caption trống.' }
    if ($Caption -notmatch [regex]::Escape($script:WA)) { throw "Caption phải có số WhatsApp chung $script:WA." }
    if ($Caption -match '\{\{MA_BAI\}\}|\bK\d{3}\b') { throw 'Caption còn mã bài nội bộ (Kxxx / {{MA_BAI}}).' }
    [IO.File]::WriteAllText((Join-Path $Folder 'caption-remake.txt'), ($Caption -replace "`r`n", "`n"), (New-Object Text.UTF8Encoding $false))
    $r = Get-Review $Folder; if (-not $r) { $r = New-Review }
    $r.Status = 'Đã duyệt'; Save-Review $Folder $r
}
function Set-PackageStatus([string]$Folder, [string]$Status) { $r = Get-Review $Folder; $r.Status = $Status; Save-Review $Folder $r }

# Bỏ 1 ảnh khỏi bài (chuyển sang remake\bo, không xoá)
function Remove-PackageImage([string]$Path) {
    $bo = Join-Path (Split-Path $Path) 'bo'; New-Item -ItemType Directory -Force $bo | Out-Null
    Move-Item -LiteralPath $Path -Destination (Join-Path $bo (Split-Path $Path -Leaf)) -Force
}

# ---- Đồng bộ n8n: dòng "đăng tường Kxxx" từ hôm nay trong Lịch SM ----
function ConvertFrom-ScheduleRows($Rows, [datetime]$Today = (Get-Date)) {
    $t = $Today.ToString('yyyy-MM-dd'); $row = 0
    foreach ($r in $Rows) {
        $row++
        if ($r.A -lt $t -or $r.H -ne 'Chờ' -or $r.G -ne 'Có' -or $r.F -notmatch 'đăng tường.*?\b(K\d{3,})\b') { continue }
        [pscustomobject]@{ Row = $row; Date = $r.A; Time = $r.B; Nick = $r.C; Code = $Matches[1] }
    }
}
function Get-ScheduleFromSheet([string]$SheetId) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $u = "https://docs.google.com/spreadsheets/d/$SheetId/gviz/tq?tqx=out:csv&headers=0&sheet=" + [uri]::EscapeDataString('Lịch SM') + '&range=A1:H20000'
    $bytes = (Invoke-WebRequest $u -UseBasicParsing -TimeoutSec 30).RawContentStream.ToArray()
    # range bắt đầu từ A1 nên chỉ số (1-based) = số dòng sheet
    [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Csv -Header A, B, C, D, E, F, G, H
}
# Gắn duyet.json cho gói n8n (L1-03) đã chuẩn bị. Trả số gói mới và danh sách mã chưa có gói.
function Sync-Schedule($Jobs, [string]$PacksDir) {
    $new = 0; $missing = @()
    foreach ($j in $Jobs) {
        $dir = Join-Path $PacksDir $j.Code
        if (-not (Test-Path -LiteralPath (Join-Path $dir 'caption.txt'))) { $missing += $j.Code; continue }
        $r = Get-Review $dir
        $when = "$($j.Date) $($j.Time)".Trim()
        if (-not $r) { $r = New-Review $j.Nick $j.Row; Set-ReviewValue $r 'When' $when; Save-Review $dir $r; $new++ }
        elseif ($r.PSObject.Properties['OrigWhen'] -and $r.OrigWhen -eq $when) { if ($r.LichRow -ne $j.Row) { $r.LichRow = $j.Row; Save-Review $dir $r } }   # đã dời khỏi giờ này
        elseif ($r.LichRow -ne $j.Row -or $r.When -ne $when) { $r.LichRow = $j.Row; $r.Nick = $j.Nick; Set-ReviewValue $r 'When' $when; Save-Review $dir $r }
    }
    [pscustomobject]@{ New = $new; Missing = $missing }
}

# ---- Làm lại đúng một ảnh ----
# Ảnh gốc của remake\NN.jpg: theo remake\map.json; gói cũ chưa có map thì theo số thứ tự
function Get-SourceImages([string]$Image) {
    $remake = Split-Path $Image; $pack = Split-Path $remake; $name = Split-Path $Image -Leaf
    $orig = @(Get-ChildItem -LiteralPath $pack -File | Where-Object { $_.Extension -match '^\.(jpe?g|png|webp|heic|heif)$' } | Sort-Object Name | Select-Object -First 12)
    if (-not $orig.Count) { throw 'Gói không còn ảnh gốc.' }
    $mapFile = Join-Path $remake 'map.json'
    if (Test-Path -LiteralPath $mapFile) {
        $m = ([IO.File]::ReadAllText($mapFile, [Text.Encoding]::UTF8) | ConvertFrom-Json).$name
        if ($m) {
            $found = @($m | ForEach-Object { Join-Path $pack $_ })
            if (@($found | Where-Object { -not (Test-Path -LiteralPath $_) }).Count) { throw 'Thiếu ảnh gốc của ảnh này.' }
            return $found
        }
    }
    if ($orig.Count -eq 1) { return @($orig[0].FullName) }
    # chỉ có 01.jpg và chưa bỏ ảnh nào → đó là ảnh ghép cả bộ
    if ($name -eq '01.jpg' -and @(Get-PackageImages $pack).Count -eq 1 -and -not (Test-Path -LiteralPath (Join-Path $remake 'bo\02.jpg'))) { return @($orig.FullName) }
    if ($name -match '^(\d+)\.' -and [int]$Matches[1] -ge 1 -and [int]$Matches[1] -le $orig.Count) { return @($orig[[int]$Matches[1] - 1].FullName) }
    throw "Không xác định được ảnh gốc của $name."
}
function Get-RedoArguments([string]$Script, [string]$Image) {
    $src = @(Get-SourceImages $Image) | ForEach-Object { "`"$_`"" }
    "`"$Script`" --redo `"$Image`" $($src -join ' ')"
}
function Get-PreviousImage([string]$Image) {
    $bo = Join-Path (Split-Path $Image) 'bo'; if (-not (Test-Path -LiteralPath $bo)) { return }
    $base = [IO.Path]::GetFileNameWithoutExtension($Image)
    Get-ChildItem -LiteralPath $bo -File | Where-Object { $_.Name -match "^$([regex]::Escape($base))_\d+\.jpg$" } | Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
}
# Đổi chỗ ảnh hiện tại với bản trước (bấm lần nữa thì quay lại)
function Restore-PreviousImage([string]$Image) {
    $prev = Get-PreviousImage $Image; if (-not $prev) { throw 'Ảnh này chưa có bản trước.' }
    $tmp = "$Image.tmp"
    Move-Item -LiteralPath $Image -Destination $tmp
    Move-Item -LiteralPath $prev -Destination $Image
    $stamp = (Get-Date).ToUniversalTime().ToString('yyyyMMddHHmmssfff')
    Move-Item -LiteralPath $tmp -Destination (Join-Path (Split-Path $prev) "$([IO.Path]::GetFileNameWithoutExtension($Image))_$stamp.jpg")
}

# ---- Đổi hẳn sang content khác (n8n L1-10 sửa dòng lịch, L1-03 gói lại) ----
$script:SwapUrl = 'http://localhost:5678/webhook/smock-doi-content'
$script:SwapMinutes = 8
# Gọi n8n mà giao diện vẫn vẽ (chim vỗ cánh): gửi bất đồng bộ rồi bơm sự kiện trong lúc chờ
function Invoke-SmockWebhook([string]$Url, $Body, [string]$Token, [int]$TimeoutSec = 90) {
    Add-Type -AssemblyName System.Windows.Forms
    $w = New-Object Net.WebClient; $w.Encoding = [Text.Encoding]::UTF8
    $w.Headers['x-smock-token'] = $Token; $w.Headers['Content-Type'] = 'application/json'
    try {
        $task = $w.UploadStringTaskAsync([uri]$Url, 'POST', (ConvertTo-Json $Body -Depth 5))
        $end = (Get-Date).AddSeconds($TimeoutSec)
        while (-not $task.IsCompleted) { if ((Get-Date) -gt $end) { $w.CancelAsync(); throw 'n8n không trả lời kịp.' }; [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 30 }
        if ($task.IsFaulted) { throw $task.Exception.GetBaseException().Message }
        if ($task.Result) { $task.Result | ConvertFrom-Json }
    } finally { $w.Dispose() }
}

# Gửi không chờ: giao diện tiếp tục dùng được, đồng hồ hỏi kết quả bằng Complete-AsyncWebhook
function Get-SmockToken { $t = $env:SMOCK_LOG_TOKEN; if (-not $t) { $t = [Environment]::GetEnvironmentVariable('SMOCK_LOG_TOKEN', 'User') }; $t }
function Start-AsyncWebhook([string]$Url, $Body, [string]$Token, [int]$TimeoutSec = 90) {
    $w = New-Object Net.WebClient; $w.Encoding = [Text.Encoding]::UTF8
    $w.Headers['x-smock-token'] = $Token; $w.Headers['Content-Type'] = 'application/json'
    @{ Client = $w; Task = $w.UploadStringTaskAsync([uri]$Url, 'POST', (ConvertTo-Json $Body -Depth 5)); Deadline = (Get-Date).AddSeconds($TimeoutSec) }
}
# @{ Done = $false } nếu còn chờ; @{ Done = $true; Result = … } khi xong; ném lỗi nếu hỏng hoặc quá hạn
function Complete-AsyncWebhook($A) {
    if (-not $A.Task.IsCompleted) {
        if ((Get-Date) -gt $A.Deadline) { $A.Client.CancelAsync(); $A.Client.Dispose(); throw 'n8n không trả lời kịp.' }
        return @{ Done = $false }
    }
    try {
        if ($A.Task.IsFaulted) { throw $A.Task.Exception.GetBaseException().Message }
        if ($A.Task.IsCanceled) { throw 'Yêu cầu bị huỷ.' }
        $res = if ($A.Task.Result) { $A.Task.Result | ConvertFrom-Json } else { [pscustomobject]@{} }
        @{ Done = $true; Result = $res }
    } finally { $A.Client.Dispose() }
}

# ---- Tạo toàn bộ bài cho ngày mai (n8n L1-02 xếp lịch, L1-03 gói ảnh) ----
$script:GenerateUrl = 'http://localhost:5678/webhook/smock-tao-bai-mai'
$script:GenerateMinutes = 30
$script:PostsPerDay = 24    # 8 nick x 3 khung
# Bấm lúc nửa đêm về sáng (0-4h) thì "ngày mai" chính là hôm nay
function Get-GenerateDay([datetime]$Now = (Get-Date)) { if ($Now.Hour -lt 5) { $Now.ToString('yyyy-MM-dd') } else { $Now.AddDays(1).ToString('yyyy-MM-dd') } }
function Request-Generate([string]$Day, $Slots) {
    $token = $env:SMOCK_LOG_TOKEN; if (-not $token) { $token = [Environment]::GetEnvironmentVariable('SMOCK_LOG_TOKEN', 'User') }
    try { $null = Invoke-SmockWebhook $script:GenerateUrl @{ day = $Day; slots = @($Slots | ForEach-Object { , @($_[0], $_[1]) }) } $token 30 }
    catch { throw "Không gọi được n8n (tạo bài). Kiểm n8n đang chạy và L1-02 đang bật. $($_.Exception.Message)" }
}
# Số bài của ngày trong lịch và số gói đã đủ caption + ảnh làm lại
function Get-GenerateProgress($Jobs, [string]$PacksDir, [string]$Day) {
    $mine = @($Jobs | Where-Object { $_.Date -eq $Day })
    $ready = @($mine | Where-Object { $d = Join-Path $PacksDir $_.Code; (Test-Path -LiteralPath (Join-Path $d 'caption.txt')) -and (Test-Path -LiteralPath (Join-Path $d 'remake\map.json')) }).Count
    [pscustomobject]@{ Jobs = $mine.Count; Ready = $ready; Nicks = @($mine.Nick | Sort-Object -Unique).Count; Done = ($mine.Count -ge $script:PostsPerDay -and $ready -ge $mine.Count) }
}
function Request-ContentSwap([string]$Code, [int]$LichRow) {
    $token = $env:SMOCK_LOG_TOKEN; if (-not $token) { $token = [Environment]::GetEnvironmentVariable('SMOCK_LOG_TOKEN', 'User') }
    try { $r = Invoke-SmockWebhook $script:SwapUrl @{ code = $Code; lich_row = $LichRow } $token }
    catch { throw "Không gọi được n8n (đổi content). Kiểm n8n đang chạy, L1-10 đang bật, đăng nhập Google còn hạn. $($_.Exception.Message)" }
    if (-not $r.ok) { throw "n8n không đổi: $(if ($r.errors) { $r.errors -join '; ' } else { 'không có phản hồi (kiểm đăng nhập Google trong n8n)' })" }
    $r
}
# Cất content cũ (ảnh gốc, caption, remake) vào <gói>\bo\<thời điểm>, giữ lại duyet.json
function Backup-PackContent([string]$Folder) {
    $to = Join-Path $Folder ('bo\' + (Get-Date -Format 'yyyyMMdd-HHmmssfff'))
    New-Item -ItemType Directory -Force $to | Out-Null
    Get-ChildItem -LiteralPath $Folder | Where-Object { $_.Name -notin 'bo', 'duyet.json' } | ForEach-Object { Move-Item -LiteralPath $_.FullName -Destination $to }
    $to
}
function Restore-PackContent([string]$Folder, [string]$Backup) { Get-ChildItem -LiteralPath $Backup | ForEach-Object { Move-Item -LiteralPath $_.FullName -Destination $Folder } }
function Set-ReviewValue($Review, [string]$Name, $Value) { $Review | Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force }
# Bước 1: cất content cũ và đánh dấu "Đang đổi content" (chưa gọi n8n)
function Begin-ContentSwap([string]$Folder) {
    $r = Get-Review $Folder
    if (-not $r -or [int]$r.LichRow -lt 2) { throw 'Bài này không nằm trong Lịch SM (n8n). Dùng "Tạo bài mới…" để đổi content.' }
    if ($r.Status -eq 'Đang đổi content') { throw 'Bài đang đổi content, chờ xong đã.' }
    $backup = Backup-PackContent $Folder
    $prev = $r.Status
    $r.Status = 'Đang đổi content'; Set-ReviewValue $r 'SwapAt' ((Get-Date).ToString('o')); Save-Review $Folder $r
    @{ Folder = $Folder; Backup = $backup; Prev = $prev; Code = (Split-Path $Folder -Leaf); Row = [int]$r.LichRow }
}
# Bước 2: n8n trả lời. Lỗi → trả content cũ về như chưa đổi; thành công → ghi dòng lịch mới.
function Finish-ContentSwap($Req, $Res, [string]$Err) {
    $r = Get-Review $Req.Folder
    if ($Err) { Restore-PackContent $Req.Folder $Req.Backup; $r.Status = $Req.Prev; Save-Review $Req.Folder $r; throw $Err }
    $r.Status = 'Đang đổi content'; $r.TaskId = ''; $r.Variants = @(); $r.LichRow = [int]$Res.row
    Set-ReviewValue $r 'Content' ([string]$Res.content)
    Set-ReviewValue $r 'SwapAt' ((Get-Date).ToString('o'))
    Save-Review $Req.Folder $r
    $Res
}
function Start-ContentSwap([string]$Folder, [scriptblock]$Request = { param($c, $row) Request-ContentSwap $c $row }) {
    $req = Begin-ContentSwap $Folder
    try { $res = & $Request $req.Code $req.Row } catch { try { $null = Finish-ContentSwap $req $null $_.Exception.Message } catch { }; throw }
    Finish-ContentSwap $req $res ''
}# 'done' = gói mới đã đủ → Chờ caption; 'timeout' = quá hạn → Chờ ảnh; 'wait' = còn đang gói
function Complete-ContentSwap([string]$Folder, [datetime]$Now = (Get-Date)) {
    $r = Get-Review $Folder; if (-not $r -or $r.Status -ne 'Đang đổi content') { return }
    $cap = Test-Path -LiteralPath (Join-Path $Folder 'caption.txt')
    if ($cap -and (Test-Path -LiteralPath (Join-Path $Folder 'remake\map.json')) -and @(Get-PackageImages $Folder).Count) { $r.Status = 'Chờ caption'; Save-Review $Folder $r; return 'done' }
    if (($Now - [datetime]$r.SwapAt).TotalMinutes -ge $script:SwapMinutes) { $r.Status = 'Chờ ảnh'; Save-Review $Folder $r; return 'timeout' }
    'wait'
}

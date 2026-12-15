# Kết bạn: gom ứng viên → Copilot lọc → người dùng tự bấm Add friend trong đúng hồ sơ.
# App KHÔNG tự cào Facebook bằng phiên đăng nhập và không tự gửi lời mời. Không lưu số điện thoại / email.
$script:FriendDailyCap = 3        # lời mời tối đa mỗi hồ sơ mỗi ngày
$script:FriendGapMinutes = 20     # cách nhau giữa 2 lời mời cùng hồ sơ

function Get-Friends([string]$DataDir) { @(Read-Json (Join-Path $DataDir 'friends.json') | ForEach-Object { $_ } | Where-Object { $_ -and $_.Id }) }
function Save-Friends($Items, [string]$DataDir) { Save-Json (Join-Path $DataDir 'friends.json') @($Items) }

function ConvertTo-ProfileUrl([string]$Url) {
    $m = [regex]::Match($Url, 'https://(?:www\.|web\.|m\.)?facebook\.com/(?:(profile\.php\?id=\d+)|((?!(?:groups|share|posts|photo|watch|reel|events|pages|story\.php|permalink\.php|marketplace)\b)[A-Za-z0-9.]{3,}))')
    if (-not $m.Success) { return $null }
    "https://www.facebook.com/" + $(if ($m.Groups[1].Success) { $m.Groups[1].Value } else { $m.Groups[2].Value })
}
function Remove-Pii([string]$Text) { (($Text -replace '[\w.+-]+@[\w-]+\.\w+', '') -replace '\+?\d[\d .\-]{7,}\d', '').Trim() }

# Mỗi dòng: "Tên | ghi chú công khai | link" (thứ tự tự do, chỉ cần có link trang cá nhân)
function ConvertFrom-FriendText([string]$Text, [string]$Source = 'Dán tay') {
    foreach ($line in ($Text -split "`r?`n")) {
        $m = [regex]::Match($line, 'https://\S+facebook\.com/[^\s|]+|https://facebook\.com/[^\s|]+')
        if (-not $m.Success) { continue }
        $url = ConvertTo-ProfileUrl $m.Value; if (-not $url) { continue }
        $parts = @(($line.Replace($m.Value, '') -split '\||\t') | ForEach-Object { (Remove-Pii $_) } | Where-Object { $_ })
        [pscustomobject]@{ Id = [guid]::NewGuid().ToString('N').Substring(0, 10); Url = $url
            Name = $(if ($parts.Count) { $parts[0] } else { ($url -split '/')[-1] }); Note = (@($parts | Select-Object -Skip 1) -join ' · ')
            Source = $Source; Status = 'Mới'; Score = ''; Reason = ''; ProfileKey = ''; SentAt = ''; TaskId = '' }
    }
}
function Add-Candidates($Existing, $New) {
    $seen = @{}; foreach ($f in $Existing) { $seen[$f.Url.ToLower()] = $true }
    $out = @($Existing)
    foreach ($f in $New) { if (-not $seen[$f.Url.ToLower()]) { $seen[$f.Url.ToLower()] = $true; $out += $f } }
    $out
}
# Nguồn có sẵn: tab Add Friend (STT, Link, Tình trạng) – dòng chưa add
function Get-SheetCandidates([string]$SheetId) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $u = "https://docs.google.com/spreadsheets/d/$SheetId/gviz/tq?tqx=out:csv&headers=0&sheet=" + [uri]::EscapeDataString('Add Friend') + '&range=A2:C3000'
    $rows = [Text.Encoding]::UTF8.GetString((Invoke-WebRequest $u -UseBasicParsing -TimeoutSec 30).RawContentStream.ToArray()) | ConvertFrom-Csv -Header A, B, C
    foreach ($r in $rows) { if ($r.C -match 'Chưa Add') { ConvertFrom-FriendText $r.B "Sheet Add Friend #$($r.A)" } }
}

# Gửi lô ứng viên cho Copilot lọc. Không gửi link, chỉ tên + ghi chú.
function New-FriendJob($Items, [string]$Repo, [datetime]$Now = (Get-Date)) {
    $batch = @($Items | Where-Object { $_.Status -eq 'Mới' -and $_.Note } | Select-Object -First 40)
    if (-not $batch.Count) { throw 'Không có ứng viên "Mới" kèm ghi chú để Copilot lọc (link trơn thì tự đánh giá bằng nút Giữ / Loại).' }
    if (-not (Test-Path -LiteralPath "$Repo\inbox")) { throw "Không thấy repo Copilot: $Repo" }
    $d = $Now.ToString('yyyyMMdd'); $n = 1
    while ((Test-Path "$Repo\inbox\friends\FRD-$d-$('{0:000}' -f $n).json") -or (Test-Path "$Repo\done\FRD-$d-$('{0:000}' -f $n).json")) { $n++ }
    $id = 'FRD-{0}-{1:000}' -f $d, $n
    New-Item -ItemType Directory -Force "$Repo\inbox\friends" | Out-Null
    $job = [ordered]@{ task_id = $id; kind = 'friends'; candidates = @($batch | ForEach-Object { [ordered]@{ id = $_.Id; name = $_.Name; note = $_.Note } }) }
    [IO.File]::WriteAllText("$Repo\inbox\friends\$id.json", (ConvertTo-Json $job -Depth 5), (New-Object Text.UTF8Encoding $false))
    foreach ($f in $batch) { $f.Status = 'Đang lọc'; $f.TaskId = $id }
    $id
}
function Receive-FriendResults($Items, [string]$Repo) {
    $got = 0
    foreach ($task in @($Items | Where-Object { $_.Status -eq 'Đang lọc' } | ForEach-Object TaskId | Sort-Object -Unique)) {
        foreach ($p in "$Repo\outbox\friends\$task.json", "$Repo\done\$task.json") {
            if (-not (Test-Path -LiteralPath $p)) { continue }
            foreach ($r in (Read-Json $p).items) {
                $f = $Items | Where-Object { $_.Id -eq $r.id -and $_.Status -eq 'Đang lọc' } | Select-Object -First 1
                if ($f) { $f.Score = [string]$r.score; $f.Reason = $r.reason; $f.Status = $(if ($r.keep) { 'Đề xuất' } else { 'Loại' }); $got++ }
            }
            break
        }
    }
    $got
}

function Get-FriendState($Items, [string]$ProfileKey, [string]$DataDir, [datetime]$Now = (Get-Date)) {
    $today = @($Items | Where-Object { $_.ProfileKey -ceq $ProfileKey -and $_.SentAt -and ([datetime]$_.SentAt).Date -eq $Now.Date })
    $wait = 0
    if ($today.Count) { $last = ($today | ForEach-Object { [datetime]$_.SentAt } | Sort-Object | Select-Object -Last 1); $wait = [Math]::Max(0, [int][Math]::Ceiling($script:FriendGapMinutes - ($Now - $last).TotalMinutes)) }
    $why = ''
    if (Test-ShareBlocked "friend:$ProfileKey" $DataDir $Now) { $why = 'Hồ sơ đã bị đánh dấu Facebook chặn kết bạn hôm nay.' }
    elseif ($today.Count -ge $script:FriendDailyCap) { $why = "Hồ sơ đã đủ $($script:FriendDailyCap) lời mời hôm nay." }
    elseif ($wait -gt 0) { $why = "Chờ thêm $wait phút giữa 2 lời mời." }
    [pscustomobject]@{ Sent = $today.Count; CanSend = -not $why; Reason = $why }
}
function Set-FriendSent($Items, $Friend, [string]$ProfileKey, [string]$DataDir, [string]$As = 'Đã gửi lời mời', [datetime]$Now = (Get-Date)) {
    if ($Friend.Status -notin 'Đề xuất', 'Mới') { throw "Ứng viên đang ở trạng thái '$($Friend.Status)'." }
    $s = Get-FriendState $Items $ProfileKey $DataDir $Now
    if (-not $s.CanSend) { throw $s.Reason }
    $Friend.Status = $As; $Friend.ProfileKey = $ProfileKey; $Friend.SentAt = $Now.ToString('o')
}

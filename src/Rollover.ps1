# Bài chưa duyệt mà khung giờ đã qua: tự dời sang khung kế tiếp còn trống của đúng nick đó (có thể sang ngày sau).
# Người dùng không ưng thì bấm Bỏ bài; còn nằm đó nghĩa là chưa kịp xem.
$script:RolloverFinal = @('Đã duyệt', 'Bỏ', 'Đang đổi content')

function Get-SlotWindow([datetime]$Day, [int]$N) {
    $a = ConvertTo-Minutes $script:SlotTimes[$N - 1][0]; $b = ConvertTo-Minutes $script:SlotTimes[$N - 1][1]
    @{ Start = $Day.Date.AddMinutes($a); End = $Day.Date.AddMinutes($b) }
}
# Hết khung chứa giờ này chưa? (giờ ngoài khung: hết sau 30 phút)
function Get-WhenEnd([datetime]$When) {
    $s = Get-Slot $When.ToString('yyyy-MM-dd HH:mm')
    if ($s -match '(\d)$') { (Get-SlotWindow $When ([int]$Matches[1])).End } else { $When.AddMinutes(30) }
}
# Khung trống kế tiếp (còn ít nhất 15 phút) mà nick chưa có bài nào
function Get-FreeSlotTime([datetime]$Now, $Busy) {
    for ($day = 0; $day -le 14; $day++) {
        for ($n = 1; $n -le 3; $n++) {
            $w = Get-SlotWindow $Now.AddDays($day) $n
            $from = if ($w.Start -gt $Now.AddMinutes(10)) { $w.Start } else { $Now.AddMinutes(10) }
            if ($w.End -lt $from.AddMinutes(15)) { continue }
            if (@($Busy | Where-Object { $_ -ge $w.Start.AddMinutes(-1) -and $_ -le $w.End.AddMinutes(1) }).Count) { continue }
            $span = [int][Math]::Min(75, ($w.End - $from).TotalMinutes - 10)
            return $from.AddMinutes((Get-Random -Minimum 0 -Maximum ([Math]::Max(1, $span))))
        }
    }
}
# Dời các bài chưa duyệt đã lỡ khung. Trả danh sách đã dời.
function Step-Rollover($Packs, [datetime]$Now = (Get-Date)) {
    $moved = @()
    $when = { param($p) ConvertTo-When ([string]$p.Review.When) }
    foreach ($p in @($Packs | Where-Object { $_.Status -notin $script:RolloverFinal -and $_.Nick -and $_.Review.When } | Sort-Object { [string]$_.Review.When })) {
        $w = & $when $p
        if (-not $w -or (Get-WhenEnd $w) -ge $Now) { continue }
        $busy = @($Packs | Where-Object { $_.Nick -eq $p.Nick -and $_.Folder -ne $p.Folder -and $_.Status -ne 'Bỏ' } | ForEach-Object { & $when $_ } | Where-Object { $_ -and $_ -ge $Now.AddMinutes(-1) })
        $new = Get-FreeSlotTime $Now $busy
        if (-not $new) { continue }
        $r = Get-Review $p.Folder
        if (-not $r.PSObject.Properties['OrigWhen']) { Set-ReviewValue $r 'OrigWhen' ([string]$r.When) }
        $old = [string]$r.When; Set-ReviewValue $r 'When' $new.ToString('yyyy-MM-dd HH:mm'); Save-Review $p.Folder $r
        $p.Review = $r
        $moved += [pscustomobject]@{ Code = $p.Code; Nick = $p.Nick; From = $old; To = $r.When }
    }
    $moved
}
# Bài ĐÃ DUYỆT mà chưa được xác nhận là đã đăng (vẫn "Chờ đăng") khi khung giờ hết hoặc bị lỡ giờ:
# đẩy ngay sang ngày hôm sau, cùng giờ, để đăng lại. Bài đã đăng (có link) không đụng tới.
function Step-RollApproved($Items, [datetime]$Now = (Get-Date)) {
    $moved = @()
    foreach ($i in @($Items | Where-Object { $_.Status -eq 'Chờ đăng' } | Sort-Object When)) {
        $w = ConvertTo-When ([string]$i.When); if (-not $w) { continue }
        $missed = $i.PSObject.Properties['Missed'] -and $i.Missed
        if (-not $missed -and (Get-WhenEnd $w) -ge $Now) { continue }
        $busy = @($Items | Where-Object { $_.ProfileKey -ceq $i.ProfileKey -and $_.Id -ne $i.Id -and $_.Status -eq 'Chờ đăng' } | ForEach-Object { ConvertTo-When ([string]$_.When) } | Where-Object { $_ })
        $new = $w.AddDays(1); while ($new -le $Now.AddMinutes(10)) { $new = $new.AddDays(1) }
        for ($k = 0; $k -lt 8 -and @($busy | Where-Object { [Math]::Abs(($_ - $new).TotalMinutes) -lt 60 }).Count; $k++) { $new = $new.AddMinutes(35) }
        $old = [string]$i.When
        $i.When = $new.ToString('yyyy-MM-dd HH:mm')
        $i | Add-Member -NotePropertyName Armed -NotePropertyValue $true -Force
        $i | Add-Member -NotePropertyName Missed -NotePropertyValue $false -Force
        $r = Get-Review $i.Folder
        if ($r) {
            if (-not $r.PSObject.Properties['OrigWhen']) { Set-ReviewValue $r 'OrigWhen' ([string]$r.When) }
            Set-ReviewValue $r 'When' $i.When; Save-Review $i.Folder $r
        }
        $moved += [pscustomobject]@{ Code = $i.Code; Profile = $i.ProfileKey; From = $old; To = $i.When }
    }
    $moved
}
# Duyệt trễ nhưng khung còn: đăng trong vài phút tới thay vì chờ khung sau
function Get-LateApproveTime([string]$When, [datetime]$Now = (Get-Date)) {
    $d = ConvertTo-When $When
    if ($d -and $d -le $Now -and (Get-WhenEnd $d) -ge $Now.AddMinutes(20)) { $Now.AddMinutes((Get-Random -Minimum 4 -Maximum 10)).ToString('yyyy-MM-dd HH:mm') } else { $When }
}

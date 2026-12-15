# Tạo toàn bộ bài ngày mai và chỉnh 3 khung giờ. Logic ở Content.ps1 / Tasks.ps1.
function New-GenerateButton {
    $b = New-Button '★ Tạo bài ngày mai (8 nick × 3)' { Start-Generate }
    $b.Font = New-Object Drawing.Font('Segoe UI Semibold', 10)
    $b
}
function Start-Generate {
    if ($ui.gen) { throw 'Đang tạo bài, chờ xong đã.' }
    $day = Get-GenerateDay
    $show = ([datetime]$day).ToString('dd/MM')
    $ask = "Tạo bài đăng tường ngày $show cho cả 8 nick (kể cả nick đang tạm ngắt), mỗi nick 3 bài theo 3 khung:`n`n$((1..3 | ForEach-Object { Get-SlotLabel $_ }) -join "`n")`n`nBài đã có trong Lịch SM được giữ nguyên, chỉ thêm phần thiếu. Mất khoảng 10–20 phút."
    if ([Windows.Forms.MessageBox]::Show($ask, 'Tạo bài ngày mai', 'YesNo', 'Question') -ne 'Yes') { return }
    $a = Start-AsyncWebhook $script:GenerateUrl @{ day = $day; slots = @($script:SlotTimes | ForEach-Object { , @($_[0], $_[1]) }) } (Get-SmockToken) 30
    $ui.gen = @{ Day = $day; Started = Get-Date; Check = Get-Date; Text = "Đang tạo bài ngày $show…`nn8n đang xếp lịch"; Async = $a }
    Show-Status "Đang gửi yêu cầu tạo bài ngày $show (chạy nền). Giữ app mở."
}
# Gọi định kỳ: đồng bộ gói mới; đủ bài (hoặc hết giờ chờ) thì gửi Copilot viết caption
function Watch-Generate {
    if ($ui.gen -and $ui.gen.Async) {
        try { $s = Complete-AsyncWebhook $ui.gen.Async } catch { $ui.gen = $null; Show-Status "Không gọi được n8n (tạo bài). Kiểm n8n đang chạy và L1-02 đang bật. $($_.Exception.Message)" $true; return }
        if (-not $s.Done) { return }
        $ui.gen.Async = $null; $ui.gen.Check = (Get-Date).AddSeconds(-8); Show-Status "n8n đã nhận yêu cầu tạo bài ngày $(([datetime]$ui.gen.Day).ToString('dd/MM')). Đang xếp lịch và làm ảnh."; return
    }
    if (-not $ui.gen -or ((Get-Date) - $ui.gen.Check).TotalSeconds -lt 20) { return }
    $ui.gen.Check = Get-Date
    $bad = Get-N8nError $ui.gen.Started.AddSeconds(-5) 'L1-02', 'L1-03'
    if ($bad) {
        $ui.gen = $null
        $why = Format-N8nError $bad
        Show-Status "Tạo bài đã dừng. $why" $true
        $null = [Windows.Forms.MessageBox]::Show($why, 'Tạo bài ngày mai: n8n báo lỗi', 'OK', 'Warning')
        return
    }
    $day = $ui.gen.Day; $show = ([datetime]$day).ToString('dd/MM')
    try { $jobs = @(ConvertFrom-ScheduleRows (Get-ScheduleFromSheet $script:SheetId)) } catch { return }
    $p = Get-GenerateProgress $jobs $ui.paths.Packs $day
    $ui.gen.Text = "Đang tạo bài ngày $show…`n$($p.Jobs)/$script:PostsPerDay bài trong lịch · $($p.Ready) bài đã xong ảnh"
    if ($p.Ready -ne $ui.gen.Ready) { $ui.gen.Ready = $p.Ready; $null = Sync-Schedule $jobs $ui.paths.Packs; Update-Packages }
    $late = ((Get-Date) - $ui.gen.Started).TotalMinutes -ge $script:GenerateMinutes
    if (-not $p.Done -and -not $late) { return }
    if (Test-CopilotBusy) { return }
    $ui.gen = $null; Sync-All
    $todo = @($ui.packList | Where-Object { $_.Status -eq 'Chờ caption' -and [string]$_.Review.When -like "$day*" })
    if ($todo.Count) { Send-ToCopilot $todo }
    $msg = "Ngày $($show): $($p.Jobs) bài trong lịch, $($p.Ready) bài đủ ảnh, gửi Copilot $($todo.Count) bài."
    if ($p.Done) { Show-Status $msg } else { Show-Status "$msg Chưa đủ sau $script:GenerateMinutes phút — kiểm n8n (L1-02, L1-03)." $true }
}

function Update-SlotBar {
    if ($ui.approveBtn) { $ui.approveBtn.Text = if ($ui.slotWant) { "✔✔ Duyệt cả Khung $($ui.slotWant)" } else { '✔✔ Duyệt tất cả' } }
    if (-not $ui.slotButtons.Count) { return }
    $today = (Get-Date).ToString('yyyy-MM-dd')
    $live = @($ui.packList | Where-Object { [string]$_.Review.When -ge $today -and $_.Status -ne 'Bỏ' })
    for ($n = 0; $n -le 3; $n++) {
        $b = $ui.slotButtons[$n]
        if ($n) { $mine = @($live | Where-Object { (Get-Slot $_.Review.When) -eq "Khung $n" }); $ok = @($mine | Where-Object { $_.Status -eq 'Đã duyệt' }).Count; $b.Text = "$(Get-SlotLabel $n)  (duyệt $ok/$($mine.Count))" }
        else { $b.Text = 'Tất cả' }
        $on = $ui.slotWant -eq $n
        $b.BackColor = if ($on) { [Drawing.Color]::FromArgb(190, 32, 46) } else { [Drawing.Color]::White }
        $b.ForeColor = if ($on) { [Drawing.Color]::White } else { [Drawing.Color]::FromArgb(190, 32, 46) }
    }
}
function Edit-Slots {
    $f = New-Object Windows.Forms.Form; $f.Text = 'Chỉnh 3 khung giờ đăng (giờ VN)'; $f.Size = '440,300'; $f.StartPosition = 'CenterParent'; $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
    if ($ui.form) { $f.Font = $ui.form.Font; $f.Icon = $ui.form.Icon }
    $boxes = @()
    for ($n = 0; $n -lt 3; $n++) {
        $y = 24 + $n * 44
        $l = New-Object Windows.Forms.Label; $l.Text = "Khung $($n + 1):  từ"; $l.Location = "16,$($y + 4)"; $l.Size = '120,24'; $f.Controls.Add($l)
        $m = New-Object Windows.Forms.Label; $m.Text = 'đến'; $m.Location = "232,$($y + 4)"; $m.Size = '40,24'; $f.Controls.Add($m)
        foreach ($k in 0, 1) { $p = New-Object Windows.Forms.DateTimePicker; $p.Format = 'Custom'; $p.CustomFormat = 'HH:mm'; $p.ShowUpDown = $true; $p.Width = 80
            $p.Location = "$(140 + $k * 140),$y"; $p.Value = (Get-Date).Date.AddMinutes((ConvertTo-Minutes $script:SlotTimes[$n][$k])); $f.Controls.Add($p); $boxes += $p }
    }
    $ok = New-Object Windows.Forms.Button; $ok.Text = 'Lưu'; $ok.DialogResult = 'OK'; $ok.Location = '16,180'; $ok.Size = '100,34'
    $def = New-Object Windows.Forms.Button; $def.Text = 'Về mặc định'; $def.DialogResult = 'Retry'; $def.Location = '126,180'; $def.Size = '130,34'
    $no = New-Object Windows.Forms.Button; $no.Text = 'Huỷ'; $no.DialogResult = 'Cancel'; $no.Location = '266,180'; $no.Size = '90,34'
    $f.Controls.AddRange(@($ok, $def, $no)); $f.AcceptButton = $ok; $f.CancelButton = $no
    try {
        $res = $f.ShowDialog()
        if ($res -eq 'Cancel') { return }
        $times = if ($res -eq 'Retry') { $script:DefaultSlots } else { @(0..2 | ForEach-Object { , @($boxes[$_ * 2].Value.ToString('HH:mm'), $boxes[$_ * 2 + 1].Value.ToString('HH:mm')) }) }
        Save-SlotSettings $times $ui.data
        Update-Packages; Show-Status 'Đã lưu khung giờ. Lịch tạo từ lần bấm "Tạo bài ngày mai" kế tiếp dùng giờ mới; bài đã xếp giữ nguyên giờ.'
    } finally { $f.Dispose() }
}

# Cửa sổ hẹn giờ và cửa sổ nhắc đến giờ. App chỉ chuẩn bị; người dùng tự dán và bấm Đăng.
function Select-ScheduleTime([string]$Title, $Default) {
    $d = (Get-Date).AddMinutes(10); $parsed = [datetime]::MinValue
    if ($Default -and [datetime]::TryParse([string]$Default, [ref]$parsed) -and $parsed -gt (Get-Date)) { $d = $parsed }
    $f = New-Object Windows.Forms.Form; $f.Text = $Title; $f.Size = '420,190'; $f.StartPosition = 'CenterParent'; $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
    $l = New-Object Windows.Forms.Label; $l.Text = 'Giờ đăng (giờ máy):'; $l.Location = '16,18'; $l.AutoSize = $true
    $p = New-Object Windows.Forms.DateTimePicker; $p.Format = 'Custom'; $p.CustomFormat = 'dd/MM/yyyy  HH:mm'; $p.ShowUpDown = $true; $p.Value = $d; $p.Location = '16,46'; $p.Width = 240
    $ok = New-Object Windows.Forms.Button; $ok.Text = 'Hẹn giờ'; $ok.DialogResult = 'OK'; $ok.Location = '16,96'; $ok.Size = '110,32'
    $no = New-Object Windows.Forms.Button; $no.Text = 'Huỷ'; $no.DialogResult = 'Cancel'; $no.Location = '136,96'; $no.Size = '90,32'
    $f.Controls.AddRange(@($l, $p, $ok, $no)); $f.AcceptButton = $ok; $f.CancelButton = $no
    try { if ($f.ShowDialog() -eq 'OK') { $v = $p.Value; $v.Date.AddHours($v.Hour).AddMinutes($v.Minute) } } finally { $f.Dispose() }
}

function Watch-Schedule {
    if ($ui.dueOpen -or ((Get-Date) - $ui.dueCheck).TotalSeconds -lt 10) { return }
    $ui.dueCheck = Get-Date
    $s = Step-Schedule $ui.items (Get-Date)
    if (-not $s.Due -and -not @($s.Missed).Count) { return }
    Save-Items
    if (@($s.Missed).Count) { Show-Status "Lỡ giờ (quá $script:LateMinutes phút): $(@($s.Missed | ForEach-Object Code) -join ', '). Hẹn lại hoặc đăng tay." $true }
    if ($s.Due) { $ui.dueOpen = $true; try { Show-DuePost $s.Due } finally { $ui.dueOpen = $false } }
}

function Copy-DueCaption($Item) { [Windows.Forms.Clipboard]::SetText(((Read-PostPackage $Item.Folder).Caption -replace "`r?`n", "`r`n")) }

function Show-DuePost($Item, [switch]$NoOpen) {
    $pk = Read-PostPackage $Item.Folder
    $prof = $ui.list | Where-Object { $_.Key -ceq $Item.ProfileKey } | Select-Object -First 1
    $who = if ($prof) { $prof.Display } else { $Item.ProfileKey }
    $f = New-Object Windows.Forms.Form; $f.Text = "⏰ Đến giờ đăng $($Item.Code)"; $f.Size = '720,640'; $f.MinimumSize = '600,480'; $f.StartPosition = 'CenterScreen'; $f.TopMost = $true
    if ($ui.form) { $f.Icon = $ui.form.Icon; $f.Font = $ui.form.Font }
    $rows = New-Rows @('auto', '100', 'auto', 'auto', 'auto', 'auto')
    $head = New-Label "$($Item.When) · $who · $($Item.Code) · $($pk.Images.Count) ảnh"; $rows.Controls.Add($head, 0, 0)
    $cap = New-Object Windows.Forms.TextBox; $cap.Multiline = $true; $cap.ReadOnly = $true; $cap.ScrollBars = 'Vertical'; $cap.Dock = 'Fill'; $cap.Text = $pk.Caption -replace "`r?`n", "`r`n"; $rows.Controls.Add($cap, 0, 1)
    $info = New-Label ''; $info.MaximumSize = '670,0'
    $url = New-Object Windows.Forms.TextBox; $url.Dock = 'Fill'
    $script:due = @{ Item = $Item; Form = $f; Info = $info; Url = $url }
    $b = New-Bar
    $b.Controls.AddRange(@(
        (New-DueButton 'Chép caption' { Copy-DueCaption $script:due.Item; $script:due.Info.Text = 'Đã chép caption.' }),
        (New-DueButton 'Chép ảnh' { $c = New-Object Collections.Specialized.StringCollection; $c.AddRange([string[]](Read-PostPackage $script:due.Item.Folder).Images); [Windows.Forms.Clipboard]::SetFileDropList($c); $script:due.Info.Text = 'Đã chép file ảnh. Ctrl+V vào khung bài, không nhận thì kéo thả từ thư mục.' }),
        (New-DueButton 'Mở thư mục ảnh' { Start-Process explorer.exe "`"$((Read-PostPackage $script:due.Item.Folder).ImageDir)`"" }),
        (New-DueButton 'Mở Facebook' { Open-Beside $script:due.Item.ProfileKey 'https://www.facebook.com/me' $script:due.Form })
    )); $rows.Controls.Add($b, 0, 2)
    $rows.Controls.Add((New-Label 'Đăng xong, dán link bài vào đây:'), 0, 3); $rows.Controls.Add($url, 0, 4)
    $end = New-Bar
    $end.Controls.AddRange(@(
        (New-DueButton '✔ Đã đăng' {
            $i = $script:due.Item; Set-WallPosted $i $script:due.Url.Text; Save-Items
            $log = Write-SmockLog $script:AppDir (Get-NickOf $i.ProfileKey) 'Tường cá nhân' "đăng tường $($i.Code) (SmockPoster)" 1 $i.PostUrl 'Xong' ([int]$i.LichRow)
            Show-Status "Đã đánh dấu $($i.Code). $log"; $script:due.Form.Close() }),
        (New-DueButton 'Nhắc lại sau 10 phút' { Set-ItemSchedule $script:due.Item (Get-Date).AddMinutes(11); Save-Items; $script:due.Form.Close() }),
        (New-DueButton 'Đóng' { $script:due.Form.Close() }),
        $info
    )); $rows.Controls.Add($end, 0, 5)
    $f.Controls.Add($rows)
    $f.Add_Activated({ if (-not $script:due.Url.Text) { $u = Get-ClipboardPostUrl; if ($u) { $script:due.Url.Text = $u; $script:due.Info.Text = 'Đã lấy link bài từ clipboard. Đúng thì bấm "✔ Đã đăng".' } } })
    if (-not $NoOpen) {
        [Media.SystemSounds]::Exclamation.Play()
        try { Copy-DueCaption $Item; Open-Beside $Item.ProfileKey 'https://www.facebook.com/me' $f; $info.Text = 'Đã mở Facebook và chép caption. Dán, thêm ảnh, bấm Đăng.' }
        catch { $info.Text = $_.Exception.Message }
    }
    try { $null = $f.ShowDialog() } finally { $f.Dispose() }
}
function New-DueButton([string]$Text, [scriptblock]$OnClick) {
    $b = New-Object Windows.Forms.Button; $b.Text = $Text; $b.AutoSize = $true; $b.AutoSizeMode = 'GrowAndShrink'; $b.Padding = '10,4,10,4'; $b.Tag = $OnClick
    $b.Add_Click({ try { & $this.Tag } catch { $script:due.Info.Text = $_.Exception.Message } })
    $b
}

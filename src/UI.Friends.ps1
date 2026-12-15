# Tab "Kết bạn". Logic ở Friends.ps1.
function Get-Friend { if ($ui.friendGrid.CurrentRow) { $id = $ui.friendGrid.CurrentRow.Cells['Id'].Value; $ui.friends | Where-Object { $_.Id -eq $id } | Select-Object -First 1 } }
function Need-Friend { $f = Get-Friend; if (-not $f) { throw 'Chọn một ứng viên.' }; $f }
function Update-Friends([string]$Select) {
    if (-not $Select) { $c = Get-Friend; if ($c) { $Select = $c.Id } }
    $order = @{ 'Đề xuất' = 0; 'Mới' = 1; 'Đang lọc' = 2; 'Đã gửi lời mời' = 3; 'Chỉ follow' = 4; 'Loại' = 5 }
    $ui.friendGrid.Rows.Clear()
    foreach ($f in ($ui.friends | Sort-Object @{ e = { $order[$_.Status] } }, @{ e = { [int]("0" + $_.Score) }; Descending = $true })) {
        $i = $ui.friendGrid.Rows.Add($f.Id, $f.Name, $f.Status, $f.Score, $f.Reason, $f.Note, $f.Source, $f.Url)
        if ($f.Id -eq $Select) { $ui.friendGrid.CurrentCell = $ui.friendGrid.Rows[$i].Cells['Name'] }
    }
    Update-FriendInfo
}
function Update-FriendInfo {
    if (-not $ui.friendInfo) { return }
    if (-not $ui.selectedKey) { $ui.friendInfo.Text = 'Chọn hồ sơ bên trái để kết bạn.'; return }
    $s = Get-FriendState $ui.friends $ui.selectedKey $ui.data
    $p = $ui.list | Where-Object { $_.Key -ceq $ui.selectedKey } | Select-Object -First 1
    $ui.friendInfo.Text = "$($p.Display): đã gửi $($s.Sent)/$($script:FriendDailyCap) hôm nay. " + $(if ($s.CanSend) { 'Sẵn sàng.' } else { $s.Reason })
}
function Save-FriendState { Save-Friends $ui.friends $ui.data; Update-Friends }
function Complete-Friend([string]$As) {
    $p = Need-Profile; $f = Need-Friend
    Set-FriendSent $ui.friends $f $p.Key $ui.data $As; Save-FriendState
    $log = Write-SmockLog $script:AppDir (Get-NickOf $p.Key) $f.Url "$($As.ToLower()): $($f.Name) (SmockPoster)" 1 '' 'Xong' 0 'Kết bạn'
    Show-Status "Đã ghi. $log"
}

function New-FriendTab {
    $tab = New-Object Windows.Forms.TabPage; $tab.Text = 'Kết bạn'
    $rows = New-Rows @('auto', 'auto', '100', 'auto')
    $top = New-Bar
    $top.Controls.AddRange(@(
        (New-Button 'Dán ứng viên' { $new = @(ConvertFrom-FriendText ([Windows.Forms.Clipboard]::GetText())); if (-not $new.Count) { throw 'Clipboard không có link trang cá nhân. Mỗi dòng: Tên | ghi chú | link.' }
            $n = $ui.friends.Count; $ui.friends = @(Add-Candidates $ui.friends $new); Save-FriendState; Show-Status "Thêm $($ui.friends.Count - $n) ứng viên (bỏ trùng)." }),
        (New-Button 'Lấy từ sheet Add Friend' { $n = $ui.friends.Count; $ui.friends = @(Add-Candidates $ui.friends @(Get-SheetCandidates $script:SheetId)); Save-FriendState; Show-Status "Thêm $($ui.friends.Count - $n) ứng viên từ sheet." }),
        (New-Button 'Gửi Copilot lọc' {
            if (Test-CopilotBusy) { throw 'Copilot đang chạy, chờ xong đã.' }
            $id = New-FriendJob $ui.friends $ui.paths.Copilot; Save-FriendState
            Start-CopilotRun "Copilot lọc ứng viên ($id)" '' }),
        (New-Button 'Nhận kết quả lọc' { & git -C $ui.paths.Copilot pull --rebase --autostash -q 2>$null; $n = Receive-FriendResults $ui.friends $ui.paths.Copilot; Save-FriendState; Show-Status "Nhận kết quả $n ứng viên." })
    ))
    $rows.Controls.Add($top, 0, 0)
    $ui.friendInfo = New-Label ''; $ui.friendInfo.MaximumSize = '600,0'; $rows.Controls.Add($ui.friendInfo, 0, 1)
    $g = New-Object Windows.Forms.DataGridView; $ui.friendGrid = $g
    $g.Dock = 'Fill'; $g.ReadOnly = $true; $g.AllowUserToAddRows = $false; $g.RowHeadersVisible = $false; $g.SelectionMode = 'FullRowSelect'; $g.MultiSelect = $false; $g.BackgroundColor = [Drawing.Color]::White; $g.ColumnHeadersHeightSizeMode = 'AutoSize'
    foreach ($c in @(@('Id', 'Id', 10), @('Name', 'Tên', 150), @('Status', 'Trạng thái', 110), @('Score', 'Điểm', 55), @('Reason', 'Lý do (Copilot)', 220), @('Note', 'Ghi chú', 180), @('Source', 'Nguồn', 130), @('Url', 'Link', 250))) { $i = $g.Columns.Add($c[0], $c[1]); $g.Columns[$i].Width = $c[2] }
    $g.Columns['Id'].Visible = $false
    $rows.Controls.Add($g, 0, 2)
    $bot = New-Bar
    $bot.Controls.AddRange(@(
        (New-Button '1. Mở trang người này' { $p = Need-Profile; $f = Need-Friend; $s = Get-FriendState $ui.friends $p.Key $ui.data; if (-not $s.CanSend) { throw $s.Reason }
            Open-Beside $p.Key $f.Url; Show-Status "Tự bấm Add friend (hoặc Follow) trên Facebook, rồi bấm 2." }),
        (New-Button '2. Đã gửi lời mời' { Complete-Friend 'Đã gửi lời mời' }),
        (New-Button '2. Chỉ follow được' { Complete-Friend 'Chỉ follow' }),
        (New-Button 'Giữ (đề xuất)' { $f = Need-Friend; if ($f.SentAt) { throw 'Đã gửi rồi.' }; $f.Status = 'Đề xuất'; Save-FriendState }),
        (New-Button 'Loại' { $f = Need-Friend; if ($f.SentAt) { throw 'Đã gửi rồi.' }; $f.Status = 'Loại'; Save-FriendState }),
        (New-Button 'Facebook chặn kết bạn' { $p = Need-Profile
            if ([Windows.Forms.MessageBox]::Show("Khoá kết bạn của $($p.Display) đến hết hôm nay?", 'Facebook chặn', 'YesNo', 'Warning') -ne 'Yes') { return }
            Set-ShareBlocked "friend:$($p.Key)" $ui.data; Update-FriendInfo
            $log = Write-SmockLog $script:AppDir (Get-NickOf $p.Key) 'Kết bạn' 'Facebook chặn/cảnh báo kết bạn (SmockPoster) - khoá đến hết ngày' 0 '' 'Không làm được' 0 'Kết bạn'
            Show-Status "Đã khoá. $log" $true })
    ))
    $rows.Controls.Add($bot, 0, 3); $tab.Controls.Add($rows)
    $tab.Add_SizeChanged({ $ui.friendInfo.MaximumSize = New-Object Drawing.Size(([Math]::Max(200, $this.ClientSize.Width - 16)), 0) })
    $tab
}

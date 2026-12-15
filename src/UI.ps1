# Giao diện WinForms. Không chứa quy tắc nghiệp vụ: gọi Profiles.ps1 và Tasks.ps1.
Add-Type -AssemblyName System.Windows.Forms, System.Drawing, Microsoft.VisualBasic
$script:SheetId = '1k7Jl7EzZPI7O0t8Mjfkko4gu_7aWymzfNdjFMXVrnu0'

function New-Button([string]$Text, [scriptblock]$OnClick) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $Text; $b.AutoSize = $true; $b.AutoSizeMode = 'GrowAndShrink'
    $b.Padding = '10,4,10,4'; $b.Margin = '3,3,3,3'
    $b.Tag = $OnClick
    # không dùng GetNewClosure: closure không thấy hàm của script
    $b.Add_Click({ try { Set-BusyLabel $this.Text; & $this.Tag } catch { Show-Status $_.Exception.Message $true } })
    $b
}
function New-Bar { $p = New-Object Windows.Forms.FlowLayoutPanel; $p.Dock = 'Fill'; $p.AutoSize = $true; $p.WrapContents = $true; $p.Margin = '0,0,0,0'; $p }
function New-Label([string]$Text) { $l = New-Object Windows.Forms.Label; $l.Text = $Text; $l.AutoSize = $true; $l.Margin = '3,6,3,3'; $l }
function New-Rows([string[]]$Styles) {
    $t = New-Object Windows.Forms.TableLayoutPanel; $t.Dock = 'Fill'; $t.ColumnCount = 1; $t.RowCount = $Styles.Count
    $null = $t.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent', 100)))
    foreach ($s in $Styles) {
        $rs = if ($s -eq 'auto') { New-Object Windows.Forms.RowStyle('AutoSize') } else { New-Object Windows.Forms.RowStyle('Percent', [single]$s) }
        $null = $t.RowStyles.Add($rs)
    }
    $t
}

function Show-Status([string]$Text, [bool]$IsError = $false) {
    $ui.status.Text = $Text
    $ui.status.ForeColor = if ($IsError) { [Drawing.Color]::Firebrick } else { [Drawing.Color]::DarkGreen }
}
function Get-SelectedProfile { if ($ui.profiles.SelectedIndex -ge 0) { $ui.list[$ui.profiles.SelectedIndex] } }
function Need-Profile { $p = Get-SelectedProfile; if (-not $p) { throw 'Chọn một hồ sơ ở danh sách bên trái.' }; $p }
function Get-SelectedItem {
    if ($ui.queue.SelectedRows.Count) { $id = $ui.queue.SelectedRows[0].Cells['Id'].Value; $ui.items | Where-Object { $_.Id -eq $id } | Select-Object -First 1 }
}
function Need-Item {
    $i = Get-SelectedItem; if (-not $i) { throw 'Chọn một bài ở tab Luồng bài đăng.' }
    $i
}
function Get-NickOf($Key) { $p = $ui.list | Where-Object { $_.Key -ceq $Key } | Select-Object -First 1; if ($p -and $p.Name -match '^(SM\d\d)') { $Matches[1].ToUpper() } else { '' } }

function Update-Profiles {
    $keep = $ui.selectedKey
    $ui.list = @(Get-ChromeProfiles $ui.userData $ui.data)
    $ui.loading = $true
    $ui.profiles.Items.Clear()
    foreach ($p in $ui.list) { $null = $ui.profiles.Items.Add($p.Display) }
    $idx = -1; for ($i = 0; $i -lt $ui.list.Count; $i++) { if ($ui.list[$i].Key -ceq $keep) { $idx = $i } }
    $ui.loading = $false
    $ui.profiles.SelectedIndex = $idx
    if ($idx -lt 0) { $ui.selectedKey = $null }
    $max = ($ui.list | ForEach-Object { [Windows.Forms.TextRenderer]::MeasureText($_.Display, $ui.profiles.Font).Width } | Measure-Object -Maximum).Maximum
    $ui.profiles.HorizontalExtent = [int]$max + 12
    Update-Queue; Update-Groups; if ($ui.kitGrid) { Update-Kits }; if ($ui.friendGrid) { Update-Friends }
}
function Update-Queue {
    $sel = Get-SelectedItem
    $ui.queue.Rows.Clear()
    foreach ($i in ($ui.items | Sort-Object When)) {
        $p = $ui.list | Where-Object { $_.Key -ceq $i.ProfileKey } | Select-Object -First 1
        $name = if ($p) { $p.Display } else { "(hồ sơ không hợp lệ: $($i.ProfileKey))" }
        $when = if ($i.Armed) { "⏰ $($i.When)" } elseif ($i.Missed -and $i.Status -eq 'Chờ đăng') { "LỠ $($i.When)" } else { $i.When }
        $r = $ui.queue.Rows.Add($i.Id, $when, $name, $i.Code, $i.Status, $i.PostUrl)
        if ($sel -and $i.Id -eq $sel.Id) { $ui.queue.ClearSelection(); $ui.queue.Rows[$r].Selected = $true }
    }
    if (-not $sel -and $ui.selectedKey) { Select-ProfileRow } else { Update-Post }
}
function Select-ProfileRow {
    $it = Get-ProfileItem $ui.items $ui.selectedKey
    $ui.queue.ClearSelection()
    if ($it) { foreach ($row in $ui.queue.Rows) { if ($row.Cells['Id'].Value -eq $it.Id) { $row.Selected = $true; $ui.queue.CurrentCell = $row.Cells['When'] } } }
    Update-Post
}
function Update-Post {
    $i = Get-SelectedItem
    $ui.caption.Text = ''; $ui.images.Items.Clear(); $ui.url.Text = ''; $ui.postInfo.Text = 'Chưa chọn bài.'
    if (-not $i) {
        $p = $ui.list | Where-Object { $_.Key -ceq $ui.selectedKey } | Select-Object -First 1
        if ($p) { $ui.postInfo.Text = "$($p.Display) chưa có bài trong luồng. Duyệt bài của hồ sơ này ở tab Kho bài viết." }
        Update-Groups; return }
    $who = $ui.list | Where-Object { $_.Key -ceq $i.ProfileKey } | Select-Object -First 1
    $ui.url.Text = $i.PostUrl
    try {
        $pk = Read-PostPackage $i.Folder
        $ui.caption.Text = $pk.Caption -replace "`r?`n", "`r`n"
        foreach ($f in $pk.Images) { $null = $ui.images.Items.Add((Split-Path $f -Leaf)) }
        $warn = if ($pk.IsRemake) { '' } else { '  ⚠ Chưa phải bản remake (thiếu caption-remake.txt hoặc thư mục remake).' }
        $ui.postInfo.Text = "$($who.Display) · $($i.Code) · $($i.When): $($pk.Images.Count) ảnh, trạng thái '$($i.Status)'.$warn"
    } catch { $ui.postInfo.Text = $_.Exception.Message }
    Update-Groups
}
function Update-Groups {
    if (-not $ui.groups) { return }
    $i = Get-SelectedItem
    $key = if ($i) { $i.ProfileKey } else { $ui.selectedKey }
    $keepUrl = if ($ui.groups.SelectedIndex -ge 0) { $ui.groupList[$ui.groups.SelectedIndex].Url }
    $ui.groups.Items.Clear()
    $ui.groupList = if ($key) { @(Get-Groups $key $ui.data) } else { @() }
    foreach ($g in $ui.groupList) { $mark = if ($i -and @($i.Shared) -contains $g.Url) { '✔ ' } else { '     ' }; $null = $ui.groups.Items.Add($mark + $g.Name) }
    for ($n = 0; $n -lt $ui.groupList.Count; $n++) { if ($ui.groupList[$n].Url -eq $keepUrl) { $ui.groups.SelectedIndex = $n } }
    Update-ShareInfo
}
function Update-ShareInfo {
    $i = Get-SelectedItem
    if (-not $i) { $ui.shareInfo.Text = 'Chọn bài ở tab Luồng bài đăng để chia sẻ.'; return }
    $s = Get-ShareState $i (Get-Date) $ui.data
    $tail = if ($s.CanShare) { "Sẵn sàng, đợt $($s.Phase)." } else { $s.Reason }
    $ui.shareInfo.Text = "$($i.Code): đã chia sẻ $($s.Done)/10. $tail"
}
function Save-Items { Save-Queue $ui.items $ui.data; Update-Queue }

function Start-SmockUI([string]$UserDataDir, [string]$DataDir, [string]$Screenshot) {
    [Windows.Forms.Application]::EnableVisualStyles()
    $script:ui = @{ userData = $UserDataDir; data = $DataDir; list = @(); items = @(Get-Queue $DataDir); groupList = @(); selectedKey = $null; loading = $false
        paths = (Get-ProjectPaths $script:AppDir); kits = @(Get-Kits $DataDir); packList = @(); works = @(); workQueue = @(); swapReq = @(); done = @{}; thumbSel = $null; n8nCheck = [datetime]::MinValue; swapCheck = [datetime]::MinValue; dueCheck = [datetime]::MinValue; dueOpen = $false; autoCheck = [datetime]::MinValue; rollCheck = [datetime]::MinValue; effectTimer = $null; capCheck = [datetime]::MinValue; approveBtn = $null; copRerun = 0; autoCap = @(); slotWant = 0; slotButtons = @(); gen = $null; requesting = $false; loadPane = $null; mini = $null; miniText = $null; form = $null; friends = @(Get-Friends $DataDir) }

    $form = New-Object Windows.Forms.Form
    $ui.form = $form
    $form.Text = 'SmockPoster – quản trị luồng bài đăng'
    $form.Font = New-Object Drawing.Font('Segoe UI', 9.5)
    $form.AutoScaleMode = 'Dpi'; $form.StartPosition = 'CenterScreen'
    $form.Size = '1280,800'; $form.MinimumSize = '900,620'

    $root = New-Rows @('100', 'auto')
    $split = New-Object Windows.Forms.SplitContainer; $split.Dock = 'Fill'; $split.FixedPanel = 'Panel1'

    # --- trái: hồ sơ ---
    $left = New-Rows @('auto', '100', 'auto')
    $left.Controls.Add((New-Label 'Hồ sơ Chrome / Edge'), 0, 0)
    $ui.profiles = New-Object Windows.Forms.ListBox; $ui.profiles.Dock = 'Fill'; $ui.profiles.IntegralHeight = $false; $ui.profiles.HorizontalScrollbar = $true
    $ui.profiles.Add_SelectedIndexChanged({ if (-not $ui.loading) { $p = Get-SelectedProfile; if ($p) { $ui.selectedKey = $p.Key; Select-ProfileRow; Update-FriendInfo } } })
    $left.Controls.Add($ui.profiles, 0, 1)
    $bar = New-Bar
    $bar.Controls.AddRange(@(
        (New-Button 'Quét hồ sơ' { Update-Profiles; Show-Status "Đã quét: $($ui.list.Count) hồ sơ hợp lệ." }),
        (New-Button 'Đổi tên' {
            $p = Need-Profile
            $n = [Microsoft.VisualBasic.Interaction]::InputBox("Tên hiển thị cho $($p.Key) (để trống = dùng tên Chrome '$($p.ChromeName)'):", 'Đổi tên', $p.Name)
            if ($n -eq '' -and [Windows.Forms.MessageBox]::Show('Bỏ tên tuỳ chỉnh, dùng lại tên Chrome?', 'Đổi tên', 'YesNo') -ne 'Yes') { return }
            if ((Test-DieName @($n)) -and [Windows.Forms.MessageBox]::Show("Tên chứa 'die' sẽ làm hồ sơ bị loại khỏi danh sách (muốn lấy lại phải sửa profiles.json). Tiếp tục?", 'Cảnh báo', 'YesNo', 'Warning') -ne 'Yes') { return }
            Set-CustomName $p.Key $n $ui.data; Update-Profiles; Show-Status 'Đã lưu tên.' }),
        (New-Button 'Chọn ngẫu nhiên' { if (-not $ui.list.Count) { throw 'Không có hồ sơ hợp lệ.' }; $ui.profiles.SelectedIndex = Get-Random -Maximum $ui.list.Count }),
        (New-Button 'Loại trừ hồ sơ…' {
            $all = @(Get-ChromeProfiles $ui.userData $ui.data -IncludeExcluded)
            $f = New-Object Windows.Forms.Form; $f.Text = 'Đánh dấu hồ sơ KHÔNG dùng'; $f.Size = '440,520'; $f.StartPosition = 'CenterParent'; $f.Font = $ui.form.Font; $f.Icon = $ui.form.Icon
            $cl = New-Object Windows.Forms.CheckedListBox; $cl.Dock = 'Fill'; $cl.CheckOnClick = $true; $cl.IntegralHeight = $false; $cl.HorizontalScrollbar = $true
            foreach ($p in $all) { $null = $cl.Items.Add($p.Display, [bool]$p.Excluded) }
            $note = New-Object Windows.Forms.Label; $note.Dock = 'Top'; $note.Height = 44; $note.Padding = '6,6,6,0'; $note.Text = 'Tick = loại trừ. Bỏ tick = dùng lại. Dữ liệu trình duyệt không bị đụng tới.'
            $ok = New-Object Windows.Forms.Button; $ok.Text = 'Lưu'; $ok.Dock = 'Bottom'; $ok.Height = 40; $ok.DialogResult = 'OK'
            $f.Controls.Add($cl); $f.Controls.Add($note); $f.Controls.Add($ok); $f.AcceptButton = $ok
            if ($f.ShowDialog() -eq 'OK') {
                $shown = @($all.Key); $keys = @(Get-ExcludedKeys $ui.data | Where-Object { $shown -cnotcontains $_ })   # giữ mục đang không hiện (vd hồ sơ tạm mất)
                foreach ($i in $cl.CheckedIndices) { $keys += $all[$i].Key }
                Set-ExcludedKeys $keys $ui.data; Update-Profiles; Show-Status "Đang dùng $($ui.list.Count) hồ sơ, loại trừ $(@($cl.CheckedIndices).Count)." }
            $f.Dispose() }),
        (New-Button 'Mở Facebook' { $p = Need-Profile; Open-Beside $p.Key 'https://www.facebook.com/me'; Show-Status "Đã mở Facebook bằng $($p.Display)." })
    ))
    $snap = New-Object Windows.Forms.CheckBox; $snap.Text = 'Chia đôi màn hình'; $snap.AutoSize = $true; $snap.Margin = '6,8,3,3'; $snap.Checked = Get-SnapEnabled $ui.data
    $snap.Add_CheckedChanged({ Set-SnapEnabled $this.Checked $ui.data })
    $bar.Controls.Add($snap)
    $left.Controls.Add($bar, 0, 2)
    $split.Panel1.Controls.Add($left)

    $tabs = New-Object Windows.Forms.TabControl; $tabs.Dock = 'Fill'; $tabs.Padding = '12,5'

    # --- tab 1: hàng đợi ---
    $t1 = New-Object Windows.Forms.TabPage; $t1.Text = 'Luồng bài đăng'
    $r1 = New-Rows @('auto', '100')
    $b1 = New-Bar
    $b1.Controls.AddRange(@(
        (New-Button 'Thêm gói bài…' {
            $p = Need-Profile
            $d = New-Object Windows.Forms.FolderBrowserDialog; $d.Description = "Chọn thư mục gói bài (có caption.txt + ảnh) cho $($p.Display)"
            $def = $ui.paths.Packs; if (Test-Path $def) { $d.SelectedPath = $def }
            if ($d.ShowDialog() -ne 'OK') { return }
            $ui.items = @($ui.items) + (New-QueueItem $p.Key $d.SelectedPath); Save-Items; Show-Status 'Đã thêm bài vào luồng.' }),
        (New-Button '⏰ Hẹn giờ' { $i = Need-Item; $t = Select-ScheduleTime "Hẹn giờ đăng $($i.Code)" $i.When; if ($t) { Set-ItemSchedule $i $t; Save-Items; Show-Status "Đã hẹn $($i.Code) lúc $($i.When). Giữ app mở." } }),
        (New-Button 'Bỏ hẹn' { $i = Need-Item; Clear-ItemSchedule $i; Save-Items }),
        (New-Button 'Xoá bài' { $i = Need-Item; if ([Windows.Forms.MessageBox]::Show("Xoá $($i.Code) khỏi luồng? (không xoá file)", 'Xoá', 'YesNo') -eq 'Yes') { $ui.items = @($ui.items | Where-Object { $_.Id -ne $i.Id }); Save-Items } })
    ))
    $r1.Controls.Add($b1, 0, 0)
    $g = New-Object Windows.Forms.DataGridView; $ui.queue = $g
    $g.Dock = 'Fill'; $g.ReadOnly = $true; $g.AllowUserToAddRows = $false; $g.AllowUserToDeleteRows = $false
    $g.SelectionMode = 'FullRowSelect'; $g.MultiSelect = $false; $g.RowHeadersVisible = $false; $g.AutoSizeColumnsMode = 'Fill'; $g.BackgroundColor = [Drawing.Color]::White
    $g.ColumnHeadersHeightSizeMode = 'AutoSize'
    foreach ($c in @(@('Id', 'Id', 1), @('When', 'Giờ đăng (⏰ = đã hẹn)', 22), @('Profile', 'Hồ sơ', 22), @('Code', 'Gói bài', 14), @('Status', 'Trạng thái', 20), @('Url', 'Link bài', 22))) {
        $n = $g.Columns.Add($c[0], $c[1]); $g.Columns[$n].FillWeight = $c[2]; $g.Columns[$n].MinimumWidth = 60 }
    $g.Columns['Id'].Visible = $false
    $g.Add_SelectionChanged({ Update-Post })
    $r1.Controls.Add($g, 0, 1); $t1.Controls.Add($r1)

    # --- tab 2: đăng tường ---
    $t2 = New-Object Windows.Forms.TabPage; $t2.Text = 'Đăng tường'
    $r2 = New-Rows @('auto', '70', '30', 'auto', 'auto', 'auto')
    $ui.postInfo = New-Label 'Chưa chọn bài.'; $ui.postInfo.Dock = 'Fill'
    $r2.Controls.Add($ui.postInfo, 0, 0)
    $ui.caption = New-Object Windows.Forms.TextBox; $ui.caption.Multiline = $true; $ui.caption.ScrollBars = 'Vertical'; $ui.caption.Dock = 'Fill'; $ui.caption.ReadOnly = $true; $ui.caption.BackColor = [Drawing.Color]::White
    $r2.Controls.Add($ui.caption, 0, 1)
    $ui.images = New-Object Windows.Forms.ListBox; $ui.images.Dock = 'Fill'; $ui.images.IntegralHeight = $false; $ui.images.MultiColumn = $true; $ui.images.ColumnWidth = 160
    $r2.Controls.Add($ui.images, 0, 2)
    $b2 = New-Bar
    $b2.Controls.AddRange(@(
        (New-Button '1. Mở trang cá nhân' { $i = Need-Item; Open-Beside $i.ProfileKey 'https://www.facebook.com/me'; Show-Status 'Mở khung đăng bài trên Facebook rồi quay lại bấm 2 và 3.' }),
        (New-Button '2. Chép caption' { $i = Need-Item; [Windows.Forms.Clipboard]::SetText(((Read-PostPackage $i.Folder).Caption -replace "`r?`n", "`r`n")); Show-Status 'Đã chép caption. Dán vào khung bài (Ctrl+V).' }),
        (New-Button '3. Chép ảnh' { $i = Need-Item; $pk = Read-PostPackage $i.Folder; if (-not $pk.Images.Count) { throw 'Gói không có ảnh.' }
            $c = New-Object Collections.Specialized.StringCollection; $c.AddRange([string[]]$pk.Images); [Windows.Forms.Clipboard]::SetFileDropList($c)
            Show-Status "Đã chép $($pk.Images.Count) file ảnh. Ctrl+V vào khung bài; nếu không nhận thì bấm 'Mở thư mục ảnh' rồi kéo thả." }),
        (New-Button 'Mở thư mục ảnh' { $i = Need-Item; Start-Process explorer.exe "`"$((Read-PostPackage $i.Folder).ImageDir)`"" })
    ))
    $r2.Controls.Add($b2, 0, 3)
    $u = New-Object Windows.Forms.TableLayoutPanel; $u.Dock = 'Fill'; $u.AutoSize = $true; $u.ColumnCount = 2; $u.Margin = '0,0,0,0'
    $null = $u.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('AutoSize'))); $null = $u.ColumnStyles.Add((New-Object Windows.Forms.ColumnStyle('Percent', 100)))
    $u.Controls.Add((New-Label 'Link bài đã đăng:'), 0, 0)
    $ui.url = New-Object Windows.Forms.TextBox; $ui.url.Dock = 'Fill'; $u.Controls.Add($ui.url, 1, 0)
    $r2.Controls.Add($u, 0, 4)
    $b2b = New-Bar
    $b2b.Controls.Add((New-Button '4. Đánh dấu đã đăng tường' {
        $i = Need-Item; if ($i.PostUrl) { throw 'Bài này đã được đánh dấu đăng.' }
        Set-WallPosted $i $ui.url.Text; Save-Items
        $log = Write-SmockLog $script:AppDir (Get-NickOf $i.ProfileKey) 'Tường cá nhân' "đăng tường $($i.Code) (SmockPoster)" 1 $i.PostUrl 'Xong' ([int]$i.LichRow)
        Show-Status "Đã đánh dấu. $log" }))
    $r2.Controls.Add($b2b, 0, 5); $t2.Controls.Add($r2)

    # --- tab 3: up chéo ---
    $t3 = New-Object Windows.Forms.TabPage; $t3.Text = 'Up chéo group'
    $r3 = New-Rows @('auto', 'auto', '100', 'auto')
    $ui.shareInfo = New-Label ''; $ui.shareInfo.MaximumSize = '640,0'; $r3.Controls.Add($ui.shareInfo, 0, 0)
    $b3 = New-Bar
    $b3.Controls.AddRange(@(
        (New-Button 'Lấy group từ sheet' { $p = Need-Profile; if ($p.Name -notmatch '^(SM\d\d)') { throw "Đổi tên hiển thị hồ sơ bắt đầu bằng SMxx trước." }
            $list = @(Get-SheetGroups $Matches[1].ToUpper() $script:SheetId); if (-not $list.Count) { throw 'Sheet không có group nào "đã join" cho nick này.' }
            Save-Groups $p.Key $list $ui.data; Update-Groups; Show-Status "Đã lấy $($list.Count) group cho $($p.Display)." }),
        (New-Button 'Dán danh sách group' { $p = Need-Profile; $new = @(ConvertFrom-GroupText ([Windows.Forms.Clipboard]::GetText())); if (-not $new.Count) { throw 'Clipboard không có link facebook.com/groups/… (mỗi dòng: Tên | link).' }
            $all = @(Get-Groups $p.Key $ui.data); $all += @($new | Where-Object { $n = $_; -not ($all | Where-Object { $_.Url -eq $n.Url }) }); Save-Groups $p.Key $all $ui.data; Update-Groups; Show-Status "Hồ sơ có $($all.Count) group." }),
        (New-Button 'Bỏ group' { $p = Need-Profile; $n = $ui.groups.SelectedIndex; if ($n -lt 0) { throw 'Chọn group cần bỏ.' }; $url = $ui.groupList[$n].Url
            Save-Groups $p.Key @($ui.groupList | Where-Object { $_.Url -ne $url }) $ui.data; Update-Groups })
    ))
    $r3.Controls.Add($b3, 0, 1)
    $ui.groups = New-Object Windows.Forms.ListBox; $ui.groups.Dock = 'Fill'; $ui.groups.IntegralHeight = $false; $r3.Controls.Add($ui.groups, 0, 2)
    $b4 = New-Bar
    $b4.Controls.AddRange(@(
        (New-Button '1. Mở bài + chép tên group' { $i = Need-Item; $s = Get-ShareState $i (Get-Date) $ui.data; if (-not $s.CanShare) { throw $s.Reason }
            if ($ui.groups.SelectedIndex -lt 0) { for ($n = 0; $n -lt $ui.groupList.Count; $n++) { if (@($i.Shared) -notcontains $ui.groupList[$n].Url) { $ui.groups.SelectedIndex = $n; break } } }
            if ($ui.groups.SelectedIndex -lt 0) { throw 'Không còn group nào chưa chia sẻ.' }
            $gr = $ui.groupList[$ui.groups.SelectedIndex]; [Windows.Forms.Clipboard]::SetText($gr.Name); Open-Beside $i.ProfileKey $i.PostUrl
            Show-Status "Trên Facebook: Chia sẻ → Nhóm → dán tên '$($gr.Name)' → Đăng. Xong quay lại bấm 2." }),
        (New-Button '2. Đã chia sẻ group này' { $i = Need-Item; $n = $ui.groups.SelectedIndex; if ($n -lt 0) { throw 'Chọn group vừa chia sẻ.' }
            $gr = $ui.groupList[$n]; Add-SharedGroup $i $gr.Url (Get-Date) $ui.data
            $ui.groups.SelectedIndex = -1; Save-Items
            $log = Write-SmockLog $script:AppDir (Get-NickOf $i.ProfileKey) "Group $($gr.Name)" "chia sẻ $($i.Code) (SmockPoster)" 1
            Show-Status "Đã ghi. $log" }),
        (New-Button 'Facebook chặn / cảnh báo' { $i = Need-Item
            if ([Windows.Forms.MessageBox]::Show('Khoá chia sẻ của hồ sơ này đến hết hôm nay?', 'Facebook chặn', 'YesNo', 'Warning') -ne 'Yes') { return }
            Set-ShareBlocked $i.ProfileKey $ui.data; Update-ShareInfo
            $log = Write-SmockLog $script:AppDir (Get-NickOf $i.ProfileKey) 'Group' "Facebook chặn/cảnh báo khi chia sẻ $($i.Code) (SmockPoster) - khoá đến hết ngày" 0 '' 'Không làm được'
            Show-Status "Đã khoá hồ sơ hôm nay. $log" $true })
    ))
    $r3.Controls.Add($b4, 0, 3); $t3.Controls.Add($r3)
    $t3.Add_SizeChanged({ $ui.shareInfo.MaximumSize = New-Object Drawing.Size(([Math]::Max(200, $this.ClientSize.Width - 16)), 0) })

    $tabs.TabPages.AddRange(@((New-ContentTab), $t1, $t2, $t3, (New-FriendTab), (New-KitTab))); $split.Panel2.Controls.Add($tabs)
    $root.Controls.Add($split, 0, 0)
    $ui.status = New-Object Windows.Forms.Label; $ui.status.Dock = 'Fill'; $ui.status.AutoSize = $true; $ui.status.Padding = '6,6,6,8'
    $foot = New-Object Windows.Forms.FlowLayoutPanel; $foot.Dock = 'Fill'; $foot.AutoSize = $true; $foot.WrapContents = $false; $foot.Margin = '0,0,0,0'
    $ui.mini = New-MiniBird; $ui.miniText = New-Label ''; $ui.miniText.Margin = '3,12,12,3'; $ui.miniText.Visible = $false; $ui.miniText.ForeColor = [Drawing.Color]::FromArgb(190, 32, 46)
    $ui.status.Dock = 'None'; $ui.status.Margin = '0,6,0,0'
    $foot.Controls.AddRange(@($ui.mini, $ui.miniText, $ui.status))
    $root.Controls.Add($foot, 0, 1)
    $form.Controls.Add($root)
    $form.Add_Activated({ if ($ui.url -and $ui.queue.SelectedRows.Count -and -not $ui.url.Text) { $u = Get-ClipboardPostUrl; if ($u) { $ui.url.Text = $u; Show-Status 'Đã lấy link bài từ clipboard ở tab Đăng tường. Đúng thì bấm "4. Đánh dấu đã đăng tường".' } } })
    $form.Add_SizeChanged({ $ui.status.MaximumSize = New-Object Drawing.Size($this.ClientSize.Width, 0) })

    $timer = New-Object Windows.Forms.Timer; $timer.Interval = 1000; $timer.Add_Tick({ Update-ShareInfo; Update-FriendInfo; try { if (-not $ui.requesting) { Watch-Work; Watch-SwapRequests; Watch-Swaps; Watch-Generate; Watch-Rollover; Watch-Schedule }; Update-Loading; Update-MiniBird } catch { Show-Status $_.Exception.Message $true } }); $timer.Start()
    $ready = {
        $split.Panel1MinSize = 180; $split.Panel2MinSize = 560; $split.SplitterDistance = 230
        $ui.contentSplit.SplitterDistance = [int][Math]::Min(620, $ui.contentSplit.Width * 0.5)
        $ui.status.MaximumSize = New-Object Drawing.Size($form.ClientSize.Width, 0)
        try { Set-SplashText 'Đang quét hồ sơ…'; Update-Profiles; Update-Packages; Update-Kits; Update-Friends; Show-Status "Đã quét: $($ui.list.Count) hồ sơ hợp lệ."
            if (-not $Screenshot) { Set-SplashText 'Đang đồng bộ lịch đăng…'; Sync-All } } catch { Show-Status $_.Exception.Message $true }
        if (-not $Screenshot) { Stop-Splash; $form.Activate() }
    }
    Set-Branding $form $script:AppDir
    $form.Add_Shown($ready)

    if ($Screenshot) {   # chỉ dùng để kiểm tra bố cục: chụp 3 tab ở cỡ nhỏ và lớn rồi thoát
        $form.StartPosition = 'Manual'; $form.Location = '0,0'; $form.Show(); [Windows.Forms.Application]::DoEvents()
        foreach ($size in '900,620', '1500,900') {
            $form.Size = $size
            for ($n = 0; $n -lt 6; $n++) {
                $tabs.SelectedIndex = $n; [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 300; [Windows.Forms.Application]::DoEvents()
                $bmp = New-Object Drawing.Bitmap($form.Width, $form.Height)
                $form.DrawToBitmap($bmp, (New-Object Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
                $bmp.Save(("$Screenshot-{0}-tab{1}.png" -f ($size -split ',')[0], ($n + 1))); $bmp.Dispose()
            }
        }
        # bấm thử vài nút an toàn để chắc trình xử lý chạy được
        function Find-Buttons($c) { foreach ($x in $c.Controls) { if ($x -is [Windows.Forms.Button]) { $x }; Find-Buttons $x } }
        $tabs.SelectedIndex = 0
        foreach ($name in 'Quét hồ sơ', 'Chọn ngẫu nhiên', '2. Chép caption', '1. Mở bài + chép tên group', '2. Đã chia sẻ group này') {
            $btn = Find-Buttons $form | Where-Object Text -eq $name | Select-Object -First 1
            for ($n = 0; $n -lt 6; $n++) { $tabs.SelectedIndex = $n; [Windows.Forms.Application]::DoEvents(); if ($btn.CanSelect) { break } }
            $ui.status.Text = ''; $btn.PerformClick(); [Windows.Forms.Application]::DoEvents()
            Write-Output "$name => $($ui.status.Text)"
        }
        $timer.Stop(); $form.Close(); return
    }
    $null = Start-BusyWatch $form $script:AppDir
    try { [Windows.Forms.Application]::Run($form) } finally { Stop-BusyWatch }
}

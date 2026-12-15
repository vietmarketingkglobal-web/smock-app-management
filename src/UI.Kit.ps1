# Tab "Chuẩn hoá profile": nhiều hồ sơ cùng lúc. Logic ở ProfileKit.ps1.
function Get-KitRow { if ($ui.kitGrid.CurrentRow) { $k = $ui.kitGrid.CurrentRow.Cells['Key'].Value; $ui.kits | Where-Object { $_.Key -ceq $k } | Select-Object -First 1 } }
function Need-Kit { $k = Get-KitRow; if (-not $k) { throw 'Thêm hồ sơ vào bảng chuẩn hoá và chọn một dòng.' }; $k }
function Update-Kits([string]$Select) {
    if (-not $Select) { $c = Get-KitRow; if ($c) { $Select = $c.Key } }
    $ui.loading = $true; $ui.kitGrid.Rows.Clear()
    foreach ($k in $ui.kits) {
        $p = $ui.list | Where-Object { $_.Key -ceq $k.Key } | Select-Object -First 1
        $name = if ($p) { $p.Display } else { "(không hợp lệ) $($k.Key)" }
        $next = Get-NextKitStep $k
        $prog = "$(@($k.Done).Count)/$($script:KitSteps.Count)" + $(if ($next) { " → $($next.Name)" } else { ' ✔' })
        $av = if ($k.Avatar) { Split-Path $k.Avatar -Leaf } else { '(kéo file vào)' }
        $cv = if ($k.Cover) { 'Đã tạo' } else { '' }
        $i = $ui.kitGrid.Rows.Add($k.Key, $name, $k.SmockName, $av, $cv, $k.Bio, $k.Address, $prog)
        if ($k.Key -ceq $Select) { $ui.kitGrid.CurrentCell = $ui.kitGrid.Rows[$i].Cells['Profile'] }
    }
    $ui.loading = $false
}
function Save-KitState { Save-Kits $ui.kits $ui.data; Update-Kits }
function Set-Avatar($Kit, [string]$File) {
    if ($File -notmatch '\.(jpe?g|png|webp)$') { throw 'Ảnh đại diện phải là file JPG/PNG/WEBP.' }
    $dir = Join-Path $ui.data 'avatars'; New-Item -ItemType Directory -Force $dir | Out-Null
    $to = Join-Path $dir (($Kit.Key -replace '\W', '_') + [IO.Path]::GetExtension($File))
    Copy-Item -LiteralPath $File -Destination $to -Force
    $Kit.Avatar = $to; $Kit.Cover = ''; $Kit.Done = @($Kit.Done | Where-Object { $_ -notin 'avatar', 'cover' })
}
function Start-KitStep($Kit, $Step) {
    $v = [string]$Kit.($Step.Field)
    if (-not $v) { throw "Chưa có dữ liệu cho bước '$($Step.Name)'." }
    $w = @(Test-Kit $Kit); if ($Step.Id -eq 'bio' -and $w.Count) { throw ($w -join '; ') }
    if ($Step.IsFile) { $c = New-Object Collections.Specialized.StringCollection; $null = $c.Add($v); [Windows.Forms.Clipboard]::SetFileDropList($c) }
    else { [Windows.Forms.Clipboard]::SetText($v) }
    Open-Beside $Kit.Key $Step.Url
    $extra = if ($Step.IsFile) { " Nếu Ctrl+V không nhận file, chọn file: $v" } else { '' }
    Show-Status "$($Step.Name): đã mở đúng hồ sơ và chép dữ liệu. Dán, lưu trên Facebook, rồi bấm 'Xong bước'.$extra"
}

function New-KitTab {
    $tab = New-Object Windows.Forms.TabPage; $tab.Text = 'Chuẩn hoá profile'
    $rows = New-Rows @('auto', '100', 'auto')
    $top = New-Bar
    $top.Controls.AddRange(@(
        (New-Button 'Thêm nhiều hồ sơ…' {
            $f = New-Object Windows.Forms.Form; $f.Text = 'Chọn hồ sơ cần chuẩn hoá'; $f.Size = '380,460'; $f.StartPosition = 'CenterParent'; $f.Font = $ui.form.Font
            $cl = New-Object Windows.Forms.CheckedListBox; $cl.Dock = 'Fill'; $cl.CheckOnClick = $true; $cl.IntegralHeight = $false
            $avail = @($ui.list | Where-Object { $k = $_.Key; -not ($ui.kits | Where-Object { $_.Key -ceq $k }) })
            foreach ($p in $avail) { $null = $cl.Items.Add($p.Display) }
            $ok = New-Object Windows.Forms.Button; $ok.Text = 'Thêm'; $ok.Dock = 'Bottom'; $ok.Height = 36; $ok.DialogResult = 'OK'
            $f.Controls.Add($cl); $f.Controls.Add($ok); $f.AcceptButton = $ok
            if ($f.ShowDialog() -eq 'OK') { foreach ($i in $cl.CheckedIndices) { $ui.kits = @($ui.kits) + (New-Kit $avail[$i].Key $avail[$i].Name) }; Save-KitState }
            $f.Dispose() }),
        (New-Button 'Chọn ảnh đại diện…' { $k = Need-Kit; $d = New-Object Windows.Forms.OpenFileDialog; $d.Filter = 'Ảnh|*.jpg;*.jpeg;*.png;*.webp'; if ($d.ShowDialog() -eq 'OK') { Set-Avatar $k $d.FileName; Save-KitState } }),
        (New-Button 'Tạo ảnh bìa (mọi dòng có avatar)' {
            $n = 0; $err = @()
            foreach ($k in $ui.kits) { if ($k.Avatar -and -not $k.Cover) { try { $k.Cover = New-Cover $k $ui.paths.Cover (Join-Path $ui.data 'covers'); $n++ } catch { $err += $_.Exception.Message } } }
            Save-KitState; if ($err.Count) { Show-Status ($err -join ' | ') $true } else { Show-Status "Đã tạo $n ảnh bìa." } }),
        (New-Button 'Xem ảnh bìa' { $k = Need-Kit; if (-not $k.Cover) { throw 'Chưa tạo ảnh bìa.' }; Start-Process $k.Cover }),
        (New-Button 'Bỏ khỏi bảng' { $k = Need-Kit; $ui.kits = @($ui.kits | Where-Object { $_.Key -cne $k.Key }); Save-KitState })
    ))
    $rows.Controls.Add($top, 0, 0)
    $g = New-Object Windows.Forms.DataGridView; $ui.kitGrid = $g
    $g.Dock = 'Fill'; $g.AllowUserToAddRows = $false; $g.AllowUserToDeleteRows = $false; $g.RowHeadersVisible = $false; $g.BackgroundColor = [Drawing.Color]::White; $g.ColumnHeadersHeightSizeMode = 'AutoSize'; $g.AllowDrop = $true
    foreach ($c in @(@('Key', 'Key', 10), @('Profile', 'Hồ sơ', 100), @('SmockName', 'Tên smock', 120), @('Avatar', 'Ảnh đại diện', 120), @('Cover', 'Ảnh bìa', 70), @('Bio', 'Tiểu sử (≤101)', 260), @('Address', 'Nơi sống', 130), @('Progress', 'Tiến độ', 170))) {
        $i = $g.Columns.Add($c[0], $c[1]); $g.Columns[$i].Width = $c[2]; $g.Columns[$i].ReadOnly = $c[0] -notin 'SmockName', 'Bio', 'Address' }
    $g.Columns['Key'].Visible = $false
    $g.Add_CellEndEdit({ param($s, $e)
        $key = $s.Rows[$e.RowIndex].Cells['Key'].Value; $col = $s.Columns[$e.ColumnIndex].Name
        $k = $ui.kits | Where-Object { $_.Key -ceq $key } | Select-Object -First 1
        if ($k) { $k.$col = [string]$s.Rows[$e.RowIndex].Cells[$e.ColumnIndex].Value; if ($col -eq 'SmockName') { $k.Cover = '' }; Save-Kits $ui.kits $ui.data
            $w = @(Test-Kit $k); if ($w.Count) { Show-Status ($w -join '; ') $true } } })
    $g.Add_DragEnter({ param($s, $e) if ($e.Data.GetDataPresent('FileDrop')) { $e.Effect = 'Copy' } })
    $g.Add_DragDrop({ param($s, $e)
        try {
            $pt = $s.PointToClient((New-Object Drawing.Point($e.X, $e.Y))); $hit = $s.HitTest($pt.X, $pt.Y)
            if ($hit.RowIndex -lt 0) { throw 'Thả file ảnh lên đúng dòng của hồ sơ.' }
            $key = $s.Rows[$hit.RowIndex].Cells['Key'].Value
            Set-Avatar ($ui.kits | Where-Object { $_.Key -ceq $key } | Select-Object -First 1) ($e.Data.GetData('FileDrop'))[0]; Save-KitState
        } catch { Show-Status $_.Exception.Message $true } })
    $rows.Controls.Add($g, 0, 1)
    $bot = New-Bar
    $ui.stepBox = New-Object Windows.Forms.ComboBox; $ui.stepBox.DropDownStyle = 'DropDownList'; $ui.stepBox.Width = 150
    foreach ($s in $script:KitSteps) { $null = $ui.stepBox.Items.Add($s.Name) }; $ui.stepBox.SelectedIndex = 0
    $bot.Controls.Add((New-Label 'Bước:')); $bot.Controls.Add($ui.stepBox)
    $bot.Controls.AddRange(@(
        (New-Button 'Mở bước + chép' { Start-KitStep (Need-Kit) $script:KitSteps[$ui.stepBox.SelectedIndex] }),
        (New-Button 'Xong bước' { $k = Need-Kit; Set-KitStepDone $k $script:KitSteps[$ui.stepBox.SelectedIndex].Id; $n = Get-NextKitStep $k; if ($n) { $ui.stepBox.SelectedItem = $n.Name }; Save-KitState }),
        (New-Button 'Việc kế tiếp (mọi hồ sơ)' {
            $k = $ui.kits | Where-Object { Get-NextKitStep $_ } | Select-Object -First 1; if (-not $k) { throw 'Mọi hồ sơ trong bảng đã xong.' }
            $st = Get-NextKitStep $k; Update-Kits $k.Key; $ui.stepBox.SelectedItem = $st.Name; Start-KitStep $k $st })
    ))
    $rows.Controls.Add($bot, 0, 2); $tab.Controls.Add($rows)
    $tab
}

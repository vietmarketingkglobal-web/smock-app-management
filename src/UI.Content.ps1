# Tab "Kho bài viết" (duyệt bài). Logic ở Content.ps1.
function Get-Pack { if ($ui.packs.SelectedRows.Count) { $f = $ui.packs.SelectedRows[0].Cells['Folder'].Value; $ui.packList | Where-Object { $_.Folder -eq $f } | Select-Object -First 1 } }
function Need-Pack { $p = Get-Pack; if (-not $p) { throw 'Chọn một bài trong kho.' }; $p }

function Update-Packages([string]$Select) {
    if (-not $Select) { $c = Get-Pack; if ($c) { $Select = $c.Folder } }
    $ui.packList = @(Get-Packages $ui.paths.Packs)
    $order = @{ 'Chờ duyệt' = 0; 'Đã gửi Copilot' = 1; 'Chờ caption' = 2; 'Đang đổi content' = 3; 'Chờ ảnh' = 3; 'Đã duyệt' = 4; 'Bỏ' = 5 }
    $ui.loading = $true; $ui.packs.Rows.Clear()
    $today = (Get-Date).ToString('yyyy-MM-dd')
    # bài từ hôm nay xếp theo giờ đăng; bài cũ / không có giờ nằm cuối
    $sorted = $ui.packList | Sort-Object @{ e = { if ([string]$_.Review.When -ge $today) { 0 } else { 1 } } }, @{ e = { [string]$_.Review.When } }, @{ e = { $order[$_.Status] } }, Code
    foreach ($p in $sorted) {
        $slot = Get-Slot $p.Review.When; if ($ui.slotWant -and $slot -ne "Khung $($ui.slotWant)") { continue }
        $d = ConvertTo-When $p.Review.When; $time = if ($d) { $d.ToString('dd/MM HH:mm') } else { '' }
        $n = $ui.packs.Rows.Add($p.Folder, $time, $slot, $p.Code, $p.Nick, $p.Status, '')
        $color = switch ($slot) { 'Khung 1' { '255,248,225' } 'Khung 2' { '232,244,253' } 'Khung 3' { '238,235,250' } default { '255,255,255' } }
        $rgb = [int[]]($color -split ','); $base = [Drawing.Color]::FromArgb($rgb[0], $rgb[1], $rgb[2])
        $ui.packs.Rows[$n].DefaultCellStyle.BackColor = $base; $ui.packs.Rows[$n].Tag = $base
    }
    $ui.packs.ClearSelection()
    foreach ($row in $ui.packs.Rows) { if ($row.Cells['Folder'].Value -eq $Select) { $row.Selected = $true } }
    if (-not $ui.packs.SelectedRows.Count -and $ui.packs.Rows.Count) { $ui.packs.Rows[0].Selected = $true }
    $ui.loading = $false; Update-SlotBar; Update-Preview
}
function Update-Preview {
    foreach ($c in @($ui.thumbs.Controls)) { if ($c.Image) { $c.Image.Dispose() }; $c.Dispose() }
    $ui.thumbs.Controls.Clear(); $ui.variant.Items.Clear(); $ui.draft.Text = ''; $ui.thumbSel = $null
    $p = Get-Pack
    if (-not $p) { $ui.packInfo.Text = 'Kho trống. Bấm "Đồng bộ n8n" hoặc "Tạo bài mới".'; return }
    foreach ($f in (Get-PackageImages $p.Folder)) {
        $ms = New-Object IO.MemoryStream(, [IO.File]::ReadAllBytes($f))
        $pb = New-Object Windows.Forms.PictureBox; $pb.Size = '130,130'; $pb.SizeMode = 'Zoom'; $pb.Tag = $f; $pb.Cursor = 'Hand'; $pb.Padding = '3,3,3,3'
        try { $pb.Image = [Drawing.Image]::FromStream($ms) } catch { }
        $pb.Add_Click({ foreach ($c in $ui.thumbs.Controls) { $c.BackColor = [Drawing.Color]::Transparent }; $this.BackColor = [Drawing.Color]::Orange; $ui.thumbSel = $this.Tag; try { Open-ImageViewer $this.Tag } catch { Show-Status $_.Exception.Message $true } })
        $ui.thumbs.Controls.Add($pb)
    }
    $n = 1; foreach ($v in @($p.Review.Variants)) { $null = $ui.variant.Items.Add("Bản $n"); $n++ }
    $final = Join-Path $p.Folder 'caption-remake.txt'; $src = Join-Path $p.Folder 'caption.txt'
    if ($p.Status -eq 'Đã duyệt' -and (Test-Path -LiteralPath $final)) { $ui.draft.Text = [IO.File]::ReadAllText($final) -replace "`r?`n", "`r`n" }
    elseif ($ui.variant.Items.Count) { $ui.variant.SelectedIndex = 0 }
    elseif (Test-Path -LiteralPath $src) { $ui.draft.Text = [IO.File]::ReadAllText($src) -replace "`r?`n", "`r`n" }
    $hint = switch ($p.Status) { 'Đang đổi content' { 'n8n đang tải ảnh và làm lại; xong app tự gửi Copilot viết.' } 'Chờ ảnh' { 'bấm "Tạo ảnh KE Studio".' } 'Chờ caption' { 'đang hiện caption NGUỒN; bấm "Gửi Copilot viết".' }
        'Đã gửi Copilot' { 'chờ Copilot, rồi bấm "Nhận kết quả".' } 'Chờ duyệt' { 'chọn bản, sửa, rồi bấm "Duyệt".' } default { '' } }
    $ui.packInfo.Text = "$($p.Code) · $($p.Nick) · $($p.Status) · $(@($ui.thumbs.Controls).Count) ảnh. $hint"
}

# Việc chạy lâu (KE Studio, Copilot) chạy nền, tối đa 3 việc cùng lúc. Cùng một bài hoặc Copilot đang chạy thì việc sau xếp hàng.
$script:MaxParallelWork = 3
function Test-CopilotBusy { @($ui.works | Where-Object { $_.Title -like 'Copilot*' }).Count -gt 0 }
# Việc đang chạy hoặc đang chờ của một bài
function Get-WorkFor([string]$Folder) { @($ui.works) + @($ui.workQueue) | Where-Object { $_ -and $_.Select -eq $Folder } | Select-Object -First 1 }
function Test-CanStartWork($W) {
    if (@($ui.works).Count -ge $script:MaxParallelWork) { return $false }
    if ($W.Title -like 'Copilot*' -and (Test-CopilotBusy)) { return $false }
    if ($W.Select -and @($ui.works | Where-Object { $_.Select -eq $W.Select }).Count) { return $false }
    $true
}
function Start-Work([string]$Title, [string]$Exe, [string]$ArgLine, [string]$Select) {
    $w = @{ Title = $Title; Exe = $Exe; Args = $ArgLine; Select = $Select }
    if (@($ui.works + $ui.workQueue | Where-Object { $_.Title -eq $Title }).Count) { throw "$Title đang chạy hoặc đã nằm trong hàng chờ." }
    if ($Select) { $ui.done.Remove($Select) }
    if (-not (Test-CanStartWork $w)) {
        $ui.workQueue = @($ui.workQueue) + $w
        Show-Status "Đã xếp hàng ($(@($ui.workQueue).Count) việc chờ): $Title. Đang chạy $(@($ui.works).Count) việc."; return }
    Start-WorkNow $w
}
function Start-WorkNow($W) {
    $p = Start-Process -FilePath $W.Exe -ArgumentList $W.Args -WindowStyle Hidden -PassThru
    $null = $p.Handle
    $W.Proc = $p; $ui.works = @($ui.works) + $W
    Show-Status "$($W.Title) … (chạy nền, đang chạy $(@($ui.works).Count) việc)"
}
function Watch-Work {
    # Copilot trả từng bài một: nhận ngay bài nào xong thay vì chờ cả lô
    if ((Test-CopilotBusy) -and ((Get-Date) - $ui.capCheck).TotalSeconds -ge 8) {
        $ui.capCheck = Get-Date; $n = 0
        foreach ($p in @($ui.packList | Where-Object { $_.Status -eq 'Đã gửi Copilot' })) { if (Receive-Caption $p.Folder $ui.paths.Copilot) { $n++; Set-PackDone $p.Folder 'Caption mới xong' } }
        if ($n) { Update-Packages }
    }
    $finished = @($ui.works | Where-Object { $_.Proc.HasExited })
    if ($finished.Count) {
        $ui.works = @($ui.works | Where-Object { -not $_.Proc.HasExited })
        $got = 0; foreach ($p in @(Get-Packages $ui.paths.Packs)) { if (Receive-Caption $p.Folder $ui.paths.Copilot) { $got++; Set-PackDone $p.Folder 'Caption mới xong' } }
        foreach ($w in $finished) {
            if ($w.Proc.ExitCode -ne 0) { Set-PackDone $w.Select "Lỗi (mã $($w.Proc.ExitCode)), bấm xem" $true; Show-Status "$($w.Title): lỗi (mã $($w.Proc.ExitCode))." $true }
            else { if ($w.Title -like 'Tạo*') { Set-PackDone $w.Select 'Ảnh mới xong' }; Show-Status "$($w.Title): xong." }
        }
        Update-Packages   # giữ nguyên bài bạn đang xem, không kéo về bài vừa xong
        $null = Receive-FriendResults $ui.friends $ui.paths.Copilot; Save-FriendState
        # Lượt Copilot dừng sớm (mỗi lượt có giới hạn việc) mà còn bài chưa có caption → chạy tiếp, tối đa 4 lượt nối nhau
        if (@($finished | Where-Object { $_.Title -like 'Copilot*' -and $_.Proc.ExitCode -eq 0 }).Count) {
            $left = @($ui.packList | Where-Object { $_.Status -eq 'Đã gửi Copilot' })
            if ($left.Count -and $ui.copRerun -lt 4) { $ui.copRerun++; try { Start-CopilotRun "Copilot viết tiếp $($left.Count) bài" $left[0].Folder } catch { Show-Status $_.Exception.Message $true } }
            elseif (-not $left.Count) { $ui.copRerun = 0 }
        }
    }
    # còn chỗ thì chạy tiếp việc đang xếp hàng
    foreach ($q in @($ui.workQueue)) {
        if (-not (Test-CanStartWork $q)) { continue }
        $ui.workQueue = @($ui.workQueue | Where-Object { $_ -ne $q })
        try { Start-WorkNow $q } catch { Show-Status $_.Exception.Message $true }
    }
}
function Sync-All {
    $jobs = @(ConvertFrom-ScheduleRows (Get-ScheduleFromSheet $script:SheetId))
    $s = Sync-Schedule $jobs $ui.paths.Packs
    $got = 0; foreach ($p in @(Get-Packages $ui.paths.Packs)) { if (Receive-Caption $p.Folder $ui.paths.Copilot) { $got++; Set-PackDone $p.Folder 'Caption mới xong' } }
    $armed = 0
    foreach ($it in @($ui.items | Where-Object { -not $_.PSObject.Properties['Armed'] })) { $rv = Get-Review $it.Folder; if ($rv -and (Set-AutoSchedule $it $rv.When)) { $armed++ } }
    if ($armed) { Save-Items }
    Update-Packages
    $m ="Đồng bộ: $($jobs.Count) bài tường trong lịch, $($s.New) gói mới, $got caption mới."
    if ($s.Missing.Count) { $m += " n8n chưa chuẩn bị gói: $($s.Missing -join ', ')." }
    Show-Status $m
}

# Duyệt một gói rồi đưa vào luồng và hẹn giờ theo Lịch SM (chưa lưu hàng đợi)
function Add-ApprovedPack($Pack, $Prof, [string]$Caption) {
    Approve-Package $Pack.Folder $Caption
    $it = $ui.items | Where-Object { $_.Folder -eq $Pack.Folder } | Select-Object -First 1
    if (-not $it) {
        $it = New-QueueItem $Prof.Key $Pack.Folder
        $it | Add-Member -NotePropertyName LichRow -NotePropertyValue ([int]$Pack.Review.LichRow) -Force
        $ui.items = @($ui.items) + $it }
    $null = Set-AutoSchedule $it (Get-LateApproveTime $Pack.Review.When)
    $it
}
# Bài sẽ được duyệt hàng loạt: đang "Chờ duyệt", và nếu đang lọc một khung thì chỉ trong khung đó (0 = tất cả)
function Get-ApproveTargets($Packs, [int]$Slot = 0) {
    @($Packs | Where-Object { $_.Status -eq 'Chờ duyệt' -and (-not $Slot -or (Get-Slot ([string]$_.Review.When)) -eq "Khung $Slot") })
}
# Duyệt tất cả bài đã có caption từ Copilot: bài đang chọn dùng bản đang hiện (kể cả bản bạn sửa), bài khác dùng bản 1
function Approve-All {
    $cur = Get-Pack
    $todo = @(Get-ApproveTargets $ui.packList $ui.slotWant)
    $scope = if ($ui.slotWant) { "Khung $($ui.slotWant)" } else { 'tất cả các khung' }
    if (-not $todo.Count) { throw "Không có bài nào đang ""Chờ duyệt"" ($scope)." }
    if ([Windows.Forms.MessageBox]::Show("Duyệt $($todo.Count) bài đang chờ duyệt của $scope (caption bản 1, riêng bài đang chọn dùng bản đang hiện) và hẹn giờ theo Lịch SM?`n`nĐến giờ app sẽ nhắc bạn đăng.", 'Duyệt tất cả', 'YesNo', 'Question') -ne 'Yes') { return }
    $ok = 0; $bad = @()
    foreach ($p in $todo) {
        try {
            $prof = if ($p.Nick) { $ui.list | Where-Object { $_.Name -match "^$($p.Nick)" } | Select-Object -First 1 }
            if (-not $prof) { throw "không thấy hồ sơ $($p.Nick)" }
            $cap = if ($cur -and $cur.Folder -eq $p.Folder -and $ui.draft.Text.Trim()) { $ui.draft.Text } else { [string]@($p.Review.Variants)[0] }
            $it = Add-ApprovedPack $p $prof $cap
            if (-not ($it.PSObject.Properties['Armed'] -and $it.Armed)) { $bad += "$($p.Code): đã duyệt nhưng giờ đã qua, hẹn lại bằng ⏰" }
            $ok++
        } catch { $bad += "$($p.Code): $($_.Exception.Message)" }
    }
    Save-Items; Update-Packages
    $m = "Đã duyệt $ok/$($todo.Count) bài."; if ($bad.Count) { $m += " Cần xem: $($bad -join '; ')" }
    Show-Status $m ([bool]$bad.Count)
}
# Duyệt bài đang chọn và đưa vào luồng; trả mục trong luồng
function Approve-Current {
    $p = Need-Pack
    if ($p.Status -notin 'Chờ duyệt', 'Đã duyệt' -and [Windows.Forms.MessageBox]::Show('Bài chưa qua Copilot. Duyệt caption đang hiện?', 'Duyệt', 'YesNo') -ne 'Yes') { return }
    $prof = $null; if ($p.Nick) { $prof = $ui.list | Where-Object { $_.Name -match "^$($p.Nick)" } | Select-Object -First 1 }
    if (-not $prof) { $prof = Need-Profile }
    $it = Add-ApprovedPack $p $prof $ui.draft.Text
    Save-Items
    $auto = [bool]($it.PSObject.Properties['Armed'] -and $it.Armed)
    $tail = if ($auto) { " Đã hẹn nhắc lúc $($it.When)." } elseif ($it.Armed) { " Đang hẹn $($it.When)." } else { ' Chưa hẹn giờ (giờ lịch đã qua hoặc không có) → dùng "Duyệt + hẹn giờ".' }
    Update-Packages; Show-Status "Đã duyệt $($p.Code), đưa vào luồng của $($prof.Display).$tail"
    $it
}

function Switch-PackContent($Pack) {
    if (@($ui.items | Where-Object { $_.Folder -eq $Pack.Folder -and $_.Status -ne 'Chờ đăng' }).Count) { throw "$($Pack.Code) đã đăng, không đổi content." }
    if (Get-WorkFor $Pack.Folder) { throw 'Bài này đang có việc chạy, chờ xong đã.' }
    $ask = "Bỏ hẹn content hiện tại của $($Pack.Code) và lấy content khác?`n`nẢnh và caption cũ được cất trong thư mục bo của bài, Lịch SM được sửa theo. Việc chạy nền, bạn đổi nhiều bài cùng lúc được."
    if ([Windows.Forms.MessageBox]::Show($ask, 'Đổi content', 'YesNo', 'Question') -ne 'Yes') { return }
    $req = Begin-ContentSwap $Pack.Folder
    try { $req.Async = Start-AsyncWebhook $script:SwapUrl @{ code = $req.Code; lich_row = $req.Row } (Get-SmockToken) 60 }
    catch { try { $null = Finish-ContentSwap $req $null $_.Exception.Message } catch { }; Update-Packages; throw "Không gọi được n8n (đổi content). $($_.Exception.Message)" }
    $ui.done.Remove($Pack.Folder)
    $ui.swapReq = @($ui.swapReq) + $req
    Update-Packages; Show-Status "Đang xin n8n content khác cho $($Pack.Code) (chạy nền). Bạn xem bài khác thoải mái."
}
# Mỗi nhịp: n8n trả lời yêu cầu đổi content nào thì xử lý nấy
function Watch-SwapRequests {
    foreach ($req in @($ui.swapReq)) {
        $state = $null; $err = ''
        try { $state = Complete-AsyncWebhook $req.Async } catch { $err = "Không gọi được n8n (đổi content). Kiểm n8n đang chạy, L1-10 đang bật. $($_.Exception.Message)" }
        if (-not $err -and -not $state.Done) { continue }
        $ui.swapReq = @($ui.swapReq | Where-Object { $_ -ne $req })
        $res = if ($state) { $state.Result }
        if (-not $err -and -not $res.ok) { $err = "n8n không đổi: $(if ($res.errors) { $res.errors -join '; ' } else { 'không có phản hồi (kiểm đăng nhập Google trong n8n)' })" }
        if ($err) { $bad = Get-N8nError (Get-Date).AddMinutes(-2) 'L1-10'; if ($bad) { $err = Format-N8nError $bad } }
        try { $null = Finish-ContentSwap $req $res $err } catch { $err = $_.Exception.Message }
        if ($err) { Set-PackDone $req.Folder 'Không đổi được, giữ content cũ' $true; Update-Packages; Show-Status "$($req.Code): $err" $true; continue }
        $ui.items = @($ui.items | Where-Object { $_.Folder -ne $req.Folder }); Save-Items   # bài đã duyệt cũ không còn đúng
        Update-Packages
        Show-Status "$($req.Code): $($req.Prev) → $($res.content). Đang tải ảnh và làm lại (vài phút), bạn cứ xem bài khác."
    }
}# Mỗi phút: bài chưa duyệt đã lỡ khung thì dời sang khung trống kế tiếp
function Watch-Rollover([switch]$Now) {
    if (-not $Now -and ((Get-Date) - $ui.rollCheck).TotalSeconds -lt 60) { return }
    $ui.rollCheck = Get-Date
    $late = @(Step-RollApproved $ui.items)
    if ($late.Count) {
        Save-Items; Update-Packages
        Show-Status "Chưa xác nhận đã đăng → đẩy sang ngày sau: $(@($late | Select-Object -First 4 | ForEach-Object { '{0} → {1}' -f $_.Code, ($_.To -replace '^\d{4}-(\d\d)-(\d\d) ', '$2/$1 ') }) -join '; ')$(if ($late.Count -gt 4) { '…' }). Đăng rồi thì dán link và bấm xác nhận." $true
    }
    $moved = @(Step-Rollover @(Get-Packages $ui.paths.Packs))
    if (-not $moved.Count) { return }
    Update-Packages
    Show-Status "Dời $($moved.Count) bài chưa duyệt sang khung sau: $(@($moved | Select-Object -First 4 | ForEach-Object { '{0} → {1}' -f $_.Code, ($_.To -replace '^\d{4}-(\d\d)-(\d\d) ', '$2/$1 ') }) -join '; ')$(if ($moved.Count -gt 4) { '…' })."
}
# Gọi định kỳ: bài đổi content đã gói xong thì tự gửi Copilot viết caption mới
function Watch-Swaps {
    if (((Get-Date) - $ui.swapCheck).TotalSeconds -lt 2) { return }
    $ui.swapCheck = Get-Date
    foreach ($p in @($ui.packList | Where-Object { $_.Status -eq 'Đang đổi content' })) {
        $s = Complete-ContentSwap $p.Folder
        if (-not $s -and $p.Review.SwapAt -and ((Get-Date) - [datetime]$ui.n8nCheck).TotalSeconds -ge 20) {
            $ui.n8nCheck = Get-Date
            $bad = Get-N8nError ([datetime]$p.Review.SwapAt) 'L1-03'
            if ($bad) { Set-PackageStatus $p.Folder 'Chờ ảnh'; Update-Packages; Set-PackDone $p.Folder 'n8n báo lỗi' $true; Show-Status "$($p.Code): $(Format-N8nError $bad)" $true; continue }
        }
        if ($s -eq 'done') { $ui.autoCap = @($ui.autoCap) + $p.Folder; Update-Packages; Set-PackDone $p.Folder 'Content mới đã có ảnh'; Show-Status "$($p.Code): content mới đã sẵn ảnh." }
        elseif ($s -eq 'timeout') { Set-PackDone $p.Folder 'Quá hạn, kiểm n8n' $true; Update-Packages; Show-Status "$($p.Code): quá $script:SwapMinutes phút chưa đủ ảnh. Kiểm n8n (L1-03), rồi bấm Tạo ảnh KE Studio hoặc đổi content lần nữa." $true }
    }
    if (@($ui.autoCap).Count -and -not (Test-CopilotBusy)) {
        $todo = @($ui.packList | Where-Object { $ui.autoCap -contains $_.Folder -and $_.Status -eq 'Chờ caption' })
        $ui.autoCap = @(); if ($todo.Count) { Send-ToCopilot $todo }
    }
}

# Gửi việc cho Copilot rồi chạy cấp 2
function Send-ToCopilot($Packs) {
    if (Test-CopilotBusy) { throw 'Copilot đang viết caption, chờ xong đã.' }
    if (-not $Packs.Count) { throw 'Không có bài nào đang "Chờ caption".' }
    $repo = $ui.paths.Copilot
    foreach ($p in $Packs) { $null = New-CaptionJob $p.Folder $repo }
    Start-CopilotRun "Copilot viết caption cho $($Packs.Count) bài" $Packs[0].Folder
    Update-Packages $Packs[0].Folder
}
# Đẩy inbox lên repo cấp 2 rồi chạy Copilot (chạy nền)
function Start-CopilotRun([string]$Title, [string]$Select) {
    $repo = $ui.paths.Copilot
    $cmd = "git -C '$repo' add inbox; git -C '$repo' commit -m 'inbox tu SmockPoster' -q; git -C '$repo' pull --rebase --autostash -q; git -C '$repo' push -q; & '$repo\scripts\run-level2.ps1'"
    Start-Work $Title 'powershell.exe' "-NoProfile -ExecutionPolicy Bypass -Command `"$cmd`"" $Select
}

function New-ContentTab {
    $tab = New-Object Windows.Forms.TabPage; $tab.Text = 'Kho bài viết (duyệt)'
    $rows = New-Rows @('auto', 'auto', '100')
    $top = New-Bar
    $top.Controls.AddRange(@(
        (New-Button 'Đồng bộ n8n' { Sync-All }),
        (New-Button 'Tạo bài mới…' {
            $d = New-Object Windows.Forms.FolderBrowserDialog; $d.Description = 'Chọn thư mục ảnh GỐC của bài (kèm caption.txt nếu có)'; $d.SelectedPath = $ui.paths.Packs
            if ($d.ShowDialog() -ne 'OK') { return }
            $c = Join-Path $d.SelectedPath 'caption.txt'
            $text = if (Test-Path -LiteralPath $c) { [IO.File]::ReadAllText($c) } else { [Windows.Forms.Clipboard]::GetText() }
            if (-not $text) { throw 'Chép caption nguồn vào clipboard trước, hoặc đặt caption.txt trong thư mục.' }
            $dir = New-Package $ui.paths.Packs $d.SelectedPath $text
            Start-Work "Tạo ảnh KE Studio cho $(Split-Path $dir -Leaf)" 'node.exe' "`"$($ui.paths.Remake)`" `"$dir`" `"$dir\remake`"" $dir
            Update-Packages $dir }),
        (New-Button 'Gửi Copilot viết (tất cả bài chờ)' {
            $new = @($ui.packList | Where-Object { $_.Status -eq 'Chờ caption' })
            if ($new.Count) { Send-ToCopilot $new; return }
            $sent = @($ui.packList | Where-Object { $_.Status -eq 'Đã gửi Copilot' })   # đã gửi nhưng Copilot dừng giữa chừng → chạy tiếp
            if (-not $sent.Count) { throw 'Không có bài nào đang chờ caption.' }
            if (Test-CopilotBusy) { throw 'Copilot đang viết caption, chờ xong đã.' }
            Start-CopilotRun "Copilot viết tiếp $($sent.Count) bài" $sent[0].Folder }),
        (New-Button 'Nhận kết quả' { & git -C $ui.paths.Copilot pull --rebase --autostash -q 2>$null; $got = 0; foreach ($p in @($ui.packList)) { if (Receive-Caption $p.Folder $ui.paths.Copilot) { $got++; Set-PackDone $p.Folder 'Caption mới xong' } }; Update-Packages; Show-Status "Nhận $got caption." })
    ))
    $top.Controls.Add((New-GenerateButton))
    $slotBar = New-Bar
    $ui.slotButtons = @(0..3 | ForEach-Object { $b = New-Button 'Tất cả' { $ui.slotWant = [int]$this.Name; Update-Packages }; $b.Name = "$_"; $b })
    $slotBar.Controls.AddRange($ui.slotButtons)
    $slotBar.Controls.Add((New-Button '⚙ Chỉnh khung giờ' { Edit-Slots }))
    $rows.Controls.Add($top, 0, 0)
    $rows.Controls.Add($slotBar, 0, 1)

    $split = New-Object Windows.Forms.SplitContainer; $split.Dock = 'Fill'; $split.FixedPanel = 'Panel1'; $ui.contentSplit = $split
    $g = New-Object Windows.Forms.DataGridView; $ui.packs = $g
    $g.Dock = 'Fill'; $g.ReadOnly = $true; $g.AllowUserToAddRows = $false; $g.RowHeadersVisible = $false; $g.SelectionMode = 'FullRowSelect'; $g.MultiSelect = $false; $g.AutoSizeColumnsMode = 'Fill'; $g.BackgroundColor = [Drawing.Color]::White; $g.ColumnHeadersHeightSizeMode = 'AutoSize'
    foreach ($c in @(@('Folder', 'F', 1), @('Time', 'Giờ đăng', 20), @('Slot', 'Khung', 16), @('Code', 'Bài', 11), @('Nick', 'Nick', 11), @('Status', 'Trạng thái', 19), @('Act', 'Việc', 28))) { $i = $g.Columns.Add($c[0], $c[1]); $g.Columns[$i].FillWeight = $c[2] }
    $g.Columns['Folder'].Visible = $false
    $g.Add_SelectionChanged({ if (-not $ui.loading) { Clear-PackDone; Update-Preview } })
    $split.Panel1.Controls.Add($g)

    $r = New-Rows @('auto', '42', 'auto', '58', 'auto')
    $ui.packInfo = New-Label ''; $ui.packInfo.Dock = 'Fill'; $ui.packInfo.MaximumSize = '500,0'; $r.Controls.Add($ui.packInfo, 0, 0)
    $ui.thumbs = New-Object Windows.Forms.FlowLayoutPanel; $ui.thumbs.Dock = 'Fill'; $ui.thumbs.AutoScroll = $true; $ui.thumbs.BackColor = [Drawing.Color]::White; $r.Controls.Add($ui.thumbs, 0, 1)
    $vb = New-Bar; $vb.Controls.Add((New-Label 'Bản caption:'))
    $ui.variant = New-Object Windows.Forms.ComboBox; $ui.variant.DropDownStyle = 'DropDownList'; $ui.variant.Width = 110
    $ui.variant.Add_SelectedIndexChanged({ $p = Get-Pack; if ($p -and $ui.variant.SelectedIndex -ge 0) { $ui.draft.Text = @($p.Review.Variants)[$ui.variant.SelectedIndex] -replace "`r?`n", "`r`n" } })
    $vb.Controls.Add($ui.variant); $r.Controls.Add($vb, 0, 2)
    $ui.draft = New-Object Windows.Forms.TextBox; $ui.draft.Multiline = $true; $ui.draft.ScrollBars = 'Vertical'; $ui.draft.Dock = 'Fill'; $r.Controls.Add($ui.draft, 0, 3)
    $ab = New-Bar
    $ab.Controls.AddRange(@(
        (New-Button '✔ Duyệt' { $null = Approve-Current }),
        ($ui.approveBtn = New-Button '✔✔ Duyệt tất cả' { Approve-All }),
        (New-Button '⏰ Duyệt + hẹn giờ' {
            $p = Need-Pack; $t = Select-ScheduleTime "Hẹn giờ đăng $($p.Code)" $p.Review.When; if (-not $t) { return }
            $it = Approve-Current; if (-not $it) { return }
            Set-ItemSchedule $it $t; Save-Items; Show-Status "Đã duyệt và hẹn $($it.Code) lúc $($it.When). Giữ app mở." }),
        (New-Button '⇄ Đổi content khác' { Switch-PackContent (Need-Pack) }),
        (New-Button 'Bỏ bài' { $p = Need-Pack; Set-PackageStatus $p.Folder 'Bỏ'; Update-Packages }),
        (New-Button 'Bỏ ảnh đang chọn' { $p = Need-Pack; if (-not $ui.thumbSel) { throw 'Bấm vào một ảnh trước.' }; $f = $ui.thumbSel; Remove-PackageImage $f; Update-Preview }),
        (New-Button '↻ Tạo lại ảnh đang chọn' { if (-not $ui.thumbSel) { throw 'Bấm vào một ảnh trước.' }; Start-ImageRedo $ui.thumbSel }),
        (New-Button 'Tạo ảnh KE Studio' { $p = Need-Pack
            if ($p.Status -eq 'Đang đổi content') { throw 'Bài đang đổi content, chờ xong đã.' }
            if ($p.Status -eq 'Đã duyệt') { throw 'Bài đã duyệt. Không đổi ảnh nữa.' }
            Start-Work "Tạo ảnh KE Studio cho $($p.Code)" 'node.exe' "`"$($ui.paths.Remake)`" `"$($p.Folder)`" `"$($p.Folder)\remake`"" $p.Folder }),
        (New-Button 'Mở KE Studio' { Start-Process 'https://nguyenthutrangz.github.io/KE-Studio/'; Start-Process explorer.exe "`"$((Need-Pack).Folder)`"" })
    ))
    $r.Controls.Add($ab, 0, 4)
    $split.Panel2.Controls.Add($r)
    $split.Panel2.Add_SizeChanged({ $ui.packInfo.MaximumSize = New-Object Drawing.Size(([Math]::Max(200, $this.ClientSize.Width - 12)), 0) })
    $rows.Controls.Add($split, 0, 2); $tab.Controls.Add($rows)
    $ui.loadPane = New-LoadingPanel $split.Panel2
    Start-RowEffects
    $tab
}

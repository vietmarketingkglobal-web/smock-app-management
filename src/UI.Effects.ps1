# Dấu hiệu trên từng hàng bài: đang xử lý thì nhấp nháy sáng nổi, xong thì sáng xanh kèm âm báo cho tới khi bạn bấm vào.
function Initialize-FlashApi {
    if ('SmockPoster.Flash' -as [type]) { return }
    Add-Type -Namespace SmockPoster -Name Flash -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)] public struct FLASHWINFO { public uint cbSize; public IntPtr hwnd; public uint dwFlags; public uint uCount; public uint dwTimeout; }
[DllImport("user32.dll")] public static extern bool FlashWindowEx(ref FLASHWINFO f);
'@
}
# Nhấp nháy nút app trên thanh tác vụ khi cửa sổ không đang được dùng
function Send-TaskbarFlash {
    try {
        Initialize-FlashApi
        $f = New-Object SmockPoster.Flash+FLASHWINFO; $f.cbSize = [uint32][Runtime.InteropServices.Marshal]::SizeOf($f); $f.hwnd = $ui.form.Handle
        $f.dwFlags = 14; $f.uCount = 5; $f.dwTimeout = 0   # FLASHW_TRAY | FLASHW_TIMERNOFG
        $null = [SmockPoster.Flash]::FlashWindowEx([ref]$f)
    } catch { }
}
$script:LastChime = [datetime]::MinValue
function Send-DoneChime {
    if (((Get-Date) - $script:LastChime).TotalSeconds -lt 1) { return }
    $script:LastChime = Get-Date
    try { [Media.SystemSounds]::Asterisk.Play() } catch { }
    if ($ui.form -and [Windows.Forms.Form]::ActiveForm -ne $ui.form) { Send-TaskbarFlash }
}

# Đánh dấu bài vừa xong (hoặc lỗi). Bài bạn đang mở và đang nhìn thì không cần báo.
function Set-PackDone([string]$Folder, [string]$Text, [bool]$Failed = $false) {
    if (-not $Folder) { return }
    $cur = Get-Pack
    if (-not $Failed -and $cur -and $cur.Folder -eq $Folder -and $ui.form -and [Windows.Forms.Form]::ActiveForm -eq $ui.form) { return }
    $ui.done[$Folder] = @{ Text = $Text; Failed = $Failed }
    $p = $ui.packList | Where-Object { $_.Folder -eq $Folder } | Select-Object -First 1
    $name = if ($p) { $p.Code } else { Split-Path $Folder -Leaf }
    Show-Status "$(if ($Failed) { '✖' } else { '✔' }) $name`: $Text. Bấm vào dòng đó để xem." $Failed
    Send-DoneChime
}
function Clear-PackDone { $p = Get-Pack; if ($p -and $ui.done.ContainsKey($p.Folder)) { $ui.done.Remove($p.Folder) } }

# @{ Kind = busy|done|fail; Text } hoặc $null
function Get-PackActivity($Pack) {
    $f = $Pack.Folder
    if (@($ui.swapReq | Where-Object { $_.Folder -eq $f }).Count -or $Pack.Status -eq 'Đang đổi content') { return @{ Kind = 'busy'; Text = '⏳ Đang đổi content…' } }
    $w = @($ui.works) | Where-Object { $_ -and $_.Select -eq $f } | Select-Object -First 1
    if ($w) {
        $t = if ($w.Title -like 'Tạo lại*') { 'Đang tạo lại ảnh…' } elseif ($w.Title -like 'Copilot*') { 'Copilot đang viết caption…' } else { 'Đang làm ảnh…' }
        return @{ Kind = 'busy'; Text = "⏳ $t" } }
    if (@($ui.workQueue | Where-Object { $_.Select -eq $f }).Count) { return @{ Kind = 'busy'; Text = '⏳ Đang chờ tới lượt…' } }
    if ($Pack.Status -eq 'Đã gửi Copilot') { return @{ Kind = 'busy'; Text = '⏳ Copilot đang viết caption…' } }
    if ($ui.done.ContainsKey($f)) { $x = $ui.done[$f]; return @{ Kind = $(if ($x.Failed) { 'fail' } else { 'done' }); Text = "$(if ($x.Failed) { '✖' } else { '✔' }) $($x.Text)" } }
}
function Merge-Color([Drawing.Color]$A, [Drawing.Color]$B, [double]$T) {
    [Drawing.Color]::FromArgb([int]($A.R + ($B.R - $A.R) * $T), [int]($A.G + ($B.G - $A.G) * $T), [int]($A.B + ($B.B - $A.B) * $T))
}
function Update-RowEffects {
    if (-not $ui.packs -or -not $ui.packs.Visible -or $ui.loading) { return }
    $pulse = (1 + [Math]::Sin([Environment]::TickCount / 230.0)) / 2
    $by = @{}; foreach ($p in $ui.packList) { $by[$p.Folder] = $p }
    foreach ($row in $ui.packs.Rows) {
        $base = if ($row.Tag -is [Drawing.Color]) { $row.Tag } else { [Drawing.Color]::White }
        $p = $by[[string]$row.Cells['Folder'].Value]
        $a = if ($p) { Get-PackActivity $p }
        $text = if ($a) { $a.Text } else { '' }
        if ($row.Cells['Act'].Value -ne $text) { $row.Cells['Act'].Value = $text }
        $color = switch ($a.Kind) {
            'busy' { Merge-Color $base ([Drawing.Color]::FromArgb(255, 190, 40)) (0.20 + 0.55 * $pulse) }
            'done' { Merge-Color $base ([Drawing.Color]::FromArgb(90, 200, 120)) (0.35 + 0.45 * $pulse) }
            'fail' { Merge-Color $base ([Drawing.Color]::FromArgb(235, 90, 90)) (0.35 + 0.40 * $pulse) }
            default { $base } }
        if ($row.DefaultCellStyle.BackColor.ToArgb() -ne $color.ToArgb()) { $row.DefaultCellStyle.BackColor = $color }
        $bold = [bool]$a
        if (($row.DefaultCellStyle.Font -ne $null) -ne $bold) { $row.DefaultCellStyle.Font = if ($bold) { New-Object Drawing.Font($ui.packs.Font, [Drawing.FontStyle]::Bold) } else { $null } }
    }
}
function Start-RowEffects {
    $t = New-Object Windows.Forms.Timer; $t.Interval = 160
    $t.Add_Tick({ try { Update-RowEffects } catch { } }); $t.Start(); $ui.effectTimer = $t
}

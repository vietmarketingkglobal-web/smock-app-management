# Chia đôi màn hình: app bên trái, cửa sổ trình duyệt vừa mở bên phải. Chỉ sắp cửa sổ, không thao tác trong trang.
function Initialize-SnapApi {
    if ('SmockPoster.Snap' -as [type]) { return }
    Add-Type -Namespace SmockPoster -Name Snap -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
[DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr h, int attr, out RECT r, int size);
'@
}
# Hai nửa của vùng làm việc; app không hẹp hơn mức tối thiểu
function Get-SplitBounds([Drawing.Rectangle]$Area, [int]$MinApp = 760) {
    $w = [int][Math]::Min($Area.Width, [Math]::Max($MinApp, [Math]::Floor($Area.Width / 2)))
    @{ App = (New-Object Drawing.Rectangle($Area.X, $Area.Y, $w, $Area.Height))
       Browser = (New-Object Drawing.Rectangle(($Area.X + $w), $Area.Y, ($Area.Width - $w), $Area.Height)) }
}
# Đặt cửa sổ sao cho phần NHÌN THẤY khớp khung (Windows 10 có viền vô hình quanh cửa sổ)
function Set-WindowBounds([IntPtr]$Handle, [Drawing.Rectangle]$To) {
    Initialize-SnapApi
    $null = [SmockPoster.Snap]::ShowWindow($Handle, 9)   # SW_RESTORE
    $r = New-Object SmockPoster.Snap+RECT; $v = New-Object SmockPoster.Snap+RECT
    $l = 0; $t = 0; $rt = 0; $b = 0
    if ([SmockPoster.Snap]::GetWindowRect($Handle, [ref]$r) -and [SmockPoster.Snap]::DwmGetWindowAttribute($Handle, 9, [ref]$v, 16) -eq 0) {
        $l = $v.Left - $r.Left; $t = $v.Top - $r.Top; $rt = $r.Right - $v.Right; $b = $r.Bottom - $v.Bottom
        if (@($l, $t, $rt, $b | Where-Object { $_ -lt 0 -or $_ -gt 20 }).Count) { $l = 0; $t = 0; $rt = 0; $b = 0 }
    }
    $null = [SmockPoster.Snap]::SetWindowPos($Handle, [IntPtr]::Zero, ($To.X - $l), ($To.Y - $t), ($To.Width + $l + $rt), ($To.Height + $t + $b), 0x0014)   # giữ thứ tự, không giành tiêu điểm
}
function Get-ForegroundBrowser {
    Initialize-SnapApi
    $h = [SmockPoster.Snap]::GetForegroundWindow(); $id = 0
    $null = [SmockPoster.Snap]::GetWindowThreadProcessId($h, [ref]$id)
    $p = Get-Process -Id $id -ErrorAction SilentlyContinue
    if ($p -and $p.ProcessName -in 'chrome', 'msedge') { $h } else { [IntPtr]::Zero }
}
# Chờ trình duyệt đưa cửa sổ lên trước (giữ giao diện vẫn vẽ được)
function Wait-BrowserWindow([int]$TimeoutMs = 8000) {
    $sw = [Diagnostics.Stopwatch]::StartNew(); $last = [IntPtr]::Zero; $since = 0
    while ($sw.ElapsedMilliseconds -lt $TimeoutMs) {
        [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 100
        $h = Get-ForegroundBrowser
        if ($h -eq [IntPtr]::Zero) { $last = $h; continue }
        if ($h -ne $last) { $last = $h; $since = $sw.ElapsedMilliseconds }
        elseif ($sw.ElapsedMilliseconds - $since -ge 400) { return $h }
    }
    [IntPtr]::Zero
}
function Get-SnapEnabled([string]$DataDir) { $j = Read-Json (Join-Path $DataDir 'snap.json'); -not $j -or [bool]$j.On }
function Set-SnapEnabled([bool]$On, [string]$DataDir) { Save-Json (Join-Path $DataDir 'snap.json') ([pscustomobject]@{ On = $On }) }

# Mở trang trong đúng hồ sơ rồi xếp hai bên. $Companion: cửa sổ nhắc giờ, nằm cùng nửa với app
function Open-Beside([string]$Key, [string]$Url, $Companion) {
    Open-InProfile $Key $Url
    if (-not $ui.form -or -not (Get-SnapEnabled $ui.data)) { return }
    $area = [Windows.Forms.Screen]::FromControl($ui.form).WorkingArea
    $s = Get-SplitBounds $area
    $h = Wait-BrowserWindow
    if ($h -eq [IntPtr]::Zero) { Show-Status 'Đã mở trình duyệt nhưng chưa bắt được cửa sổ để chia đôi. Bấm lại nút mở.' $true; return }
    Set-WindowBounds $h $s.Browser
    if ($ui.form.WindowState -ne 'Normal') { $ui.form.WindowState = 'Normal' }
    $ui.form.MinimumSize = New-Object Drawing.Size([Math]::Min(900, $s.App.Width), 620)
    Set-WindowBounds $ui.form.Handle $s.App
    if ($Companion) { $Companion.StartPosition = 'Manual'; $Companion.Bounds = $s.App }
}

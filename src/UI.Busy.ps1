# Chim vỗ cánh cho MỌI thao tác làm đứng giao diện quá 1 giây.
# Giao diện bị chặn thì không tự vẽ được, nên màn chờ chạy ở luồng riêng và theo dõi "nhịp tim" của giao diện.
# Hộp thoại đang mở vẫn có nhịp tim, nên không bị phủ.
$script:Busy = $null
$script:BusyOverlay = {
    param($sync, $appDir)
    $ErrorActionPreference = 'Stop'
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        Add-Type -Namespace SmockPoster -Name Win -MemberDefinition @'
[DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
[DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
'@
        . (Join-Path $appDir 'src\Theme.ps1')
        . (Join-Path $appDir 'src\UI.Loading.ps1')
        $bird = New-BirdLayers (Join-Path $appDir 'assets\logo-kglobal.png') 260
        $f = New-Object Windows.Forms.Form
        $f.FormBorderStyle = 'None'; $f.ShowInTaskbar = $false; $f.StartPosition = 'Manual'; $f.BackColor = [Drawing.Color]::White; $f.Size = '440,250'
        [Windows.Forms.Form].GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($f, $true, $null)
        $state = @{ Phase = 0.0; On = $false }
        $f.Add_Paint({ param($s, $e)
            $g = $e.Graphics
            Write-Bird $g $bird ([int](($s.ClientSize.Width - $bird.W) / 2)) 14 $state.Phase
            $font = New-Object Drawing.Font('Segoe UI Semibold', 11); $fmt = New-Object Drawing.StringFormat; $fmt.Alignment = 'Center'
            $red = [Drawing.Color]::FromArgb(190, 32, 46); $br = New-Object Drawing.SolidBrush($red); $pen = New-Object Drawing.Pen($red, 2)
            $g.DrawString($sync.Text, $font, $br, (New-Object Drawing.RectangleF(10, ($bird.H + 40), ($s.ClientSize.Width - 20), 60)), $fmt)
            $g.DrawRectangle($pen, 1, 1, ($s.ClientSize.Width - 2), ($s.ClientSize.Height - 2))
            $font.Dispose(); $br.Dispose(); $pen.Dispose(); $fmt.Dispose() })
        $h = $f.Handle
        # không giành tiêu điểm: WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW
        $null = [SmockPoster.Win]::SetWindowLong($h, -20, ([SmockPoster.Win]::GetWindowLong($h, -20) -bor 0x08000000 -bor 0x80))
        $t = New-Object Windows.Forms.Timer; $t.Interval = 40
        $t.Add_Tick({
            if ($sync.Stop) { $t.Stop(); [Windows.Forms.Application]::ExitThread(); return }
            $stuck = ([DateTime]::UtcNow.Ticks - $sync.Beat) -gt $sync.Limit
            $owner = 0; $null = [SmockPoster.Win]::GetWindowThreadProcessId([SmockPoster.Win]::GetForegroundWindow(), [ref]$owner)
            $want = $stuck -and $sync.Width -gt 0 -and ($sync.AnyForeground -or $owner -eq $PID)
            if ($want) {
                $state.Phase += 0.28
                if (-not $state.On) {
                    $x = $sync.X + [int](($sync.Width - $f.Width) / 2); $y = $sync.Y + [int](($sync.Height - $f.Height) / 2)
                    # HWND_TOPMOST, SWP_NOACTIVATE | SWP_SHOWWINDOW
                    $null = [SmockPoster.Win]::SetWindowPos($h, [IntPtr](-1), $x, $y, $f.Width, $f.Height, 0x0050)
                    $state.On = $true; $sync.Shown++
                }
                $f.Invalidate()
            } elseif ($state.On) { $null = [SmockPoster.Win]::ShowWindow($h, 0); $state.On = $false }
        })
        $t.Start(); $sync.Ready = $true
        [Windows.Forms.Application]::Run()
        $f.Dispose()
    } catch { $sync.Error = "$_" }
}

function Start-BusyWatch($Form, [string]$AppDir, [int]$LimitMs = 1000) {
    $sync = [hashtable]::Synchronized(@{ Beat = [DateTime]::UtcNow.Ticks; Limit = [TimeSpan]::FromMilliseconds($LimitMs).Ticks; Text = 'Đang xử lý…'
        X = 0; Y = 0; Width = 0; Height = 0; Stop = $false; Ready = $false; Shown = 0; Error = ''; AnyForeground = $false })
    $rs = [runspacefactory]::CreateRunspace(); $rs.ApartmentState = 'STA'; $rs.ThreadOptions = 'ReuseThread'; $rs.Open()
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    $null = $ps.AddScript($script:BusyOverlay.ToString()).AddArgument($sync).AddArgument($AppDir)
    $null = $ps.BeginInvoke()
    $beat = New-Object Windows.Forms.Timer; $beat.Interval = 150
    $beat.Tag = @{ Sync = $sync; Form = $Form }
    $beat.Add_Tick({
        $s = $this.Tag.Sync; $w = $this.Tag.Form
        $s.Beat = [DateTime]::UtcNow.Ticks
        if ($w.WindowState -eq 'Minimized' -or -not $w.Visible) { $s.Width = 0 }
        else { $b = $w.Bounds; $s.X = $b.X; $s.Y = $b.Y; $s.Width = $b.Width; $s.Height = $b.Height }
        $s.Text = 'Đang xử lý…' })
    $beat.Start()
    $script:Busy = @{ Sync = $sync; Shell = $ps; Runspace = $rs; Beat = $beat }
    $script:Busy
}
function Set-BusyLabel([string]$Text) { if ($script:Busy) { $script:Busy.Sync.Text = "Đang xử lý: $Text…" } }
function Stop-BusyWatch {
    if (-not $script:Busy) { return }
    $script:Busy.Beat.Stop(); $script:Busy.Sync.Stop = $true
    Start-Sleep -Milliseconds 150
    $script:Busy.Shell.Dispose(); $script:Busy.Runspace.Dispose(); $script:Busy = $null
}

# Chim nhỏ ở dòng trạng thái: việc chạy nền (Copilot, KE Studio, n8n) không chặn giao diện
function New-MiniBird {
    $bird = New-BirdLayers (Join-Path $script:AppDir 'assets\logo-kglobal.png') 64
    $p = New-Object Windows.Forms.Panel; $p.Size = '72,40'; $p.Margin = '6,0,0,0'; $p.Visible = $false
    [Windows.Forms.Panel].GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($p, $true, $null)
    $t = New-Object Windows.Forms.Timer; $t.Interval = 60; $t.Tag = $p
    $p.Tag = @{ Phase = 0.0; Timer = $t; Bird = $bird }
    $t.Add_Tick({ $q = $this.Tag; $q.Tag.Phase += 0.4; $q.Invalidate() })
    $p.Add_Paint({ param($s, $e) Write-Bird $e.Graphics $s.Tag.Bird 4 5 $s.Tag.Phase })
    $p
}
function Get-BackgroundText {
    $n = @($ui.works).Count; $q = @($ui.workQueue).Count + @($ui.swapReq).Count
    if ($n) { return "$(@($ui.works)[0].Title)$(if ($n -gt 1) { " và $($n - 1) việc nữa" }) (chạy nền$(if ($q) { ", $q việc chờ" }))" }
    if ($q) { return "Đang chờ n8n / hàng chờ: $q việc" }
    $n = @($ui.packList | Where-Object { $_.Status -eq 'Đang đổi content' }).Count
    if ($n) { return "Đang đổi content $n bài (chạy nền)" }
    if ($ui.gen) { return 'Đang tạo bài (chạy nền)' }
}
function Update-MiniBird {
    if (-not $ui.mini) { return }
    $text = Get-BackgroundText
    if ($text) {
        if (-not $ui.mini.Visible) { $ui.mini.Visible = $true; $ui.mini.Tag.Timer.Start(); $ui.miniText.Visible = $true }
        $ui.miniText.Text = $text
    } elseif ($ui.mini.Visible) { $ui.mini.Tag.Timer.Stop(); $ui.mini.Visible = $false; $ui.miniText.Visible = $false }
}

# Màn khởi động: bấm icon là hiện ngay logo K-Global vỗ cánh, tắt khi app sẵn sàng.
# Chạy ở luồng riêng nên vẫn chuyển động trong lúc app nạp mã và đồng bộ. Tự đứng một mình (chưa có gì khác được nạp).
$script:SplashBody = {
    param($sync, $appDir)
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        . (Join-Path $appDir 'src\Theme.ps1')
        . (Join-Path $appDir 'src\UI.Loading.ps1')
        $bird = Get-BirdCached (Join-Path $appDir 'assets\logo-kglobal.png') 380 (Join-Path $env:LOCALAPPDATA 'SmockPoster\cache')
        $red = [Drawing.Color]::FromArgb(190, 32, 46)
        $f = New-Object Windows.Forms.Form
        $f.FormBorderStyle = 'None'; $f.StartPosition = 'CenterScreen'; $f.ShowInTaskbar = $false; $f.TopMost = $true
        $f.BackColor = [Drawing.Color]::White; $f.Size = '560,420'
        [Windows.Forms.Form].GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($f, $true, $null)
        $st = @{ Phase = 0.0; Bar = 0.0 }
        $f.Add_Paint({ param($s, $e)
            $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'; $w = $s.ClientSize.Width
            Write-Bird $g $bird ([int](($w - $bird.W) / 2)) 28 $st.Phase
            $c = New-Object Drawing.StringFormat; $c.Alignment = 'Center'
            $big = New-Object Drawing.Font('Segoe UI Semibold', 20); $mid = New-Object Drawing.Font('Segoe UI', 10.5); $br = New-Object Drawing.SolidBrush($red); $gr = New-Object Drawing.SolidBrush([Drawing.Color]::Gray)
            $y = $bird.H + 50
            $g.DrawString('SmockPoster', $big, $br, (New-Object Drawing.RectangleF(0, $y, $w, 40)), $c)
            $g.DrawString('Quản trị bài đăng K-Embroidery', $mid, $gr, (New-Object Drawing.RectangleF(0, ($y + 42), $w, 24)), $c)
            $g.DrawString($sync.Text, $mid, $gr, (New-Object Drawing.RectangleF(0, ($s.ClientSize.Height - 54), $w, 24)), $c)
            # thanh chạy qua lại
            $bw = 120; $x = [int](($w - 240) / 2 + (240 - $bw) * (0.5 + 0.5 * [Math]::Sin($st.Bar)))
            $track = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(238, 238, 238)); $g.FillRectangle($track, [int](($w - 240) / 2), ($s.ClientSize.Height - 24), 240, 4)
            $g.FillRectangle($br, $x, ($s.ClientSize.Height - 24), $bw, 4)
            $pen = New-Object Drawing.Pen($red, 2); $g.DrawRectangle($pen, 1, 1, ($w - 3), ($s.ClientSize.Height - 3))
            $big.Dispose(); $mid.Dispose(); $br.Dispose(); $gr.Dispose(); $track.Dispose(); $pen.Dispose(); $c.Dispose() })
        $t = New-Object Windows.Forms.Timer; $t.Interval = 35
        $t.Add_Tick({ if ($sync.Stop) { $t.Stop(); $f.Close(); return }; $st.Phase += 0.28; $st.Bar += 0.11; $f.Invalidate() })
        $f.Add_Shown({ $sync.Shown = $true; $t.Start() })
        [Windows.Forms.Application]::Run($f)
    } catch { $sync.Error = "$_" }
    $sync.Closed = $true
}
function Start-Splash([string]$AppDir) {
    $sync = [hashtable]::Synchronized(@{ Text = 'Đang khởi động…'; Stop = $false; Shown = $false; Closed = $false; Error = ''; Started = [DateTime]::UtcNow })
    $rs = [runspacefactory]::CreateRunspace(); $rs.ApartmentState = 'STA'; $rs.ThreadOptions = 'ReuseThread'; $rs.Open()
    $ps = [powershell]::Create(); $ps.Runspace = $rs
    $null = $ps.AddScript($script:SplashBody.ToString()).AddArgument($sync).AddArgument($AppDir)
    $null = $ps.BeginInvoke()
    $script:Splash = @{ Sync = $sync; Shell = $ps; Runspace = $rs }
}
function Set-SplashText([string]$Text) { if ($script:Splash) { $script:Splash.Sync.Text = $Text } }
# Hiện tối thiểu $MinMs để khỏi chớp
function Stop-Splash([int]$MinMs = 1500) {
    if (-not $script:Splash) { return }
    $s = $script:Splash.Sync
    while (([DateTime]::UtcNow - $s.Started).TotalMilliseconds -lt $MinMs -and -not $s.Closed) { Start-Sleep -Milliseconds 50 }
    $s.Stop = $true
    $sw = [Diagnostics.Stopwatch]::StartNew(); while (-not $s.Closed -and $sw.ElapsedMilliseconds -lt 2000) { Start-Sleep -Milliseconds 30 }
    try { $script:Splash.Shell.Dispose(); $script:Splash.Runspace.Dispose() } catch { }
    $script:Splash = $null
}

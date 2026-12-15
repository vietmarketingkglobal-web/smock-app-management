# Màn chờ: con chim K-Global vỗ cánh. Cắt logo thành thân + 2 cánh, co giãn cánh quanh khớp.
$script:Bird = $null
function New-BirdLayers([string]$Logo, [int]$Width = 340) {
    $src = Get-ImageFile $Logo
    $k = $Width / 2000.0; $h = [int](935 * $k)
    $up = [float[]](560,200, 758,204, 826,276, 853,554, 760,574, 700,584, 690,582, 662,562, 632,354, 562,254)
    $low = [float[]](642,642, 760,624, 842,613, 925,795, 887,912, 664,932, 722,800, 706,768, 666,720)
    $path = { param($pts) $p = New-Object Drawing.Drawing2D.GraphicsPath
        $p.AddPolygon([Drawing.PointF[]]@(for ($i = 0; $i -lt $pts.Count; $i += 2) { New-Object Drawing.PointF(($pts[$i] * $k), ($pts[$i + 1] * $k)) })); $p }
    $pu = & $path $up; $pl = & $path $low
    $layer = { param($keep, $drop)
        $b = New-Object Drawing.Bitmap($Width, $h); $g = [Drawing.Graphics]::FromImage($b); $g.InterpolationMode = 'HighQualityBicubic'
        if ($keep) { $g.SetClip($keep) }; foreach ($d in $drop) { $g.SetClip($d, 'Exclude') }
        $g.DrawImage($src, (New-Object Drawing.Rectangle(0, 0, $Width, $h)), 0, 0, 2000, 935, 'Pixel'); $g.Dispose(); $b }
    $r = @{ Body = (& $layer $null @($pu, $pl)); Up = (& $layer $pu @()); Low = (& $layer $pl @()); K = $k; W = $Width; H = $h }
    $src.Dispose(); $r
}
# Lần đầu cắt từ logo rồi lưu lại; các lần sau nạp thẳng 3 lớp ảnh nhỏ để màn khởi động hiện nhanh
function Get-BirdCached([string]$Logo, [int]$Width, [string]$CacheDir) {
    $k = $Width / 2000.0; $h = [int](935 * $k)
    $names = 'Body', 'Up', 'Low'; $files = @{}; foreach ($n in $names) { $files[$n] = Join-Path $CacheDir "bird-$Width-$n.png" }
    if (@($names | Where-Object { -not (Test-Path -LiteralPath $files[$_]) }).Count -eq 0) {
        try { $r = @{ K = $k; W = $Width; H = $h }; foreach ($n in $names) { $r[$n] = Get-ImageFile $files[$n] }; return $r } catch { }
    }
    $r = New-BirdLayers $Logo $Width
    try { $null = New-Item -ItemType Directory -Force $CacheDir; foreach ($n in $names) { $r[$n].Save($files[$n], [Drawing.Imaging.ImageFormat]::Png) } } catch { }
    $r
}
# Phase tính bằng radian. Cánh co lại gần thân rồi dang ra, cả người nhấp nhô.
function Write-Bird($G, $Bird, [int]$X, [int]$Y, [double]$Phase) {
    $s = [float](0.45 + 0.65 * (1 + [Math]::Cos($Phase)) / 2)
    $bob = [float](7 * [Math]::Sin($Phase))
    $state = $G.Save(); $G.InterpolationMode = 'Bilinear'; $G.TranslateTransform($X, $Y + $bob)
    foreach ($w in @(@($Bird.Up, 566), @($Bird.Low, 630))) {
        $pivot = [float]($w[1] * $Bird.K); $st = $G.Save()
        $G.TranslateTransform(0, $pivot); $G.ScaleTransform(1, $s); $G.TranslateTransform(0, -$pivot)
        $G.DrawImage($w[0], 0, 0, $Bird.W, $Bird.H); $G.Restore($st)
    }
    $G.DrawImage($Bird.Body, 0, 0, $Bird.W, $Bird.H); $G.Restore($state)
}
# Tấm phủ lên một vùng; hiện bằng Show-Loading, ẩn bằng Hide-Loading
function New-LoadingPanel($Parent) {
    if (-not $script:Bird) { $script:Bird = New-BirdLayers (Join-Path $script:AppDir 'assets\logo-kglobal.png') }
    $p = New-Object Windows.Forms.Panel; $p.BackColor = [Drawing.Color]::White; $p.Visible = $false
    [Windows.Forms.Panel].GetProperty('DoubleBuffered', [Reflection.BindingFlags]'Instance,NonPublic').SetValue($p, $true, $null)
    $p.Bounds = $Parent.ClientRectangle; $p.Anchor = 'Top,Bottom,Left,Right'; $Parent.Controls.Add($p)
    $t = New-Object Windows.Forms.Timer; $t.Interval = 40
    $p.Tag = @{ Text = ''; Phase = 0.0; Timer = $t }
    $t.Tag = $p
    $t.Add_Tick({ $q = $this.Tag; $q.Tag.Phase += 0.28; $q.Invalidate() })
    $p.Add_Paint({ param($s, $e)
        $g = $e.Graphics; $b = $script:Bird
        $x = [int](($s.ClientSize.Width - $b.W) / 2); $y = [int][Math]::Max(10, ($s.ClientSize.Height - $b.H - 90) / 2)
        Write-Bird $g $b $x $y $s.Tag.Phase
        $f = New-Object Drawing.Font('Segoe UI Semibold', 11.5); $fmt = New-Object Drawing.StringFormat; $fmt.Alignment = 'Center'
        $br = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(190, 32, 46))
        $g.DrawString($s.Tag.Text, $f, $br, (New-Object Drawing.RectangleF(10, ($y + $b.H + 24), ($s.ClientSize.Width - 20), 90)), $fmt)
        $f.Dispose(); $br.Dispose(); $fmt.Dispose() })
    $p
}
function Show-Loading($Panel, [string]$Text) {
    if (-not $Panel -or $Panel.IsDisposed) { return }
    $Panel.Tag.Text = $Text
    if (-not $Panel.Visible) { $Panel.Bounds = $Panel.Parent.ClientRectangle; $Panel.Visible = $true; $Panel.BringToFront(); $Panel.Tag.Timer.Start() }
}
function Hide-Loading($Panel) { if ($Panel -and -not $Panel.IsDisposed -and $Panel.Visible) { $Panel.Tag.Timer.Stop(); $Panel.Visible = $false } }
# Bài đang chọn có việc đang xử lý thì phủ màn chờ
function Get-BusyText($Folder, [string]$Status) {
    if ($Folder -and $Status -eq 'Đang đổi content') { return "Đang đổi content…`nn8n tải ảnh mới và làm lại (vài phút)" }
    # Copilot viết caption không phủ màn chờ: ảnh và caption nguồn đã xem được
    $w = if ($Folder) { Get-WorkFor $Folder }; if ($w -and $w.Title -notlike 'Copilot*') { return "$($w.Title)…" }
}
function Update-Loading {
    if (-not $ui.loadPane -or $ui.requesting) { return }
    $p = Get-Pack
    $text = if ($p) { Get-BusyText $p.Folder $p.Status }
    if ($text) { Show-Loading $ui.loadPane $text } else { Hide-Loading $ui.loadPane }
}

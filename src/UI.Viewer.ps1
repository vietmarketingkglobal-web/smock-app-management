# Cửa sổ xem ảnh: lăn chuột phóng to / thu nhỏ, kéo để di chuyển, tạo lại đúng ảnh đang xem
function Open-ImageViewer([string]$Path) {
    $f = New-Object Windows.Forms.Form; $f.Text = 'Xem ảnh'; $f.StartPosition = 'CenterParent'; $f.Size = '1000,820'; $f.MinimumSize = '700,500'; $f.KeyPreview = $true
    if ($ui.form) { $f.Icon = $ui.form.Icon }
    $canvas = New-Object Windows.Forms.PictureBox; $canvas.Dock = 'Fill'; $canvas.BackColor = [Drawing.Color]::FromArgb(40, 40, 40)
    $bar = New-Bar; $bar.Dock = 'Top'
    $info = New-Object Windows.Forms.Label; $info.Dock = 'Bottom'; $info.Height = 28; $info.TextAlign = 'MiddleLeft'
    $script:v = @{ Form = $f; Canvas = $canvas; Info = $info; Path = $Path; Img = $null; Zoom = 1.0; Fit = $true; X = 0.0; Y = 0.0; Drag = $null; Original = $false; Busy = $null }
    $bar.Controls.AddRange(@(
        (New-ViewerButton '◀' { Step-Viewer -1 }), (New-ViewerButton '▶' { Step-Viewer 1 }),
        (New-ViewerButton '−' { Set-ViewerZoom 0.8 }), (New-ViewerButton '+' { Set-ViewerZoom 1.25 }),
        (New-ViewerButton 'Vừa khung' { $script:v.Fit = $true; $script:v.Canvas.Invalidate() }),
        (New-ViewerButton '100%' { Set-ViewerActual }),
        (New-ViewerButton '↻ Tạo lại ảnh này' { Start-ImageRedo $script:v.Path; $script:v.Busy = @{ Path = $script:v.Path; Time = (Get-Item -LiteralPath $script:v.Path).LastWriteTimeUtc }; $script:v.Info.Text = 'Đang tạo lại trên KE Studio (khoảng 1 phút)…' }),
        (New-ViewerButton 'Khôi phục bản trước' { if (Get-WorkFor (Split-Path (Split-Path $script:v.Path))) { throw 'Ảnh của bài này đang được tạo lại, chờ xong đã.' }; Restore-PreviousImage $script:v.Path; Show-ViewerImage; Update-Preview }),
        (New-ViewerButton 'Ảnh gốc ⇄' { $script:v.Original = -not $script:v.Original; Show-ViewerImage })
    ))
    $canvas.Add_Paint({ param($s, $e)
        $v = $script:v; if (-not $v.Img) { return }
        if ($v.Fit) { $v.Zoom = [Math]::Min($s.ClientSize.Width / $v.Img.Width, $s.ClientSize.Height / $v.Img.Height); $v.X = ($s.ClientSize.Width - $v.Img.Width * $v.Zoom) / 2; $v.Y = ($s.ClientSize.Height - $v.Img.Height * $v.Zoom) / 2 }
        $e.Graphics.InterpolationMode = 'HighQualityBicubic'
        $e.Graphics.DrawImage($v.Img, [single]$v.X, [single]$v.Y, [single]($v.Img.Width * $v.Zoom), [single]($v.Img.Height * $v.Zoom)) })
    $canvas.Add_Resize({ $this.Invalidate() })
    $canvas.Add_MouseDown({ param($s, $e) if ($e.Button -eq 'Left') { $script:v.Drag = $e.Location } })
    $canvas.Add_MouseMove({ param($s, $e) $v = $script:v; if ($v.Drag) { $v.Fit = $false; $v.X += $e.X - $v.Drag.X; $v.Y += $e.Y - $v.Drag.Y; $v.Drag = $e.Location; $s.Invalidate() } })
    $canvas.Add_MouseUp({ $script:v.Drag = $null })
    $canvas.Add_DoubleClick({ if ($script:v.Fit) { Set-ViewerActual } else { $script:v.Fit = $true; $script:v.Canvas.Invalidate() } })
    $f.Add_MouseWheel({ param($s, $e)
        $p = $script:v.Canvas.PointToClient([Windows.Forms.Cursor]::Position)
        Set-ViewerZoom $(if ($e.Delta -gt 0) { 1.2 } else { 1 / 1.2 }) $p })
    $f.Add_KeyDown({ param($s, $e) if ($e.KeyCode -eq 'Escape') { $s.Close() } })
    $timer = New-Object Windows.Forms.Timer; $timer.Interval = 700
    $timer.Add_Tick({ $v = $script:v
        if (-not $v.Busy -or (Get-WorkFor (Split-Path (Split-Path $v.Busy.Path)))) { return }
        $ok = (Test-Path -LiteralPath $v.Busy.Path) -and (Get-Item -LiteralPath $v.Busy.Path).LastWriteTimeUtc -ne $v.Busy.Time
        $same = $v.Busy.Path -eq $v.Path; $v.Busy = $null
        if ($ok -and $same) { $v.Original = $false; Show-ViewerImage }
        $v.Info.Text = if ($ok) { 'Đã tạo lại xong. Chưa ưng thì bấm tạo lại nữa, hoặc "Khôi phục bản trước".' } else { 'Tạo lại KHÔNG thành công, ảnh cũ giữ nguyên. Bấm thử lại.' } })
    $f.Controls.Add($canvas); $f.Controls.Add($bar); $f.Controls.Add($info)
    try { Show-ViewerImage; $timer.Start(); $null = $f.ShowDialog() }
    finally { $timer.Dispose(); if ($script:v.Img) { $script:v.Img.Dispose() }; $f.Dispose() }
}
function New-ViewerButton([string]$Text, [scriptblock]$OnClick) {
    $b = New-Object Windows.Forms.Button; $b.Text = $Text; $b.AutoSize = $true; $b.AutoSizeMode = 'GrowAndShrink'; $b.Padding = '8,3,8,3'; $b.Tag = $OnClick
    $b.Add_Click({ try { & $this.Tag } catch { $script:v.Info.Text = $_.Exception.Message } })
    $b
}
function Show-ViewerImage {
    $v = $script:v
    $file = if ($v.Original) { @(Get-SourceImages $v.Path)[0] } else { $v.Path }
    $img = Get-ImageFile $file
    if ($v.Img) { $v.Img.Dispose() }
    $v.Img = $img; $v.Fit = $true
    $all = @(Get-PackageImages (Split-Path (Split-Path $v.Path)))
    $v.Form.Text = "$(if ($v.Original) { 'ẢNH GỐC của ' })$(Split-Path $v.Path -Leaf) · $([array]::IndexOf($all, $v.Path) + 1)/$($all.Count) · $($img.Width)×$($img.Height)"
    $v.Info.Text = 'Lăn chuột: phóng to / thu nhỏ · kéo: di chuyển · bấm đúp: vừa khung ⇄ 100% · Esc: đóng'
    $v.Canvas.Invalidate()
}
function Step-Viewer([int]$By) {
    $v = $script:v; $all = @(Get-PackageImages (Split-Path (Split-Path $v.Path))); if (-not $all.Count) { return }
    $i = ([array]::IndexOf($all, $v.Path) + $By + $all.Count) % $all.Count
    $v.Path = $all[$i]; $v.Original = $false; Show-ViewerImage
}
# Phóng quanh điểm đang trỏ
function Set-ViewerZoom([double]$Factor, $At) {
    $v = $script:v; if (-not $v.Img) { return }
    if (-not $At) { $At = New-Object Drawing.Point([int]($v.Canvas.ClientSize.Width / 2), [int]($v.Canvas.ClientSize.Height / 2)) }
    $z = [Math]::Max(0.05, [Math]::Min(8.0, $v.Zoom * $Factor)); $k = $z / $v.Zoom
    $v.X = $At.X - ($At.X - $v.X) * $k; $v.Y = $At.Y - ($At.Y - $v.Y) * $k; $v.Zoom = $z; $v.Fit = $false; $v.Canvas.Invalidate()
}
function Set-ViewerActual { $v = $script:v; $v.Fit = $false; Set-ViewerZoom (1.0 / $v.Zoom) }
function Start-ImageRedo([string]$Image) {
    $pack = Split-Path (Split-Path $Image)
    Start-Work "Tạo lại ảnh $(Split-Path $Image -Leaf) của $(Split-Path $pack -Leaf)" 'node.exe' (Get-RedoArguments $ui.paths.Remake $Image) $pack
}

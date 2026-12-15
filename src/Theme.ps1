# Nhận diện K-Global: icon cửa sổ/thanh tác vụ, dải đầu trang, nền trắng có logo chìm, nút viền đỏ.
$script:Red = [Drawing.Color]::FromArgb(190, 32, 46)

function Get-ImageFile([string]$Path) { [Drawing.Image]::FromStream((New-Object IO.MemoryStream(, [IO.File]::ReadAllBytes($Path)))) }

# Để thanh tác vụ dùng icon của app thay vì icon PowerShell
function Set-AppId {
    if (-not ('SmockPoster.Shell' -as [type])) {
        Add-Type -Namespace SmockPoster -Name Shell -MemberDefinition '[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);'
    }
    $null = [SmockPoster.Shell]::SetCurrentProcessExplicitAppUserModelID('KGlobal.SmockPoster')
}

function Set-ControlTheme($Parent) {
    foreach ($c in $Parent.Controls) {
        if ($c -is [Windows.Forms.Button]) {
            $c.FlatStyle = 'Flat'; $c.BackColor = [Drawing.Color]::White; $c.ForeColor = $script:Red
            $c.FlatAppearance.BorderColor = $script:Red; $c.FlatAppearance.MouseOverBackColor = [Drawing.Color]::FromArgb(250, 232, 234)
        }
        elseif ($c -is [Windows.Forms.TabPage]) { $c.UseVisualStyleBackColor = $false; $c.BackColor = [Drawing.Color]::White }
        elseif ($c -is [Windows.Forms.DataGridView]) {
            $c.DefaultCellStyle.SelectionBackColor = $script:Red; $c.DefaultCellStyle.SelectionForeColor = [Drawing.Color]::White
            $c.Add_Paint({ param($s, $e)   # logo chìm ở giữa bảng
                $w = $script:Watermark; if (-not $w) { return }
                $k = [Math]::Min(1.0, [Math]::Min($s.ClientSize.Width * 0.8 / $w.Width, $s.ClientSize.Height * 0.7 / $w.Height))
                if ($k -le 0) { return }
                $cw = [int]($w.Width * $k); $ch = [int]($w.Height * $k)
                $e.Graphics.DrawImage($w, [int](($s.ClientSize.Width - $cw) / 2), [int](($s.ClientSize.Height - $ch) / 2), $cw, $ch) })
            $c.Add_Resize({ $this.Invalidate() }); $c.Add_Scroll({ $this.Invalidate() })
        }
        elseif ($c -is [Windows.Forms.FlowLayoutPanel] -and $c.AutoScroll) { $c.BackgroundImage = $script:Watermark; $c.BackgroundImageLayout = 'Zoom' }
        if ($c.Controls.Count) { Set-ControlTheme $c }
    }
}

function Set-Branding($Form, [string]$AppDir) {
    $assets = Join-Path $AppDir 'assets'
    $ico = Join-Path $assets 'app.ico'
    if (Test-Path -LiteralPath $ico) { Set-AppId; $Form.Icon = New-Object Drawing.Icon($ico) }
    $wm = Join-Path $assets 'watermark.png'; $script:Watermark = if (Test-Path -LiteralPath $wm) { Get-ImageFile $wm }
    $Form.BackColor = [Drawing.Color]::White
    Set-ControlTheme $Form

    $banner = Join-Path $assets 'banner.png'
    $head = New-Object Windows.Forms.Panel; $head.Dock = 'Top'; $head.Height = 88; $head.BackColor = [Drawing.Color]::White
    $line = New-Object Windows.Forms.Panel; $line.Dock = 'Bottom'; $line.Height = 3; $line.BackColor = $script:Red
    $title = New-Object Windows.Forms.Label; $title.Dock = 'Fill'; $title.TextAlign = 'MiddleLeft'; $title.Text = 'SmockPoster · quản trị bài đăng K-Embroidery'
    $title.Font = New-Object Drawing.Font('Segoe UI Semibold', 13); $title.ForeColor = $script:Red; $title.AutoEllipsis = $true; $title.Padding = '8,0,0,0'
    $head.Controls.Add($title)
    if (Test-Path -LiteralPath $banner) {
        $pb = New-Object Windows.Forms.PictureBox; $pb.Dock = 'Left'; $pb.Width = 130; $pb.SizeMode = 'Zoom'; $pb.Padding = '12,10,6,12'; $pb.Image = Get-ImageFile $banner
        $head.Controls.Add($pb)
    }
    $head.Controls.Add($line)
    $Form.Controls.Add($head); $head.SendToBack()
}

# Lối tắt ngoài màn hình có logo (chạy tay khi chuyển thư mục app)
function New-DesktopShortcut([string]$AppDir) {
    $w = New-Object -ComObject WScript.Shell
    $l = $w.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'SmockPoster.lnk'))
    $l.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $l.Arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$(Join-Path $AppDir 'SmockPoster.ps1')`""
    $l.WorkingDirectory = $AppDir; $l.IconLocation = "$(Join-Path $AppDir 'assets\app.ico'),0"; $l.WindowStyle = 7
    $l.Save()
}

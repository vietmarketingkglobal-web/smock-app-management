# Bộ chuẩn hoá profile: dữ liệu từng hồ sơ, ảnh bìa theo khung có sẵn, danh sách bước.
$script:KitSteps = @(
    [pscustomobject]@{ Id = 'avatar';  Name = 'Ảnh đại diện'; Url = 'https://www.facebook.com/me';                               Field = 'Avatar';  IsFile = $true }
    [pscustomobject]@{ Id = 'cover';   Name = 'Ảnh bìa';      Url = 'https://www.facebook.com/me';                               Field = 'Cover';   IsFile = $true }
    [pscustomobject]@{ Id = 'bio';     Name = 'Tiểu sử';      Url = 'https://www.facebook.com/me';                               Field = 'Bio';     IsFile = $false }
    [pscustomobject]@{ Id = 'address'; Name = 'Nơi sống';     Url = 'https://www.facebook.com/me/about_places';                  Field = 'Address'; IsFile = $false }
    [pscustomobject]@{ Id = 'work';    Name = 'Công việc';    Url = 'https://www.facebook.com/me/about_work_and_education';      Field = 'Work';    IsFile = $false }
    [pscustomobject]@{ Id = 'links';   Name = 'Liên hệ / web'; Url = 'https://www.facebook.com/me/about_contact_and_basic_info'; Field = 'Link';    IsFile = $false }
)
$script:BioDefault = 'Sales at K-Embroidery | Hand-smocked kidswear 🧵 WhatsApp +84 855 555 490'

function Get-Kits([string]$DataDir) { @(Read-Json (Join-Path $DataDir 'kits.json') | ForEach-Object { $_ } | Where-Object { $_ -and $_.Key }) }
function Save-Kits($Kits, [string]$DataDir) { Save-Json (Join-Path $DataDir 'kits.json') @($Kits) }
function New-Kit([string]$Key, [string]$ProfileName) {
    [pscustomobject]@{ Key = $Key; SmockName = ($ProfileName -replace '^(?i)SM\d\d\s*[-–]?\s*', ''); Avatar = ''; Cover = ''
        Bio = $script:BioDefault; Address = ''; Work = 'K-Embroidery Factory'; Link = 'https://k-embroidery.com'; Done = @() }
}
function Test-Kit($Kit) {
    $w = @()
    if ($Kit.Bio.Length -gt 101) { $w += "Tiểu sử dài $($Kit.Bio.Length)/101 ký tự" }
    foreach ($m in [regex]::Matches($Kit.Bio, '\+?\d[\d .\-]{8,}\d')) { if (($m.Value -replace '\D', '') -ne '84855555490') { $w += "Tiểu sử có số khác số chung: $($m.Value)" } }
    $w
}
function Get-NextKitStep($Kit) { $script:KitSteps | Where-Object { @($Kit.Done) -notcontains $_.Id } | Select-Object -First 1 }
function Set-KitStepDone($Kit, [string]$StepId) { if (@($Kit.Done) -notcontains $StepId) { $Kit.Done = @(@($Kit.Done) + $StepId) } }

# Ảnh bìa theo khung có sẵn (thiet-ke\anh-bia\tao_anh_bia.py). Trả đường dẫn bản 1640x624.
function New-Cover($Kit, [string]$Script, [string]$OutDir) {
    if (-not (Test-Path -LiteralPath $Script)) { throw "Không thấy script ảnh bìa: $Script" }
    if (-not $Kit.Avatar -or -not (Test-Path -LiteralPath $Kit.Avatar)) { throw "Hồ sơ $($Kit.Key) chưa có file ảnh đại diện." }
    $first = ($Kit.SmockName.Trim() -split '\s+')[0] -replace '"', ''
    if (-not $first) { throw "Hồ sơ $($Kit.Key) chưa có tên smock." }
    New-Item -ItemType Directory -Force $OutDir | Out-Null
    $base = Join-Path $OutDir (($Kit.Key -replace '\W', '_') + '.png')
    $o = & py $Script --ten $first.ToUpper() --avatar $Kit.Avatar --out $base 2>&1
    $big = $base -replace '\.png$', '_1640x624.png'
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $big)) { throw "Tạo ảnh bìa lỗi: $($o -join ' ')" }
    $big
}

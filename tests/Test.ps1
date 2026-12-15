# Kiểm thử với thư mục Chrome giả trong %TEMP%; không đụng dữ liệu Chrome thật.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
. "$root\src\Profiles.ps1"; . "$root\src\Tasks.ps1"
$pass = 0; $fail = 0
function Ok($c, $m) { if ($c) { $script:pass++; "  OK   $m" } else { $script:fail++; "  FAIL $m" } }
function Throws([scriptblock]$b) { try { & $b | Out-Null; $false } catch { $true } }

$t = Join-Path $env:TEMP ("smockposter-test-" + [guid]::NewGuid().ToString('N')); $ud = "$t\User Data"; $dd = "$t\data"
New-Item -ItemType Directory -Force $ud | Out-Null
function Set-State($map, [string[]]$missing = @()) {
    $parts = foreach ($k in $map.Keys) { '"{0}":{{"name":"{1}"}}' -f $k, $map[$k]; if ($missing -notcontains $k) { New-Item -ItemType Directory -Force "$ud\$k" | Out-Null } }
    [IO.File]::WriteAllText("$ud\Local State", '{"profile":{"info_cache":{' + ($parts -join ',') + '}},"x":{"":1}}', (New-Object Text.UTF8Encoding $false))
}
$m = [ordered]@{ 'Default' = 'SM01'; 'Profile 1' = 'Trùng tên'; 'Profile 2' = 'trùng tên'; 'Profile 3' = 'Đã mất'; 'Profile 4' = 'Trang die'
    'Profile 5' = 'VIA-DIE'; 'Profile 6' = 'xDiEx'; 'Profile 7' = 'dIe'; 'Profile 8' = 'd i e'; 'Guest Profile' = 'Guest'; 'System Profile' = 'Sys' }
Set-State $m @('Profile 3')
$p = Get-ChromeProfiles $ud $dd; $keys = @($p.Key)
Ok ($keys -contains 'Default' -and $keys -contains 'Profile 8' -and $keys.Count -eq 4) "lọc đúng: $($keys -join ', ')"
Ok ($keys -notcontains 'Profile 3') 'bỏ hồ sơ đã mất thư mục'
Ok (-not ($keys | Where-Object { $_ -in 'Profile 4', 'Profile 5', 'Profile 6', 'Profile 7' })) 'loại die ở mọi vị trí, mọi cách viết hoa thường'
Ok ($keys -notcontains 'Guest Profile' -and $keys -notcontains 'System Profile') 'bỏ Guest và System'
$dup = @($p | Where-Object { $_.Key -in 'Profile 1', 'Profile 2' })
Ok ($dup[0].Display -match '\[Profile' -and $dup[1].Display -match '\[Profile') 'trùng tên → hiện thêm tên thư mục'
$m['Profile 9'] = 'Hồ sơ mới'; Set-State $m @('Profile 3')
Ok (@((Get-ChromeProfiles $ud $dd).Key) -contains 'Profile 9') 'hồ sơ mới xuất hiện sau khi quét lại'
$before = (Get-FileHash "$ud\Local State").Hash
Set-CustomName 'Default' 'SM01 chính' $dd
Ok ((Resolve-UsableProfile 'Default' $ud $dd).Name -eq 'SM01 chính') 'tên tuỳ chỉnh đọc lại từ profiles.json (như sau khi đóng mở app)'
$child = powershell -NoProfile -Command ". '$root\src\Profiles.ps1'; (Get-ChromeProfiles '$ud' '$dd' | Where-Object Key -eq 'Default').Name.Length"
Ok ([int]$child -eq 'SM01 chính'.Length) 'tiến trình mới vẫn thấy tên tuỳ chỉnh'
Set-CustomName 'Profile 9' 'nick DiE rồi' $dd
Ok (-not (Resolve-UsableProfile 'Profile 9' $ud $dd)) 'tên tuỳ chỉnh có die → bị loại, kể cả ở bước kiểm trước khi chạy'
Set-CustomName 'Profile 4' 'Tên sạch' $dd
Ok (-not (Resolve-UsableProfile 'Profile 4' $ud $dd)) 'tên Chrome gốc có die → đổi tên vẫn bị loại'
Ok ($before -eq (Get-FileHash "$ud\Local State").Hash) 'không ghi vào Local State'
Remove-Item "$ud\Default" -Recurse -Force
Ok (-not (Resolve-UsableProfile 'Default' $ud $dd)) 'hồ sơ mất thư mục sau khi quét → chặn ngay trước khi chạy'

"Edge và loại trừ hồ sơ"
$ed = "$t\Edge"; New-Item -ItemType Directory -Force "$ed\Default", "$ed\Profile 2", "$ud\Default" | Out-Null   # Default Chrome đã bị xoá ở test trên
[IO.File]::WriteAllText("$ed\Local State", '{"profile":{"info_cache":{"Default":{"name":"SM03"},"Profile 2":{"name":"edge DIE"}}}}', (New-Object Text.UTF8Encoding $false))
$e = @(Get-ChromeProfiles $ud $dd $ed)
$sm3 = $e | Where-Object { $_.Key -ceq 'edge:Default' }
Ok ($sm3 -and $sm3.Browser -eq 'Edge' -and $sm3.Name -eq 'SM03' -and $sm3.Display -match 'Edge$') 'quét được hồ sơ Edge, định danh riêng'
Ok (-not ($e | Where-Object { $_.Key -ceq 'edge:Profile 2' })) 'quy tắc die áp cho cả Edge'
Ok (@($e | Where-Object { $_.Dir -eq 'Default' }).Count -eq 2) 'Default của Chrome và Edge cùng tồn tại'
Set-ExcludedKeys @('edge:Default') $dd
Ok (-not (Resolve-UsableProfile 'edge:Default' $ud $dd $ed) -and (Resolve-UsableProfile 'Default' $ud $dd $ed)) 'loại trừ đúng hồ sơ, chặn cả bước kiểm trước khi chạy'
Ok ((@(Get-ChromeProfiles $ud $dd $ed -IncludeExcluded) | Where-Object { $_.Key -ceq 'edge:Default' }).Excluded) 'hộp thoại vẫn thấy hồ sơ đã loại để bật lại'
Set-ExcludedKeys @() $dd
Ok ([bool](Resolve-UsableProfile 'edge:Default' $ud $dd $ed)) 'bỏ loại trừ → dùng lại được'

"Hàng đợi và chia sẻ"
$pk = "$t\K999"; New-Item -ItemType Directory -Force "$pk\remake" | Out-Null
Set-Content "$pk\caption.txt" 'goc' -Encoding utf8; Set-Content "$pk\caption-remake.txt" 'ban moi' -Encoding utf8; Set-Content "$pk\remake\01.jpg" 'x'
$r = Read-PostPackage $pk
Ok ($r.IsRemake -and $r.Caption -eq 'ban moi' -and $r.Images.Count -eq 1) 'gói bài ưu tiên bản remake'
$it = New-QueueItem 'Profile 1' $pk
Ok (Throws { Set-WallPosted $it 'https://evil.com/x' }) 'chỉ nhận link facebook.com'
Set-WallPosted $it 'https://www.facebook.com/x/posts/1'
Save-Queue @($it) $dd; $it = (Get-Queue $dd)[0]
Ok ($it.Status -eq 'Đã đăng tường' -and @($it.Shared).Count -eq 0) 'lưu và đọc lại hàng đợi'
$now = Get-Date
1..5 | ForEach-Object { Add-SharedGroup $it "https://www.facebook.com/groups/$_/" $now $dd }
$s = Get-ShareState $it $now $dd
Ok (-not $s.CanShare -and $s.Wait -ge 147 -and $s.Wait -le 213) "sau 5 group phải nghỉ 3 phút ± 33 giây (còn $($s.Wait)s)"
$later = $now.AddSeconds(214)
6..10 | ForEach-Object { Add-SharedGroup $it "https://www.facebook.com/groups/$_/" $later $dd }
Ok ($it.Status -eq 'Xong' -and (Throws { Add-SharedGroup $it 'https://www.facebook.com/groups/11/' $later $dd })) 'tối đa 10 group mỗi bài'
$it2 = New-QueueItem 'Profile 2' $pk; Set-WallPosted $it2 'https://www.facebook.com/x/posts/2'
Set-ShareBlocked 'Profile 2' $dd
Ok (-not (Get-ShareState $it2 (Get-Date) $dd).CanShare -and (Get-ShareState $it2 (Get-Date).AddDays(1) $dd).CanShare) 'Facebook chặn → khoá hết ngày'
$g = @(ConvertFrom-GroupText "Smocks | https://www.facebook.com/groups/123/?ref=1`nhttps://web.facebook.com/groups/abc`nrác`nSmocks 2 | https://www.facebook.com/groups/123")
Ok ($g.Count -eq 2 -and $g[0].Name -eq 'Smocks' -and $g[1].Name -eq 'abc') 'đọc danh sách group dán vào, bỏ trùng'
Save-Groups 'Profile 1' $g $dd
Ok (@(Get-Groups 'Profile 1' $dd).Count -eq 2) 'lưu group theo hồ sơ'

"Kho bài viết"
. "$root\src\Content.ps1"; . "$root\src\ProfileKit.ps1"
$packs = "$t\packs"; $src = "$t\src"; $repo = "$t\copilot"; New-Item -ItemType Directory -Force $packs, $src, "$repo\inbox\captions", "$repo\outbox\captions", "$repo\done" | Out-Null
Set-Content "$src\a.jpg" 'x'
$dir = New-Package $packs $src "Little dress`nWhatsApp: +84 855 555 229`n👉 https://wa.me/84855555229`nMOQ 15"
Ok ((Get-Packages $packs)[0].Status -eq 'Chờ ảnh') 'gói mới chưa có ảnh remake → Chờ ảnh'
New-Item -ItemType Directory -Force "$dir\remake" | Out-Null; Set-Content "$dir\remake\01.jpg" 'x'; Set-Content "$dir\remake\02.jpg" 'y'
Ok (Throws { New-QueueItem 'Profile 1' $dir }) 'bài chưa duyệt không vào được luồng đăng'
$id = New-CaptionJob $dir $repo
$job = Read-Json "$repo\inbox\captions\$id.json"
Ok ($id -match '^CAP-\d{8}-5\d\d$' -and $job.type -eq 'wall' -and $job.source_caption -notmatch '\d{6}|wa\.me') 'việc gửi Copilot: đúng mã, không kèm số điện thoại / link'
Ok (-not (Receive-Caption $dir $repo)) 'chưa có kết quả thì không đổi trạng thái'
$v = "Title line`n`nBody text here.`n`n#A #B"
[IO.File]::WriteAllText("$repo\done\$id.json", (ConvertTo-Json @{ source_code = (Split-Path $dir -Leaf); variants = @(@{ angle = 'a'; caption = $v }, @{ angle = 'b'; caption = "$v DM us code {{MA_BAI}} now." }) } -Depth 4), (New-Object Text.UTF8Encoding $false))
Ok ((Receive-Caption $dir $repo) -and (Get-Review $dir).Status -eq 'Chờ duyệt') 'nhận kết quả (cả khi n8n đã chuyển sang done)'
$c = @((Get-Review $dir).Variants)[0]
Ok ($c -match '(?s)Body text.*wa\.me/84855555490.*#A #B$' -and @((Get-Review $dir).Variants)[1] -notmatch 'MA_BAI') 'caption ghép đúng cấu trúc: thân bài → liên hệ 490 → hashtag'
Ok (Throws { Approve-Package $dir 'khong co so' }) 'duyệt phải có số WhatsApp chung'
Ok (Throws { Approve-Package $dir "$c K123" }) 'duyệt chặn mã bài nội bộ'
Remove-PackageImage "$dir\remake\02.jpg"
Ok (@(Get-PackageImages $dir).Count -eq 1 -and (Test-Path "$dir\remake\bo\02.jpg")) 'bỏ ảnh: chuyển sang remake\bo, không xoá'
Set-Content "$dir\b.jpg" 'x'
Ok ((Get-SourceImages "$dir\remake\01.jpg") -match 'a\.jpg$') 'tạo lại: lấy đúng ảnh gốc theo số thứ tự'
Set-Content "$dir\remake\map.json" '{"01.jpg":["b.jpg"]}'
Ok ((Get-RedoArguments 'k.mjs' "$dir\remake\01.jpg") -match '--redo ".*01\.jpg" ".*b\.jpg"$') 'tạo lại: ưu tiên map.json, chỉ gửi đúng ảnh gốc đó'
Set-Content "$dir\remake\bo\01_20260101000000000.jpg" 'cu'
Restore-PreviousImage "$dir\remake\01.jpg"
Ok ((Get-Content "$dir\remake\01.jpg") -eq 'cu' -and (Get-PreviousImage "$dir\remake\01.jpg")) 'khôi phục bản trước: đổi chỗ, không mất ảnh nào'
Remove-Item "$dir\b.jpg", "$dir\remake\map.json"
Approve-Package $dir $c
Ok ((New-QueueItem 'Profile 1' $dir).Status -eq 'Chờ đăng' -and (Read-PostPackage $dir).IsRemake) 'đã duyệt → vào luồng, dùng bản remake'
$today = [datetime]'2026-12-05'
$rows = @([pscustomobject]@{A='Ngày'}, [pscustomobject]@{A='2026-12-04';B='07:00';C='SM01';F='đăng tường K100';G='Có';H='Chờ'}, [pscustomobject]@{A='2026-12-05';B='07:00';C='SM03';F='đăng tường K200 (remake CG1)';G='Có';H='Chờ'}, [pscustomobject]@{A='2026-12-05';C='SM01';F='story tim';G='Có';H='Chờ'})
$j = @(ConvertFrom-ScheduleRows $rows $today)
Ok ($j.Count -eq 1 -and $j[0].Code -eq 'K200' -and $j[0].Row -eq 3) 'lịch n8n: lấy đúng bài tường từ hôm nay, đúng số dòng'
New-Item -ItemType Directory -Force "$packs\K200" | Out-Null; Set-Content "$packs\K200\caption.txt" 'x'
$s = Sync-Schedule $j $packs
Ok ($s.New -eq 1 -and (Get-Review "$packs\K200").LichRow -eq 3 -and (Sync-Schedule $j $packs).New -eq 0) 'đồng bộ gói n8n, chạy lại không tạo trùng'

"Đổi content"
$sw = "$t\packs\K300"; New-Item -ItemType Directory -Force "$sw\remake" | Out-Null; Set-Content "$sw\caption.txt" 'cu'; Set-Content "$sw\01.jpg" 'x'; Set-Content "$sw\remake\01.jpg" 'x'
Save-Review $sw (New-Review 'SM01' 9)
Ok ((Throws { Start-ContentSwap $sw { throw 'n8n tắt' } }) -and (Test-Path "$sw\caption.txt") -and (Get-Review $sw).Status -eq 'Chờ caption') 'n8n lỗi → giữ nguyên content cũ'
$null = Start-ContentSwap $sw { param($c, $row) [pscustomobject]@{ row = $row; content = 'CT5'; previous = 'CG1' } }
Ok ((Get-Review $sw).Status -eq 'Đang đổi content' -and -not (Test-Path "$sw\caption.txt") -and @(Get-ChildItem "$sw\bo" -Recurse -Filter caption.txt).Count -eq 1) 'đổi content: cất bản cũ, chờ gói mới'
Ok ((Complete-ContentSwap $sw) -eq 'wait' -and (Throws { Approve-Package $sw $c }) -and (Get-Packages "$t\packs" | Where-Object Code -eq 'K300').Status -eq 'Đang đổi content') 'đang đổi thì chưa duyệt được'
Set-Content "$sw\caption.txt" 'moi'; New-Item -ItemType Directory -Force "$sw\remake" | Out-Null; Set-Content "$sw\remake\01.jpg" 'y'; Set-Content "$sw\remake\map.json" '{}'
Ok ((Complete-ContentSwap $sw) -eq 'done' -and (Get-Review $sw).Status -eq 'Chờ caption' -and -not (Get-Review $sw).TaskId) 'gói mới đủ → Chờ caption, sẵn sàng gửi Copilot'

"Hẹn giờ"
$h0 = Get-Date '2026-12-05 18:00'
$q = @(1..3 | ForEach-Object { [pscustomobject]@{ Code = "K$_"; Status = 'Chờ đăng'; When = '' } })
Set-ItemSchedule $q[0] $h0.AddMinutes(60) $h0; Set-ItemSchedule $q[1] $h0.AddMinutes(61) $h0
Ok ((Throws { Set-ItemSchedule $q[2] $h0.AddMinutes(-5) $h0 }) -and -not (Step-Schedule $q $h0.AddMinutes(59)).Due) 'chưa đến giờ thì không nổ, không hẹn giờ đã qua'
$st = Step-Schedule $q $h0.AddMinutes(62)
Ok ($st.Due.Code -eq 'K1' -and (Step-Schedule $q $h0.AddMinutes(63)).Due.Code -eq 'K2' -and -not (Step-Schedule $q $h0.AddMinutes(64)).Due) 'đến giờ: từng bài một, không nổ lại'
Set-ItemSchedule $q[2] $h0.AddMinutes(10) $h0; $st = Step-Schedule $q $h0.AddMinutes(45)
Ok (-not $st.Due -and @($st.Missed).Count -eq 1 -and $q[2].Missed) 'trễ quá 30 phút → đánh dấu lỡ, không tự mở'

Ok ((Get-Slot '2026-12-05 07:10') -eq 'Khung 1' -and (Get-Slot '2026-12-05 10:20') -eq 'Khung 2' -and (Get-Slot '2026-12-05 19:02') -eq 'Khung 3' -and (Get-Slot '2026-12-05 14:00') -eq 'Khác' -and (Get-Slot '') -eq 'Khác') 'chia đúng 3 khung giờ mặc định'
Save-SlotSettings @(@('07:00','08:30'), @('12:00','13:30'), @('20:00','22:00')) $dd
Ok ((Get-Slot '2026-12-05 12:30') -eq 'Khung 2' -and (Get-SlotSettings $dd)[1][0] -eq '12:00') 'người dùng chỉnh khung giờ, lưu lại'
Ok ((Throws { Save-SlotSettings @(@('07:00','07:10'), @('12:00','13:30'), @('20:00','22:00')) $dd }) -and (Throws { Save-SlotSettings @(@('07:00','10:00'), @('09:00','11:00'), @('20:00','22:00')) $dd })) 'từ chối khung quá ngắn / chồng nhau'
$script:SlotTimes = $script:DefaultSlots
Ok ((Get-GenerateDay (Get-Date '2026-12-05 21:00')) -eq '2026-12-06' -and (Get-GenerateDay (Get-Date '2026-12-06 01:00')) -eq '2026-12-06') 'tối hay quá nửa đêm đều ra đúng "ngày mai"'
$gp = "$t\genpacks"; New-Item -ItemType Directory -Force "$gp\K1\remake", "$gp\K2" | Out-Null
'c' | Set-Content "$gp\K1\caption.txt"; '{}' | Set-Content "$gp\K1\remake\map.json"; 'c' | Set-Content "$gp\K2\caption.txt"
$pr = Get-GenerateProgress @([pscustomobject]@{Date='2026-12-06';Code='K1';Nick='SM01'}, [pscustomobject]@{Date='2026-12-06';Code='K2';Nick='SM02'}, [pscustomobject]@{Date='2026-12-07';Code='K3';Nick='SM01'}) $gp '2026-12-06'
Ok ($pr.Jobs -eq 2 -and $pr.Ready -eq 1 -and -not $pr.Done) 'đếm tiến độ tạo bài'
$a1 = [pscustomobject]@{ Code = 'K9'; Status = 'Chờ đăng'; When = '' }
Ok ((Set-AutoSchedule $a1 '2026-12-05 19:02' $h0) -and $a1.Armed -and -not (Set-AutoSchedule ([pscustomobject]@{ Status = 'Chờ đăng'; When = '' }) '2026-12-05 07:00' $h0)) 'duyệt là tự hẹn đúng giờ lịch; giờ đã qua thì không'

"Chuẩn hoá profile"
$k = New-Kit 'Profile 1' 'SM05 Olivia'
Ok ($k.SmockName -eq 'Olivia' -and -not @(Test-Kit $k).Count -and $k.Bio.Length -le 101) 'mẫu tiểu sử ≤ 101 ký tự, đúng số chung'
$k.Bio = 'x' * 102; Ok (@(Test-Kit $k).Count) 'cảnh báo tiểu sử quá dài'
Set-KitStepDone $k 'avatar'; Save-Kits @($k) $dd
Ok ((Get-NextKitStep (Get-Kits $dd)[0]).Id -eq 'cover') 'lưu tiến độ từng bước'
Add-Type -AssemblyName System.Drawing
$bmp = New-Object Drawing.Bitmap 600, 600; $g2 = [Drawing.Graphics]::FromImage($bmp); $g2.Clear([Drawing.Color]::Pink); $av = "$t\avatar.png"; $bmp.Save($av); $bmp.Dispose()
$k.Avatar = $av
$cover = New-Cover $k (Join-Path (Get-ProjectRoot $root) 'thiet-ke\anh-bia\tao_anh_bia.py') "$t\covers"
$im = [Drawing.Image]::FromFile($cover); Ok ($im.Width -eq 1640 -and $im.Height -eq 624) 'tạo ảnh bìa theo khung có sẵn 1640x624'; $im.Dispose()

"Kết bạn"
. "$root\src\Friends.ps1"
$f = @(ConvertFrom-FriendText "Anna Boutique | kids shop owner, mail a@b.com +1 555 123 4567 | https://web.facebook.com/anna.shop?ref=1`nhttps://www.facebook.com/profile.php?id=100012345`nhttps://www.facebook.com/groups/123`nrác")
Ok ($f.Count -eq 2 -and $f[0].Url -eq 'https://www.facebook.com/anna.shop' -and $f[1].Url -match 'id=100012345$') 'đọc link trang cá nhân, bỏ link group'
Ok ($f[0].Note -notmatch '@|555') 'không lưu email / số điện thoại'
Ok (@(Add-Candidates $f @(ConvertFrom-FriendText 'https://facebook.com/anna.shop')).Count -eq 2) 'bỏ ứng viên trùng'
$repo2 = "$t\copilot2"; New-Item -ItemType Directory -Force "$repo2\inbox", "$repo2\outbox\friends", "$repo2\done" | Out-Null
$fid = New-FriendJob $f $repo2
$raw = [IO.File]::ReadAllText("$repo2\inbox\friends\$fid.json")
Ok ($raw -notmatch 'facebook\.com|@b\.com' -and $f[0].Status -eq 'Đang lọc') 'việc gửi Copilot không kèm link / thông tin liên hệ'
[IO.File]::WriteAllText("$repo2\outbox\friends\$fid.json", (ConvertTo-Json @{ task_id = $fid; kind = 'friends'; items = @(@{ id = $f[0].Id; keep = $true; score = 85; reason = 'shop' }) } -Depth 4), (New-Object Text.UTF8Encoding $false))
Ok ((Receive-FriendResults $f $repo2) -eq 1 -and $f[0].Status -eq 'Đề xuất') 'nhận kết quả lọc'
$many = @(ConvertFrom-FriendText ((1..5 | ForEach-Object { "https://www.facebook.com/user$_" }) -join "`n"))
$n0 = Get-Date '2026-12-05 08:00'
Set-FriendSent $many $many[0] 'Profile 1' $dd 'Đã gửi lời mời' $n0
Ok (Throws { Set-FriendSent $many $many[1] 'Profile 1' $dd 'Đã gửi lời mời' $n0.AddMinutes(5) }) 'cách nhau tối thiểu 20 phút'
Set-FriendSent $many $many[1] 'Profile 1' $dd 'Đã gửi lời mời' $n0.AddMinutes(21); Set-FriendSent $many $many[2] 'Profile 1' $dd 'Chỉ follow' $n0.AddMinutes(45)
Ok (Throws { Set-FriendSent $many $many[3] 'Profile 1' $dd 'Đã gửi lời mời' $n0.AddMinutes(90) }) 'tối đa 3 lời mời mỗi hồ sơ mỗi ngày'
Set-ShareBlocked 'friend:Profile 7' $dd $n0
Ok (-not (Get-FriendState $many 'Profile 7' $dd $n0).CanSend -and -not (Test-ShareBlocked 'Profile 7' $dd $n0)) 'FB chặn kết bạn → khoá riêng kết bạn'

"Màn chờ cho thao tác lâu"
Add-Type -AssemblyName System.Windows.Forms
. "$root\src\Theme.ps1"; . "$root\src\UI.Loading.ps1"; . "$root\src\UI.Busy.ps1"
$w = New-Object Windows.Forms.Form; $w.ShowInTaskbar = $false; $w.Opacity = 0; $w.Size = '600,400'; $w.Show()
function Pump($ms) { $sw = [Diagnostics.Stopwatch]::StartNew(); while ($sw.ElapsedMilliseconds -lt $ms) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 20 } }
$busy = Start-BusyWatch $w $root; $busy.Sync.AnyForeground = $true
$sw = [Diagnostics.Stopwatch]::StartNew(); while (-not $busy.Sync.Ready -and -not $busy.Sync.Error -and $sw.ElapsedMilliseconds -lt 15000) { Pump 100 }
Pump 1800
Ok ($busy.Sync.Ready -and $busy.Sync.Shown -eq 0) "giao diện rảnh thì không phủ $($busy.Sync.Error)"
Start-Sleep -Milliseconds 500; Pump 600
Ok ($busy.Sync.Shown -eq 0) 'thao tác dưới 1 giây thì không phủ'
Start-Sleep -Milliseconds 2200
Ok ($busy.Sync.Shown -eq 1) "giao diện đứng quá 1 giây thì hiện chim $($busy.Sync.Error)"
Stop-BusyWatch; $w.Close()
"Chia đôi màn hình"
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
. "$root\src\UI.Snap.ps1"
$sb = Get-SplitBounds (New-Object Drawing.Rectangle(0, 0, 1920, 1040))
Ok ($sb.App.Width -eq 960 -and $sb.Browser.X -eq 960 -and $sb.Browser.Width -eq 960) 'màn 1920 chia đúng hai nửa'
$sb = Get-SplitBounds (New-Object Drawing.Rectangle(0, 0, 1366, 728))
Ok ($sb.App.Width -eq 760 -and $sb.Browser.Width -eq 606) 'màn nhỏ giữ bề rộng tối thiểu của app'
Ok (Get-SnapEnabled "$t\snapdata") 'chia đôi bật sẵn'
New-Item -ItemType Directory -Force "$t\snapdata" | Out-Null; Set-SnapEnabled $false "$t\snapdata"
Ok (-not (Get-SnapEnabled "$t\snapdata")) 'tắt được và nhớ lựa chọn'
"Chọn hồ sơ thì chọn đúng bài"
function New-Q($id, $key, $when, $status) { [pscustomobject]@{ Id = $id; ProfileKey = $key; When = $when; Status = $status } }
$q = @((New-Q a P7 '2026-12-05 17:45' 'Đã đăng tường'), (New-Q b P1 '2026-12-05 17:46' 'Chờ đăng'), (New-Q c P1 '2026-12-05 20:47' 'Chờ đăng'), (New-Q d P1 '2026-12-06 06:30' 'Chờ đăng'))
$at = Get-Date '2026-12-05 22:00'
Ok ((Get-ProfileItem $q 'P1' $at).Id -eq 'd') 'ưu tiên bài chờ sắp tới của hồ sơ'
Ok ((Get-ProfileItem $q 'P1' (Get-Date '2026-12-07')).Id -eq 'd' -and (Get-ProfileItem $q 'P7' $at).Id -eq 'a') 'không còn bài sắp tới thì lấy bài gần nhất của chính hồ sơ đó'
Ok ($null -eq (Get-ProfileItem $q 'P2' $at)) 'hồ sơ chưa có bài thì không chọn bài của nick khác'
"Dời bài chưa duyệt sang khung sau"
. "$root\src\Rollover.ps1"
$script:SlotTimes = $script:DefaultSlots
$rp = "$t\roll"; New-Item -ItemType Directory -Force $rp | Out-Null
function New-RollPack($code, $nick, $when, $status) {
    $dir = "$rp\$code"; New-Item -ItemType Directory -Force $dir | Out-Null
    $r = New-Review $nick 5; $r.Status = $status; Set-ReviewValue $r 'When' $when; Save-Review $dir $r
    [pscustomobject]@{ Code = $code; Folder = $dir; Status = $status; Nick = $nick; Review = $r }
}
$now = Get-Date '2026-12-06 12:00'
$a = New-RollPack 'R1' 'SM01' '2026-12-06 06:30' 'Chờ duyệt'
$b = New-RollPack 'R2' 'SM01' '2026-12-06 09:30' 'Chờ caption'
$c = New-RollPack 'R3' 'SM01' '2026-12-06 19:30' 'Chờ duyệt'
$e = New-RollPack 'R4' 'SM02' '2026-12-06 06:30' 'Đã duyệt'
$f = New-RollPack 'R5' 'SM02' '2026-12-06 06:40' 'Bỏ'
$mv = @(Step-Rollover @($a, $b, $c, $e, $f) $now)
Ok ($mv.Count -eq 2 -and $c.Review.When -eq '2026-12-06 19:30') 'chỉ dời bài chưa duyệt đã lỡ khung, không đụng bài đã duyệt, đã bỏ, hoặc khung chưa tới'
Ok ($a.Review.When -match '^2026-12-07 (06|07):' -and $b.Review.When -match '^2026-12-07 (09|10):') 'dời sang ngày sau khi khung tối còn bài của nick'
Ok ((Get-Review $a.Folder).OrigWhen -eq '2026-12-06 06:30' -and $e.Review.When -eq '2026-12-06 06:30') 'giữ giờ gốc, bài đã duyệt không đổi'
Ok (@(Step-Rollover @($a, $b, $c, $e, $f) $now).Count -eq 0) 'chạy lại không dời tiếp'
$g = New-RollPack 'R6' 'SM03' '2026-12-06 09:30' 'Chờ duyệt'
$null = Step-Rollover @($g) (Get-Date '2026-12-06 12:00')
Ok ($g.Review.When -match '^2026-12-06 (19|20):') 'khung tối cùng ngày còn trống thì dời vào đó'
Ok ((Get-LateApproveTime '2026-12-06 09:30' (Get-Date '2026-12-06 09:50')) -match '^2026-12-06 (09:5|10:0)' -and (Get-LateApproveTime '2026-12-06 09:30' (Get-Date '2026-12-06 10:50')) -eq '2026-12-06 09:30') 'duyệt trễ khi khung còn thì đăng sau vài phút, hết khung thì giữ nguyên'
"Việc nền song song và dấu hiệu trên hàng"
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
. "$root\src\UI.Effects.ps1"
$script:ui = @{ works = @(); workQueue = @(); swapReq = @(); done = @{}; packList = @(); form = $null; packs = $null }
function Get-Pack { $null }
function Show-Status($a, $b) { }
$pk = [pscustomobject]@{ Folder = 'F1'; Status = 'Chờ duyệt'; Code = 'K1' }
Ok ($null -eq (Get-PackActivity $pk)) 'bài rảnh không có dấu hiệu'
$ui.works = @(@{ Title = 'Tạo lại ảnh 1.jpg của K1'; Select = 'F1' })
Ok ((Get-PackActivity $pk).Kind -eq 'busy' -and (Get-PackActivity $pk).Text -match 'tạo lại ảnh') 'đang tạo lại ảnh → sáng nổi'
$ui.works = @(); $ui.workQueue = @(@{ Title = 'x'; Select = 'F1' })
Ok ((Get-PackActivity $pk).Text -match 'chờ tới lượt') 'đang xếp hàng → báo chờ tới lượt'
$ui.workQueue = @(); $ui.swapReq = @(@{ Folder = 'F1' })
Ok ((Get-PackActivity $pk).Text -match 'đổi content') 'đang xin đổi content → sáng nổi'
$ui.swapReq = @(); Set-PackDone 'F1' 'Ảnh mới xong'
Ok ((Get-PackActivity $pk).Kind -eq 'done') 'xong → đánh dấu cho tới khi bấm vào'
Set-PackDone 'F1' 'Lỗi' $true
Ok ((Get-PackActivity $pk).Kind -eq 'fail') 'lỗi → đánh dấu đỏ'
$ui.done = @{}
$busy = [pscustomobject]@{ Folder = 'F2'; Status = 'Đã gửi Copilot'; Code = 'K2' }
Ok ((Get-PackActivity $busy).Kind -eq 'busy') 'Copilot đang viết → sáng nổi'
. "$root\src\UI.Content.ps1"
$ui.works = @(@{ Title = 'a'; Select = 'F1' }, @{ Title = 'b'; Select = 'F2' }, @{ Title = 'c'; Select = 'F3' })
Ok (-not (Test-CanStartWork @{ Title = 'd'; Select = 'F4' })) 'tối đa 3 việc cùng lúc'
$ui.works = @(@{ Title = 'a'; Select = 'F1' })
Ok ((Test-CanStartWork @{ Title = 'd'; Select = 'F4' }) -and -not (Test-CanStartWork @{ Title = 'e'; Select = 'F1' })) 'khác bài thì chạy song song, cùng bài thì xếp hàng'
$ui.works = @(@{ Title = 'Copilot viết'; Select = 'F1' })
Ok (-not (Test-CanStartWork @{ Title = 'Copilot khác'; Select = 'F9' })) 'Copilot chỉ chạy một việc một lúc'
# webhook bất đồng bộ + đổi content có hoàn tác
$ln = New-Object Net.HttpListener; $ln.Prefixes.Add('http://127.0.0.1:18765/'); $ln.Start()
$a = Start-AsyncWebhook 'http://127.0.0.1:18765/x' @{ a = 1 } 'tok' 20
$ctx = $ln.GetContext(); $buf = [Text.Encoding]::UTF8.GetBytes('{"ok":true,"row":7,"content":"CG9"}'); $ctx.Response.OutputStream.Write($buf, 0, $buf.Length); $ctx.Response.Close()
$sw = [Diagnostics.Stopwatch]::StartNew(); do { $s = Complete-AsyncWebhook $a; Start-Sleep -Milliseconds 50 } until ($s.Done -or $sw.ElapsedMilliseconds -gt 5000)
$ln.Stop()
Ok ($s.Done -and $s.Result.row -eq 7) 'webhook gửi không chờ, lấy kết quả sau'
$bad = Start-AsyncWebhook 'http://127.0.0.1:9/x' @{ a = 1 } 'tok' 20
$thrown = $false; $sw.Restart(); try { do { $s = Complete-AsyncWebhook $bad; Start-Sleep -Milliseconds 50 } until ($s.Done -or $sw.ElapsedMilliseconds -gt 5000) } catch { $thrown = $true }
Ok $thrown 'n8n không chạy → báo lỗi, không treo'
$sp = "$t\swap1"; New-Item -ItemType Directory -Force "$sp\remake" | Out-Null
[IO.File]::WriteAllText("$sp\caption.txt", 'cu', (New-Object Text.UTF8Encoding $false)); [IO.File]::WriteAllText("$sp\remake\1.jpg", 'x')
$rv = New-Review 'SM01' 9; $rv.Status = 'Chờ duyệt'; Save-Review $sp $rv
$req = Begin-ContentSwap $sp
Ok ((Get-Review $sp).Status -eq 'Đang đổi content' -and -not (Test-Path "$sp\caption.txt")) 'bắt đầu đổi: cất content cũ, đánh dấu đang đổi'
$threw = $false; try { $null = Finish-ContentSwap $req $null 'n8n lỗi' } catch { $threw = $true }
Ok ($threw -and (Get-Review $sp).Status -eq 'Chờ duyệt' -and (Test-Path "$sp\caption.txt")) 'n8n lỗi → trả content cũ như chưa đổi'
"Link bài từ clipboard"
Add-Type -AssemblyName System.Windows.Forms
[Windows.Forms.Clipboard]::SetText('https://www.facebook.com/sm04.page/posts/pfbid02abc')
Ok ((Get-ClipboardPostUrl) -match 'pfbid') 'nhận link bài Facebook trong clipboard'
[Windows.Forms.Clipboard]::SetText('https://www.facebook.com/me')
Ok ((Get-ClipboardPostUrl) -eq '') 'link trang cá nhân (không phải bài) thì không lấy'
[Windows.Forms.Clipboard]::SetText('hello')
Ok ((Get-ClipboardPostUrl) -eq '') 'chữ thường thì bỏ qua'
"Duyệt hàng loạt theo khung"
$script:SlotTimes = $script:DefaultSlots
function New-AP($c, $w, $s) { [pscustomobject]@{ Code = $c; Status = $s; Review = [pscustomobject]@{ When = $w } } }
$aps = @((New-AP a '2026-12-07 06:30' 'Chờ duyệt'), (New-AP b '2026-12-07 09:40' 'Chờ duyệt'), (New-AP c '2026-12-07 10:10' 'Chờ duyệt'), (New-AP d '2026-12-07 19:30' 'Chờ duyệt'), (New-AP e '2026-12-07 09:50' 'Đã duyệt'), (New-AP f '2026-12-07 09:55' 'Chờ caption'))
Ok (@(Get-ApproveTargets $aps 0).Count -eq 4) 'đang xem Tất cả → duyệt mọi bài chờ duyệt'
Ok ((@(Get-ApproveTargets $aps 2).Code -join ',') -eq 'b,c') 'đang xem Khung 2 → chỉ duyệt bài Khung 2 đang chờ duyệt'
Ok (@(Get-ApproveTargets $aps 1).Count -eq 1 -and @(Get-ApproveTargets $aps 3).Code -eq 'd') 'Khung 1 và Khung 3 cũng đúng'
. "$root\src\N8nError.ps1"
$fm = Format-N8nError ([pscustomobject]@{ workflow = 'L1-02 Sinh lịch'; node = 'Đọc Tài khoản'; message = 'The credential "Google Sheets account" needs to be reconnected.' })
Ok ($fm -like '*mất quyền Google*Google Sheets account*Reconnect*') 'lỗi Google: báo cách kết nối lại'
Ok ((Format-N8nError ([pscustomobject]@{ workflow = 'L1-03 x'; node = 'N'; message = 'hỏng' })) -like '*L1-03*N*hỏng*') 'lỗi khác: nêu workflow, bước, nội dung'
$ra = @(
  [pscustomobject]@{ Id = 'a'; ProfileKey = 'P1'; Folder = "$t\none1"; Code = 'x1'; When = '2026-12-10 07:00'; Status = 'Chờ đăng' },
  [pscustomobject]@{ Id = 'b'; ProfileKey = 'P1'; Folder = "$t\none2"; Code = 'x2'; When = '2026-12-10 10:00'; Status = 'Chờ đăng' },
  [pscustomobject]@{ Id = 'c'; ProfileKey = 'P2'; Folder = "$t\none3"; Code = 'x3'; When = '2026-12-10 06:30'; Status = 'Đã đăng tường' })
$mv = @(Step-RollApproved $ra ([datetime]'2026-12-10 08:30'))
Ok ($mv.Count -eq 1 -and $mv[0].Code -eq 'x1' -and $ra[0].When -eq '2026-12-11 07:00') 'đã duyệt, hết khung, chưa đăng → sang ngày hôm sau cùng giờ'
Ok ($ra[1].When -eq '2026-12-10 10:00' -and $ra[2].When -eq '2026-12-10 06:30') 'bài còn trong khung và bài đã đăng giữ nguyên'
$ra[1] | Add-Member -NotePropertyName Missed -NotePropertyValue $true -Force
$mv = @(Step-RollApproved $ra ([datetime]'2026-12-10 10:40'))
Ok ($mv.Count -eq 1 -and $ra[1].When -eq '2026-12-11 10:00' -and $ra[1].Armed -and -not $ra[1].Missed) 'bài bị lỡ giờ → đẩy ngay, hẹn lại'
Ok (@(Step-RollApproved $ra ([datetime]'2026-12-10 10:41')).Count -eq 0) 'chạy lại không đẩy thêm'
Remove-Item $t -Recurse -Force
"$pass đạt, $fail lỗi"
if ($fail) { exit 1 }

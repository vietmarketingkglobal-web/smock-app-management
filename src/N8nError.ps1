# Hỏi n8n (chỉ đọc database) xem workflow có lỗi không, để app báo ngay thay vì chờ hết giờ.
$script:N8nDb = 'C:\n8n\.n8n\database.sqlite'
function Get-N8nError([datetime]$Since, [string[]]$Workflows, [string]$Db = $script:N8nDb) {
    if (-not (Test-Path -LiteralPath $Db)) { return }
    try {
        $utc = $Since.ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss')
        $out = & py -I (Join-Path $PSScriptRoot 'n8n-loi.py') $Db $utc $Workflows 2>$null
        if ($out) { ($out -join '') | ConvertFrom-Json }
    } catch { }   # không đọc được thì thôi, vẫn còn cơ chế hết giờ chờ
}
function Format-N8nError($E) {
    $name = ($E.workflow -split ' ')[0]
    if ($E.message -match 'reconnect|revoked|refresh token|invalid_grant') {
        $cred = if ($E.message -match '"([^"]+)"') { $Matches[1] } else { 'Google' }
        return "n8n mất quyền Google ($name dừng ở bước '$($E.node)'). Mở http://localhost:5678 → Credentials → $cred → Reconnect, rồi bấm lại trong app."
    }
    "n8n lỗi ở $name, bước '$($E.node)': $($E.message)"
}

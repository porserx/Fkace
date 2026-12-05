# F**kace 提权执行脚本
# 由计划任务以最高权限调用，不经过 WinUI
$ErrorActionPreference = 'Stop'

$opFile  = Join-Path $env:TEMP 'fkace_apply_op.txt'
$resFile = Join-Path $env:TEMP 'fkace_apply_result.txt'

$dir = 'C:\Program Files\AntiCheatExpert'
$exe = Join-Path $dir 'ACE-Tray.exe'
$bak = Join-Path $dir 'ACE-Tray.exe.acebak'

function Done($ok, $msg) {
    try { Set-Content -Path $resFile -Value (($(if($ok){'OK'}else{'ERR'})) + '|' + $msg) -Encoding UTF8 } catch { }
}

try {
    $op = 'disable'
    if (Test-Path $opFile) {
        $op = (Get-Content -Path $opFile -Raw -ErrorAction SilentlyContinue)
        if ($null -eq $op) { $op = 'disable' }
        $op = $op.Trim()
    }

    # 先结束进程
    Get-Process -Name 'ACE-Tray' -ErrorAction SilentlyContinue |
        ForEach-Object { try { Stop-Process -Id $_.Id -Force -ErrorAction Stop } catch { } }
    Start-Sleep -Milliseconds 600

    if ($op -eq 'disable') {
        if (-not (Test-Path $bak)) {
            if (-not (Test-Path $exe)) { throw '找不到 ACE-Tray.exe' }
            $sz = (Get-Item $exe).Length
            if ($sz -le 0) { throw "主程序大小异常（$sz）" }
            Rename-Item -LiteralPath $exe -NewName 'ACE-Tray.exe.acebak' -ErrorAction Stop
        } elseif (Test-Path $exe) {
            Remove-Item -LiteralPath $exe -Force -ErrorAction SilentlyContinue
        }
        [IO.File]::WriteAllBytes($exe, [byte[]]@())
        Done $true 'ACE 已禁用：ACE-Tray.exe 已替换为空白文件。'
    }
    elseif ($op -eq 'enable') {
        if (-not (Test-Path $bak)) { throw '备份文件不存在，无法恢复' }
        $bs = (Get-Item $bak).Length
        if ($bs -le 0) { throw "备份文件大小为 $bs，已损坏" }
        if (Test-Path $exe) { Remove-Item -LiteralPath $exe -Force -ErrorAction Stop }
        Rename-Item -LiteralPath $bak -NewName 'ACE-Tray.exe' -ErrorAction Stop
        Done $true 'ACE 已恢复：原程序已还原。'
    }
    else {
        throw "未知操作: $op"
    }
}
catch {
    Done $false $_.Exception.Message
}

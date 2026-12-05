#requires -Version 5.1
$dir = 'C:\Program Files\AntiCheatExpert'
$exe = Join-Path $dir 'ACE-Tray.exe'
$bak = Join-Path $dir 'ACE-Tray.exe.acebak'

Write-Output "=== 恢复 ACE ==="
Get-Process -Name 'ACE-Tray' -ErrorAction SilentlyContinue | ForEach-Object {
    try { Stop-Process -Id $_.Id -Force -ErrorAction Stop; Write-Output "已结束进程 $($_.Id)" } catch { Write-Output "结束进程失败: $($_.Exception.Message)" }
}
Start-Sleep -Milliseconds 500

if (Test-Path $bak) {
    $bakSize = (Get-Item $bak).Length
    if ($bakSize -le 0) { Write-Output "备份为 0 字节，拒绝恢复"; exit 1 }
    if (Test-Path $exe) {
        $exeSize = (Get-Item $exe).Length
        Write-Output "当前 exe 大小: $exeSize"
        Remove-Item $exe -Force
        Write-Output "已删除当前 exe"
    }
    Rename-Item -LiteralPath $bak -NewName 'ACE-Tray.exe'
    Write-Output "✅ 已恢复原文件 ($bakSize 字节)"
} else {
    Write-Output "没有备份文件，可能本来就正常"
}

Write-Output ""
Write-Output "=== 最终状态 ==="
Get-ChildItem "$dir\ACE-Tray.exe*" | ForEach-Object { "  {0,-28} {1,12:N0} 字节" -f $_.Name, $_.Length }

# F**kace

AntiCheatExpert（ACE）开关工具。

把 `ACE-Tray.exe` 换成空白文件即可关掉 ACE 的托盘与 UI 层，随时一键恢复。
原文件全程只是改名存放，不会被删除。

## 特点

- **启动时只请求一次管理员权限**，之后所有操作都在已提权的进程内完成，切换不再弹任何框
- 主程序全程只做「改名 ↔ 还原」，不改内容、不删文件
- WPF 界面，深浅一致，带操作日志
- 纯 PowerShell 脚本，不需要安装任何运行时

## 使用

双击 `Fkace.bat`，会请求一次管理员权限，然后出现界面：

| 操作 | 说明 |
| --- | --- |
| 开关 | 拨到「开」= 禁用 ACE；拨到「关」= 恢复 |
| 应用更改 | 执行当前开关对应的操作 |
| 刷新状态 | 重新读取 ACE 文件与进程状态 |
| 打开目录 | 打开 `C:\Program Files\AntiCheatExpert` |
| 关于 | 说明与日志路径 |

## 文件

```
Fkace.bat      启动器（双击这个）
Fkace.ps1      主程序（PowerShell + WPF）
data\log.txt   运行日志（首次运行后生成）
```

## 原理

ACE 的自我防护只覆盖了内核驱动层，用户态文件是可写的：

1. 结束 `ACE-Tray.exe` 进程
2. 把 `ACE-Tray.exe` 改名为 `ACE-Tray.exe.acebak`
3. 新建一个 0 字节的 `ACE-Tray.exe`

恢复时把第 2、3 步倒过来即可。

## 注意事项

- 只处理 `ACE-Tray.exe`。内核驱动 `ACE-BOOT.sys` 仍会随系统加载
- ACE 更新或游戏启动时可能自动恢复原程序，属于正常现象，重新禁用即可
- 备份文件名固定为 `ACE-Tray.exe.acebak`，请勿手动改动它

## 自检

想验证功能是否正常，可以跑一次自检（会自动请求管理员权限，切换一次 ACE 再恢复）：

```powershell
powershell -ExecutionPolicy Bypass -File .\Fkace.ps1 -SelfTest
```

结果写在 `data\selftest.txt`。

## 环境

- Windows 10 / 11
- 需要 .NET Framework 4.8（系统自带）
- 以管理员身份运行

## 作者

pORSERX

## 更新记录

- **v3.0** — 回到纯 PowerShell 直接操作方案，套 WPF 界面；启动时一次性提权，切换不再弹 UAC
- v2.0 — WPF 单文件版（废弃：提权后子进程被环境限制，无法写文件）
- v1.0 — WinUI 3 版本（废弃：体积 172MB，无法打包成单文件）

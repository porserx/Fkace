# F\*\*kace

> 一个用来开关 **AntiCheatExpert（ACE 反作弊）** 的小工具。
> 作者：**pORSERX**

---

## 这是什么

腾讯的 ACE 反作弊组件会常驻后台（`ACE-Tray.exe`），带来一些用户不想要的副作用。

**F\*\*kace** 通过把 `ACE-Tray.exe` 替换成 0 字节的同名文件来关掉它，随时可以一键恢复原程序。

- **关**：结束进程 → 原文件改名为 `ACE-Tray.exe.acebak` → 创建 0 字节占位文件
- **开**：删掉占位文件 → 把 `.acebak` 改回原名

**原文件全程没有被删除或修改，只是改名存放。**

---

## 界面

- **WinUI 3**（Fluent Design + Mica 背景）
- 状态卡片：绿色=正常 / 橙色=已禁用 / 红色=异常
- 一键切换，带确认提示
- 操作日志（同时写入 `%ProgramData%\Fkace\log.txt`）

---

## 使用

1. 运行 `Fkace.exe`
2. 看状态卡片确认当前状态
3. 打开「禁用 ACE」开关 → 点「应用更改」
4. 要恢复就关掉开关 → 点「应用更改」

**权限**：程序平时以普通权限运行。**第一次**点「应用更改」时会请求一次管理员权限，用来创建一个名为 `FkaceElevated` 的计划任务；**之后所有切换都由这个任务静默完成，不再弹任何窗口。**

---

## 技术栈

| 组件 | 版本 |
|---|---|
| .NET | 9.0 |
| Windows App SDK | 1.7 |
| UI 框架 | WinUI 3 |
| 目标系统 | Windows 10 1809+ / Windows 11 |

### 关于提权

写 `C:\Program Files\AntiCheatExpert` 必须有管理员权限。为了不让你每次都点 UAC：

1. 首次操作 → 创建计划任务 `FkaceElevatedApply`（`/rl highest`，仅一次 UAC）
2. 之后每次切换 → `schtasks /run` 静默触发，**零弹窗**

任务实际执行的是 `tools/apply.ps1`（不经过 WinUI，避免任务会话里启动图形界面失败）。

卸载时删掉任务即可：

```cmd
schtasks /delete /tn FkaceElevatedApply /f
```

---

## 自行构建

```bash
git clone https://github.com/porserx/Fkace.git
cd Fkace

# 需要 .NET 9 SDK
dotnet publish -c Release -r win-x64 -p:Platform=x64 ^
  -p:PublishSingleFile=false ^
  -p:WindowsAppSDKSelfContained=true ^
  -p:SelfContained=true ^
  -o publish
```

产物在 `publish/` 目录，**必须整个文件夹一起使用**（WinUI 3 依赖同目录的 DLL）。

---

## 已知限制

1. **只处理 `ACE-Tray.exe`** —— 内核驱动 `ACE-BOOT.sys` 仍会随系统加载，不会被这个工具影响。
2. **ACE 可能自己装回来** —— 启动需要 ACE 的游戏时，游戏启动器可能检测并自动修复，工具的「刷新状态」会显示回正常。
3. **备份文件别删** —— `C:\Program Files\AntiCheatExpert\ACE-Tray.exe.acebak` 就是原程序，删了只能重装 ACE。
4. **不做单文件 exe** —— WinUI 3 不支持 `PublishSingleFile`，自解压方案在装有安全软件的机器上会被拦截。

---

## 免责声明

**仅供个人在自己拥有管理权限的电脑上使用。**

使用前请确认：**关闭 ACE 后不要进入需要 ACE 保护的游戏**——那属于破坏公平竞技环境，后果自负。

作者不对任何账号封禁、系统损坏或数据丢失负责。

---

## License

MIT

using System.Diagnostics;
using System.Security.Principal;

namespace Fkace.Services;

public enum AceState
{
    Enabled,
    Disabled,
    Broken,
    NotFound,
    Unknown
}

public sealed class AceStatus
{
    public AceState State { get; init; } = AceState.Unknown;
    public string Title { get; init; } = "";
    public string Detail { get; init; } = "";
    public long ExeSize { get; init; } = -1;
    public long BakSize { get; init; } = -1;
    public bool Running { get; init; }
    public int Pid { get; init; }
}

public static class AceService
{
    public const string InstallDir = @"C:\Program Files\AntiCheatExpert";
    public static string ExePath => Path.Combine(InstallDir, "ACE-Tray.exe");
    public static string BakPath => Path.Combine(InstallDir, "ACE-Tray.exe.acebak");

    private static readonly string LogDir = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Fkace");
    private static readonly string LogFile = Path.Combine(LogDir, "log.txt");

    /// <summary>提权子进程写回结果的临时文件</summary>
    public static string ResultFile => Path.Combine(Path.GetTempPath(), "fkace_apply_result.txt");

    /// <summary>提权子进程读取操作指令的文件</summary>
    public static string OpFile => Path.Combine(Path.GetTempPath(), "fkace_apply_op.txt");

    /// <summary>计划任务名（用于免 UAC 提权）</summary>
    public const string TaskName = "FkaceElevatedApply";

    /// <summary>日志文件路径（供「关于」界面显示）</summary>
    public static string LogFilePath => LogFile;

    public static bool IsAdmin
    {
        get
        {
            using var id = WindowsIdentity.GetCurrent();
            var p = new WindowsPrincipal(id);
            return p.IsInRole(WindowsBuiltInRole.Administrator);
        }
    }

    public static void Log(string msg)
    {
        try
        {
            Directory.CreateDirectory(LogDir);
            File.AppendAllText(LogFile, $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss}] {msg}{Environment.NewLine}");
        }
        catch { /* 日志失败不影响主流程 */ }
    }

    public static AceStatus GetStatus()
    {
        bool exeExists = File.Exists(ExePath);
        bool bakExists = File.Exists(BakPath);
        long exeSize = exeExists ? new FileInfo(ExePath).Length : -1;
        long bakSize = bakExists ? new FileInfo(BakPath).Length : -1;

        Process[] procs;
        try { procs = Process.GetProcessesByName("ACE-Tray"); }
        catch { procs = Array.Empty<Process>(); }
        bool running = procs.Length > 0;
        int pid = running ? procs[0].Id : 0;
        foreach (var p in procs) p.Dispose();

        AceState state;
        string title, detail;

        if (bakExists && exeExists && exeSize == 0)
        {
            state = AceState.Disabled;
            title = "已禁用";
            detail = $"ACE-Tray.exe 已被替换为空白文件，原程序备份完好（{Mb(bakSize)}）。";
        }
        else if (!bakExists && exeExists && exeSize > 0)
        {
            state = AceState.Enabled;
            title = "ACE 正在运行";
            detail = $"主程序 {Mb(exeSize)}，未被干预。";
        }
        else if (bakExists && exeExists && exeSize > 0)
        {
            state = AceState.Enabled;
            title = "ACE 正在运行";
            detail = $"主程序 {Mb(exeSize)}。检测到旧备份，可能是 ACE 自动修复了自身。";
        }
        else if (bakExists && !exeExists)
        {
            state = AceState.Broken;
            title = "状态异常";
            detail = "主程序缺失，但备份存在。点击「应用」可恢复。";
        }
        else if (!exeExists && !bakExists)
        {
            state = AceState.NotFound;
            title = "未检测到 ACE";
            detail = $"未找到 {ExePath}，ACE 可能未安装或安装路径不同。";
        }
        else
        {
            state = AceState.Unknown;
            title = "未知状态";
            detail = $"exe={exeSize}, bak={bakSize}";
        }

        return new AceStatus
        {
            State = state,
            Title = title,
            Detail = detail,
            ExeSize = exeSize,
            BakSize = bakSize,
            Running = running,
            Pid = pid
        };
    }

    private static string Mb(long bytes) =>
        bytes < 0 ? "未知" : $"{bytes / 1024.0 / 1024.0:F2} MB";

    private static void StopTray()
    {
        foreach (var p in Process.GetProcessesByName("ACE-Tray"))
        {
            try
            {
                p.Kill(entireProcessTree: true);
                p.WaitForExit(3000);
            }
            catch { /* 忽略 */ }
            finally { p.Dispose(); }
        }
        Thread.Sleep(500);
    }

    private static void StopAceService()
    {
        try
        {
            var psi = new ProcessStartInfo
            {
                FileName = "sc.exe",
                Arguments = "stop \"AntiCheatExpert Service\"",
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true
            };
            using var p = Process.Start(psi);
            if (p is null) return;
            p.WaitForExit(5000);
            string outp = p.StandardOutput.ReadToEnd() + p.StandardError.ReadToEnd();
            Log($"停止服务: {outp.Trim()}");
        }
        catch (Exception ex)
        {
            Log($"停止服务失败（忽略）: {ex.Message}");
        }
    }

    public static (bool ok, string message) Disable()
    {
        var st = GetStatus();
        if (st.State == AceState.Disabled)
            return (true, "ACE 已经是禁用状态，无需操作。");
        if (st.State == AceState.NotFound)
            return (false, "未找到 ACE-Tray.exe，请确认 ACE 已安装。");

        Log("开始禁用 ACE");
        StopTray();

        if (!File.Exists(BakPath))
        {
            if (st.ExeSize <= 0)
                return (false, $"主程序大小异常（{st.ExeSize} 字节），为防止意外已中止。");
            File.Move(ExePath, BakPath);
            Log($"已备份原文件 → {Path.GetFileName(BakPath)}（{st.ExeSize} 字节）");
        }
        else
        {
            if (File.Exists(ExePath) && st.ExeSize > 0)
            {
                File.Delete(ExePath);
                Log("已删除现有主程序（备份已存在）");
            }
        }

        File.WriteAllBytes(ExePath, Array.Empty<byte>());
        Log("已创建空白 ACE-Tray.exe（0 字节）");

        StopAceService();

        return (true, "ACE 已禁用：ACE-Tray.exe 已被替换为空白文件。");
    }

    public static (bool ok, string message) Enable()
    {
        var st = GetStatus();
        if (st.State == AceState.Enabled)
            return (true, "ACE 已经是启用状态，无需操作。");
        if (st.State == AceState.NotFound)
            return (false, "未找到 ACE-Tray.exe，请确认 ACE 已安装。");
        if (!File.Exists(BakPath))
            return (false, "备份文件不存在，无法恢复。请重装 ACE 或运行 Uninstaller 修复。");
        if (st.BakSize <= 0)
            return (false, $"备份文件大小为 {st.BakSize} 字节（已损坏），无法恢复。");

        Log("开始恢复 ACE");
        StopTray();

        if (File.Exists(ExePath))
        {
            File.Delete(ExePath);
            Log("已删除空白主程序");
        }

        File.Move(BakPath, ExePath);
        Log("已恢复原文件");

        return (true, "ACE 已恢复：原程序已还原。");
    }

    // ================= 免 UAC 提权：计划任务 =================
    public static bool TaskExists()
    {
        try
        {
            var psi = new ProcessStartInfo
            {
                FileName = "schtasks.exe",
                Arguments = $"/query /tn \"{TaskName}\"",
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true
            };
            using var p = Process.Start(psi);
            if (p is null) return false;
            // 必须先把输出读干，否则管道满会卡住 WaitForExit
            _ = p.StandardOutput.ReadToEnd();
            _ = p.StandardError.ReadToEnd();
            if (!p.WaitForExit(8000))
            {
                try { p.Kill(true); } catch { }
                return false;
            }
            return p.ExitCode == 0;
        }
        catch { return false; }
    }

    /// <summary>创建计划任务（需要一次管理员权限）</summary>
    public static (bool ok, string msg) CreateTask()
    {
        try
        {
            string exe = Environment.ProcessPath ?? "";
            if (string.IsNullOrEmpty(exe)) return (false, "无法定位自身路径");

            // 用 PowerShell 执行，避免 WinUI 在任务里启动失败
            string script = Path.Combine(AppContext.BaseDirectory, "tools", "apply.ps1");
            if (!File.Exists(script))
                return (false, $"找不到执行脚本: {script}");

            string action = $"powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"{script}\"";
            var psi = new ProcessStartInfo
            {
                FileName = "schtasks.exe",
                Arguments = $"/create /tn \"{TaskName}\" /tr \"{action}\" " +
                            "/sc once /st 00:00 /rl highest /f",
                UseShellExecute = true,
                Verb = "runas",
                CreateNoWindow = true
            };
            using var p = Process.Start(psi);
            if (p is null) return (false, "创建任务失败");
            p.WaitForExit(30000);

            // 任务注册有延迟，轮询确认
            for (int i = 0; i < 15; i++)
            {
                if (TaskExists()) return (true, "已创建提权任务");
                Thread.Sleep(300);
            }
            return (false, $"创建任务后仍未检测到（退出码 {p.ExitCode}）");
        }
        catch (Exception ex)
        {
            return (false, "创建任务被取消：" + ex.Message);
        }
    }

    /// <summary>通过计划任务执行操作（不弹 UAC）</summary>
    public static (bool ok, string msg) RunViaTask(string op)
    {
        try
        {
            try { File.Delete(ResultFile); } catch { }
            File.WriteAllText(OpFile, op);

            var psi = new ProcessStartInfo
            {
                FileName = "schtasks.exe",
                Arguments = $"/run /tn \"{TaskName}\"",
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true
            };
            using var p = Process.Start(psi);
            if (p is null) return (false, "任务启动失败");
            p.WaitForExit(15000);

            // 等待结果文件
            for (int i = 0; i < 100; i++)
            {
                Thread.Sleep(200);
                if (File.Exists(ResultFile))
                {
                    string txt = File.ReadAllText(ResultFile);
                    try { File.Delete(ResultFile); } catch { }
                    int idx = txt.IndexOf('|');
                    if (idx > 0)
                        return (txt[..idx] == "OK", txt[(idx + 1)..]);
                    return (false, txt);
                }
            }
            return (false, "任务执行超时");
        }
        catch (Exception ex)
        {
            return (false, "任务执行失败：" + ex.Message);
        }
    }
}

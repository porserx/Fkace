using System;
using System.IO;
using Fkace.Services;
using Microsoft.UI.Xaml;

namespace Fkace;

public partial class App : Application
{
    private Window? _window;

    public App()
    {
        InitializeComponent();
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        // 提权后的静默执行模式：Fkace.exe --apply disable|enable
        var cmd = Environment.GetCommandLineArgs();

        // 计划任务模式：从文件读取操作指令
        if (Array.IndexOf(cmd, "--apply-from-file") >= 0)
        {
            string op = "disable";
            try { if (File.Exists(AceService.OpFile)) op = File.ReadAllText(AceService.OpFile).Trim(); }
            catch { }
            (bool ok, string msg) r0;
            try { r0 = op == "enable" ? AceService.Enable() : AceService.Disable(); }
            catch (Exception ex) { r0 = (false, ex.Message); }
            try { File.WriteAllText(AceService.ResultFile, (r0.ok ? "OK|" : "ERR|") + r0.msg); } catch { }
            Exit();
            return;
        }

        for (int i = 0; i < cmd.Length - 1; i++)
        {
            if (cmd[i] == "--apply")
            {
                string op = cmd[i + 1];
                (bool ok, string msg) r;
                try
                {
                    r = op == "disable" ? AceService.Disable() : AceService.Enable();
                }
                catch (Exception ex)
                {
                    r = (false, ex.Message);
                }
                try
                {
                    File.WriteAllText(AceService.ResultFile, (r.ok ? "OK|" : "ERR|") + r.msg);
                }
                catch { }
                Exit();
                return;
            }
        }

        _window = new MainWindow();
        _window.Activate();
    }
}

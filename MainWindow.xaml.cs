using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading.Tasks;
using Fkace.Services;
using Microsoft.UI;
using Microsoft.UI.Composition.SystemBackdrops;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace Fkace;

public sealed partial class MainWindow : Window
{
    private readonly StringBuilder _log = new();
    private AceStatus? _status;
    private bool _busy;
    private bool _lastAppliedDisable;
    private bool _sized;

    private static readonly Windows.UI.Color CEnabled = Windows.UI.Color.FromArgb(255, 76, 194, 96);
    private static readonly Windows.UI.Color CDisabled = Windows.UI.Color.FromArgb(255, 240, 160, 40);
    private static readonly Windows.UI.Color CBroken = Windows.UI.Color.FromArgb(255, 232, 76, 76);
    private static readonly Windows.UI.Color CGray = Windows.UI.Color.FromArgb(255, 140, 140, 140);

    public MainWindow()
    {
        InitializeComponent();

        ExtendsContentIntoTitleBar = true;
        SetTitleBar(AppTitleBar);

        try
        {
            if (MicaController.IsSupported())
                SystemBackdrop = new MicaBackdrop { Kind = MicaKind.BaseAlt };
        }
        catch { }

        // 固定尺寸 + 禁止缩放/最大化
        try
        {
            if (AppWindow.Presenter is OverlappedPresenter p)
            {
                p.IsResizable = false;
                p.IsMaximizable = false;
            }
        }
        catch { }

        Activated += MainWindow_Activated;

        ApplyBtn.Click += ApplyBtn_Click;
        RefreshBtn.Click += (_, _) => { Refresh(); AddLog("已刷新状态"); };
        OpenBtn.Click += (_, _) => OpenFolder();
        AboutBtn.Click += AboutBtn_Click;

        Refresh();

        if (AceService.IsAdmin)
            AddLog("已以管理员身份启动");
        else
            AddLog("已启动（普通权限，更改时会请求提权）");
    }

    // ================= 窗口初始化 =================
    private void MainWindow_Activated(object sender, WindowActivatedEventArgs e)
    {
        if (_sized) return;
        _sized = true;
        try
        {
            AppWindow.ResizeClient(new Windows.Graphics.SizeInt32(930, 1010));
        }
        catch { }
    }

    // ================= 关于 =================
    private async void AboutBtn_Click(object sender, RoutedEventArgs e)
    {
        var panel = new StackPanel { Spacing = 10 };

        var head = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 12 };
        head.Children.Add(new Border
        {
            Width = 44,
            Height = 44,
            CornerRadius = new CornerRadius(11),
            Background = (Brush)Application.Current.Resources["AccentFillColorDefaultBrush"],
            Child = new TextBlock
            {
                Text = "F",
                FontSize = 26,
                FontWeight = Microsoft.UI.Text.FontWeights.Bold,
                Foreground = new SolidColorBrush(Colors.White),
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            }
        });
        var titleBox = new StackPanel { Spacing = 2, VerticalAlignment = VerticalAlignment.Center };
        titleBox.Children.Add(new TextBlock
        {
            Text = "F**kace",
            FontSize = 20,
            FontWeight = Microsoft.UI.Text.FontWeights.SemiBold
        });
        titleBox.Children.Add(new TextBlock
        {
            Text = "版本 1.0.0",
            FontSize = 12,
            Foreground = (Brush)Application.Current.Resources["TextFillColorSecondaryBrush"]
        });
        head.Children.Add(titleBox);
        panel.Children.Add(head);

        panel.Children.Add(new TextBlock
        {
            Text = "AntiCheatExpert 开关工具。通过替换 ACE-Tray.exe 为空白文件来关闭 ACE 的托盘与 UI 层，随时可一键恢复。",
            TextWrapping = TextWrapping.Wrap,
            Foreground = (Brush)Application.Current.Resources["TextFillColorSecondaryBrush"]
        });

        panel.Children.Add(new Border
        {
            Height = 1,
            Background = (Brush)Application.Current.Resources["DividerStrokeColorDefaultBrush"]
        });

        void AddRow(string k, string v)
        {
            var g = new Grid();
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(96) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            var a = new TextBlock { Text = k, FontSize = 12, Foreground = (Brush)Application.Current.Resources["TextFillColorTertiaryBrush"] };
            var b = new TextBlock { Text = v, FontSize = 12, TextWrapping = TextWrapping.Wrap, HorizontalAlignment = HorizontalAlignment.Right };
            Grid.SetColumn(a, 0);
            Grid.SetColumn(b, 1);
            g.Children.Add(a);
            g.Children.Add(b);
            panel.Children.Add(g);
        }

        AddRow("作者", "pORSERX");
        AddRow("界面", "WinUI 3 / Fluent");
        AddRow("运行时", ".NET 9 + Windows App SDK 1.7");
        AddRow("日志", AceService.LogFilePath);

        panel.Children.Add(new Border
        {
            Height = 1,
            Background = (Brush)Application.Current.Resources["DividerStrokeColorDefaultBrush"]
        });

        panel.Children.Add(new TextBlock
        {
            Text = "注意：本工具只处理 ACE-Tray.exe。内核驱动 ACE-BOOT.sys 仍会随系统加载；ACE 更新或游戏启动时可能自动恢复原程序。",
            TextWrapping = TextWrapping.Wrap,
            FontSize = 12,
            Foreground = (Brush)Application.Current.Resources["TextFillColorTertiaryBrush"]
        });

        var dlg = new ContentDialog
        {
            XamlRoot = RootGrid.XamlRoot,
            Title = "关于",
            Content = new ScrollViewer { Content = panel, MaxHeight = 420 },
            CloseButtonText = "关闭",
            DefaultButton = ContentDialogButton.Close
        };
        await dlg.ShowAsync();
    }

    // ================= 界面刷新 =================
    private void Refresh()
    {
        var st = AceService.GetStatus();
        _status = st;

        StatusTitle.Text = st.Title;
        StatusDetail.Text = st.Detail;
        ExeSizeText.Text = st.ExeSize < 0 ? "—" : $"{st.ExeSize / 1024.0 / 1024.0:F2} MB";
        BakSizeText.Text = st.BakSize < 0 ? "—" : $"{st.BakSize / 1024.0 / 1024.0:F2} MB";
        ProcText.Text = st.Running ? $"运行中 #{st.Pid}" : "未运行";

        Windows.UI.Color c = st.State switch
        {
            AceState.Enabled => CEnabled,
            AceState.Disabled => CDisabled,
            AceState.Broken => CBroken,
            _ => CGray
        };
        StatusDot.Fill = new SolidColorBrush(c);
        StatusHalo.Fill = new SolidColorBrush(c) { Opacity = 0.25 };

        _lastAppliedDisable = st.State == AceState.Disabled;
        AceToggle.IsOn = _lastAppliedDisable;
        AceToggle.IsEnabled = st.State is AceState.Enabled or AceState.Disabled or AceState.Broken;
    }

    private void AddLog(string msg)
    {
        _log.AppendLine($"[{DateTime.Now:HH:mm:ss}] {msg}");
        LogText.Text = _log.ToString();
        AceService.Log(msg);
    }

    private void ShowMessage(bool ok, string message)
    {
        MsgBar.IsOpen = false;
        MsgBar.Severity = ok ? InfoBarSeverity.Success : InfoBarSeverity.Error;
        MsgBar.Title = ok ? "成功" : "失败";
        MsgBar.Message = message;
        MsgBar.IsOpen = true;
    }

    private void OpenFolder()
    {
        try
        {
            if (!Directory.Exists(AceService.InstallDir))
            {
                ShowMessage(false, $"目录不存在：{AceService.InstallDir}");
                return;
            }
            // 用 explorer 打开，避免 Process.Start 对目录直接调用被拒
            Process.Start(new ProcessStartInfo
            {
                FileName = "explorer.exe",
                Arguments = $"\"{AceService.InstallDir}\"",
                UseShellExecute = true
            });
        }
        catch (Exception ex)
        {
            ShowMessage(false, ex.Message);
        }
    }

    // ================= 操作 =================
    private async void ApplyBtn_Click(object sender, RoutedEventArgs e) => await ApplyAsync();

    private async Task ApplyAsync()
    {
        if (_busy) return;

        bool wantDisable = AceToggle.IsOn;
        var st = AceService.GetStatus();

        if (wantDisable && st.State == AceState.Disabled)
        {
            AddLog("已是禁用状态，无需操作");
            return;
        }
        if (!wantDisable && st.State == AceState.Enabled)
        {
            AddLog("已是启用状态，无需操作");
            return;
        }

        _busy = true;
        ApplyBtn.IsEnabled = false;
        AceToggle.IsEnabled = false;
        try
        {
            AddLog(wantDisable ? "正在禁用 ACE…" : "正在恢复 ACE…");

            string op = wantDisable ? "disable" : "enable";
            (bool ok, string msg) r;
            if (AceService.IsAdmin)
            {
                r = await Task.Run(() => wantDisable ? AceService.Disable() : AceService.Enable());
            }
            else if (AceService.TaskExists())
            {
                // 已有提权任务 → 静默执行，不弹 UAC
                r = await Task.Run(() => AceService.RunViaTask(op));
            }
            else
            {
                // 首次：建任务（唯一一次 UAC），建完直接用它执行
                AddLog("首次设置：创建提权任务（会出现一次 UAC）");
                var cr = await Task.Run(AceService.CreateTask);
                AddLog(cr.msg);
                if (cr.ok)
                {
                    r = await Task.Run(() => AceService.RunViaTask(op));
                }
                else
                {
                    r = (false, "无法创建提权任务：" + cr.msg);
                }
            }

            ShowMessage(r.ok, r.msg);
            AddLog(r.msg);
        }
        catch (Exception ex)
        {
            ShowMessage(false, ex.Message);
            AddLog("异常: " + ex.Message);
        }
        finally
        {
            Refresh();
            ApplyBtn.IsEnabled = true;
            AceToggle.IsEnabled = true;
            _busy = false;
        }
    }

    private static async Task<(bool, string)> RunElevatedAsync(string op)
    {
        try
        {
            var resultFile = AceService.ResultFile;
            try { File.Delete(resultFile); } catch { }

            string exe = Environment.ProcessPath ?? "";
            if (string.IsNullOrEmpty(exe))
                return (false, "无法定位自身程序路径");

            var psi = new ProcessStartInfo
            {
                FileName = exe,
                Arguments = $"--apply {op}",
                UseShellExecute = true,
                Verb = "runas"
            };

            using (var p = Process.Start(psi))
            {
                if (p is null) return (false, "提权进程启动失败");
                await p.WaitForExitAsync();
            }

            if (File.Exists(resultFile))
            {
                string txt = await File.ReadAllTextAsync(resultFile);
                try { File.Delete(resultFile); } catch { }
                int idx = txt.IndexOf('|');
                if (idx > 0)
                {
                    bool ok = txt[..idx] == "OK";
                    return (ok, txt[(idx + 1)..]);
                }
                return (false, txt);
            }
            return (false, "提权进程未返回结果（可能被取消）");
        }
        catch (Exception ex)
        {
            return (false, "提权失败或被取消：" + ex.Message);
        }
    }
}

#requires -Version 5.1
<#
  F**kace v3  —— ACE 开关
  作者：pORSERX

  说明：沿用最早验证可用的方案（PowerShell 直接操作文件），外面套一层 WPF 界面。
        启动时一次性请求管理员权限，之后所有操作都在已提权的进程内完成，不再弹任何框。
#>

param([switch]$SelfTest)

$ErrorActionPreference = 'Stop'

# ============ 路径 ============
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$DataDir   = Join-Path $ScriptDir 'data'
$LogFile   = Join-Path $DataDir 'log.txt'
$AceDir    = 'C:\Program Files\AntiCheatExpert'
$AceExe    = Join-Path $AceDir 'ACE-Tray.exe'
$AceBak    = Join-Path $AceDir 'ACE-Tray.exe.acebak'

function Write-Log([string]$msg) {
    try {
        if (-not (Test-Path $DataDir)) { New-Item -ItemType Directory -Path $DataDir -Force | Out-Null }
        Add-Content -Path $LogFile -Value ("[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg) -Encoding UTF8
    } catch { }
}

# ============ 检查管理员，没有就自提权 ============
$identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
$isAdmin   = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    try {
        $args2 = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ('"{0}"' -f $PSCommandPath))
        if ($SelfTest) { $args2 += '-SelfTest' }
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $args2 | Out-Null
    } catch {
        [System.Windows.Forms.MessageBox]::Show('需要管理员权限才能操作 ACE。', 'F**kace') | Out-Null
    }
    exit
}

Write-Log '=== 启动（管理员权限）==='

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms

# ============ 业务逻辑 ============
function Get-AceStatus {
    $exeOk = Test-Path -LiteralPath $AceExe
    $bakOk = Test-Path -LiteralPath $AceBak
    $exeSize = if ($exeOk) { (Get-Item -LiteralPath $AceExe).Length } else { -1 }
    $bakSize = if ($bakOk) { (Get-Item -LiteralPath $AceBak).Length } else { -1 }
    $proc = Get-Process -Name 'ACE-Tray' -ErrorAction SilentlyContinue
    $running = [bool]$proc
    $procId = if ($proc) { $proc[0].Id } else { 0 }

    $state = 'Unknown'; $title = ''; $detail = ''
    if ($bakOk -and $exeOk -and $exeSize -eq 0) {
        $state = 'Disabled'; $title = '已禁用'
        $detail = ("ACE-Tray.exe 已被替换为空白文件，原程序备份完好（{0:F2} MB）。" -f ($bakSize / 1MB))
    }
    elseif (-not $bakOk -and $exeOk -and $exeSize -gt 0) {
        $state = 'Enabled'; $title = 'ACE 正在运行'
        $detail = ("主程序 {0:F2} MB，未被干预。" -f ($exeSize / 1MB))
    }
    elseif ($bakOk -and $exeOk -and $exeSize -gt 0) {
        $state = 'Enabled'; $title = 'ACE 正在运行'
        $detail = ("主程序 {0:F2} MB。检测到旧备份，可能 ACE 自我修复过。" -f ($exeSize / 1MB))
    }
    elseif ($bakOk -and -not $exeOk) {
        $state = 'Broken'; $title = '状态异常'
        $detail = '主程序缺失，但备份存在。点「应用更改」可恢复。'
    }
    elseif (-not $exeOk -and -not $bakOk) {
        $state = 'NotFound'; $title = '未检测到 ACE'
        $detail = "未找到 $AceExe"
    }
    else {
        $state = 'Unknown'; $title = '未知状态'; $detail = "exe=$exeSize, bak=$bakSize"
    }

    [pscustomobject]@{
        State = $state; Title = $title; Detail = $detail
        ExeSize = $exeSize; BakSize = $bakSize
        Running = $running; ProcId = $procId
    }
}

function Invoke-AceOperation([bool]$disable) {
    try {
        Get-Process -Name 'ACE-Tray' -ErrorAction SilentlyContinue |
            ForEach-Object { try { Stop-Process -Id $_.Id -Force -ErrorAction Stop } catch { } }
        Start-Sleep -Milliseconds 600

        if ($disable) {
            if (-not (Test-Path -LiteralPath $AceBak)) {
                if (-not (Test-Path -LiteralPath $AceExe)) { throw '找不到 ACE-Tray.exe' }
                $sz = (Get-Item -LiteralPath $AceExe).Length
                if ($sz -le 0) { throw "主程序大小异常（$sz）" }
                Rename-Item -LiteralPath $AceExe -NewName 'ACE-Tray.exe.acebak' -ErrorAction Stop
                Write-Log "已备份原文件（$sz 字节）"
            }
            elseif (Test-Path -LiteralPath $AceExe) {
                Remove-Item -LiteralPath $AceExe -Force -ErrorAction Stop
                Write-Log '已删除现有主程序（备份已存在）'
            }
            [IO.File]::WriteAllBytes($AceExe, [byte[]]@())
            Write-Log '已创建空白 ACE-Tray.exe'
            return [pscustomobject]@{ Ok = $true; Msg = 'ACE 已禁用：ACE-Tray.exe 已替换为空白文件。' }
        }
        else {
            if (-not (Test-Path -LiteralPath $AceBak)) { throw '备份文件不存在，无法恢复' }
            $bs = (Get-Item -LiteralPath $AceBak).Length
            if ($bs -le 0) { throw "备份文件大小为 $bs，已损坏" }
            if (Test-Path -LiteralPath $AceExe) {
                Remove-Item -LiteralPath $AceExe -Force -ErrorAction Stop
                Write-Log '已删除空白主程序'
            }
            Rename-Item -LiteralPath $AceBak -NewName 'ACE-Tray.exe' -ErrorAction Stop
            Write-Log '已恢复原文件'
            return [pscustomobject]@{ Ok = $true; Msg = 'ACE 已恢复：原程序已还原。' }
        }
    }
    catch {
        Write-Log ('操作失败: ' + $_.Exception.Message)
        return [pscustomobject]@{ Ok = $false; Msg = $_.Exception.Message }
    }
}

# ============ 自检模式（验证真实逻辑，不启动界面）============
if ($SelfTest) {
    $lines = New-Object Text.StringBuilder
    function T([string]$s) { [void]$lines.AppendLine($s); Write-Host $s }

    $st0 = Get-AceStatus
    T ("[1] 初始状态: {0}  exe={1}  bak={2}  进程={3}" -f $st0.State, $st0.ExeSize, $st0.BakSize, $st0.Running)

    if ($st0.State -eq 'Enabled') {
        $d = Invoke-AceOperation -disable $true
        Start-Sleep -Milliseconds 800
        $st1 = Get-AceStatus
        T ("[2] 禁用结果: Ok={0} Msg={1}" -f $d.Ok, $d.Msg)
        T ("[3] 禁用后状态: {0}  exe={1}  bak={2}" -f $st1.State, $st1.ExeSize, $st1.BakSize)

        $e = Invoke-AceOperation -disable $false
        Start-Sleep -Milliseconds 800
        $st2 = Get-AceStatus
        T ("[4] 恢复结果: Ok={0} Msg={1}" -f $e.Ok, $e.Msg)
        T ("[5] 恢复后状态: {0}  exe={1}  bak={2}" -f $st2.State, $st2.ExeSize, $st2.BakSize)

        $pass = ($st1.State -eq 'Disabled') -and ($st1.ExeSize -eq 0) -and ($st2.State -eq 'Enabled') -and ($st2.ExeSize -gt 1000000)
        T ("[结论] " + $(if ($pass) { '✅ 全部通过' } else { '❌ 有失败项' }))
    }
    else {
        T "[结论] 当前不是 Enabled 状态，跳过切换测试"
    }

    # 测试打开目录
    try {
        $sh = New-Object -ComObject Shell.Application
        $sh.Explore($AceDir)
        Start-Sleep -Milliseconds 1500
        $wins = @($sh.Windows())
        $hit = @($wins | Where-Object { try { $_.LocationURL -match 'AntiCheatExpert' } catch { $false } })
        T ("[6] 打开目录: 外壳窗口 {0} 个，命中目标 {1} 个 → {2}" -f $wins.Count, $hit.Count, $(if ($hit.Count -gt 0) { '✅ 成功' } else { '❌ 失败' }))
        $hit | ForEach-Object { try { $_.Quit() } catch { } }
    } catch {
        T ("[6] 打开目录失败: " + $_.Exception.Message)
    }

    $outFile = Join-Path $DataDir 'selftest.txt'
    [IO.File]::WriteAllText($outFile, $lines.ToString(), (New-Object Text.UTF8Encoding $false))
    exit
}

# ============ 界面 ============
$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="F**kace" Width="520" Height="640"
        WindowStartupLocation="CenterScreen" ResizeMode="NoResize"
        Background="#F3F4F6" FontFamily="Microsoft YaHei UI"
        UseLayoutRounding="True" WindowStyle="SingleBorderWindow">
  <Window.Resources>
    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="White"/>
      <Setter Property="BorderBrush" Value="#E5E7EB"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="8"/>
      <Setter Property="Padding" Value="20,18"/>
    </Style>
    <Style x:Key="FlatBtn" TargetType="Button">
      <Setter Property="Background" Value="White"/>
      <Setter Property="Foreground" Value="#111827"/>
      <Setter Property="BorderBrush" Value="#D1D5DB"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}"
                    BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="b" Property="Background" Value="#F3F4F6"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="AccentBtn" TargetType="Button" BasedOn="{StaticResource FlatBtn}">
      <Setter Property="Background" Value="#0F6CBD"/>
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="BorderBrush" Value="#0F6CBD"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="6">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="b" Property="Background" Value="#115EA3"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="LinkBtn" TargetType="Button">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#0F6CBD"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border Background="Transparent" Padding="6,3">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Switch" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <StackPanel Orientation="Horizontal">
              <Border x:Name="track" Width="44" Height="24" CornerRadius="12"
                      Background="#D1D5DB" VerticalAlignment="Center">
                <Ellipse x:Name="knob" Width="16" Height="16" Fill="White"
                         HorizontalAlignment="Left" Margin="4,0,0,0"/>
              </Border>
              <TextBlock x:Name="label" Text="关" Margin="10,0,0,0" FontSize="13"
                         VerticalAlignment="Center" Foreground="#6B7280"/>
            </StackPanel>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="track" Property="Background" Value="#0F6CBD"/>
                <Setter TargetName="knob" Property="HorizontalAlignment" Value="Right"/>
                <Setter TargetName="knob" Property="Margin" Value="0,0,4,0"/>
                <Setter TargetName="label" Property="Text" Value="开"/>
                <Setter TargetName="label" Property="Foreground" Value="#0F6CBD"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Grid Margin="20,16,20,16">
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>

    <StackPanel Grid.Row="0" Orientation="Horizontal" Margin="0,0,0,16">
      <Border Width="32" Height="32" CornerRadius="8" Background="#0F6CBD">
        <TextBlock Text="F" Foreground="White" FontSize="19" FontWeight="Bold"
                   HorizontalAlignment="Center" VerticalAlignment="Center"/>
      </Border>
      <TextBlock Text="F**kace" FontSize="17" FontWeight="SemiBold" Margin="10,0,0,0"
                 VerticalAlignment="Center" Foreground="#111827"/>
      <Border Background="#E5E7EB" CornerRadius="4" Padding="7,2" Margin="10,0,0,0"
              VerticalAlignment="Center">
        <TextBlock Text="v3.0" FontSize="11" Foreground="#6B7280"/>
      </Border>
    </StackPanel>

    <Border Grid.Row="1" Style="{StaticResource Card}">
      <StackPanel>
        <StackPanel Orientation="Horizontal">
          <Ellipse x:Name="Dot" Width="11" Height="11" VerticalAlignment="Center" Fill="#9CA3AF"/>
          <TextBlock x:Name="StatusTitle" Text="检测中…" FontSize="21" FontWeight="SemiBold"
                     Margin="10,0,0,0" VerticalAlignment="Center" Foreground="#111827"/>
        </StackPanel>
        <TextBlock x:Name="StatusDetail" Text="正在读取 ACE 状态…" Margin="0,8,0,0"
                   TextWrapping="Wrap" FontSize="13" Foreground="#6B7280"/>
        <Border Height="1" Background="#E5E7EB" Margin="0,14,0,12"/>
        <Grid>
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="*"/><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/>
          </Grid.ColumnDefinitions>
          <StackPanel Grid.Column="0">
            <TextBlock Text="主程序" FontSize="11" Foreground="#9CA3AF"/>
            <TextBlock x:Name="ExeText" Text="—" FontSize="13" Margin="0,2,0,0" Foreground="#111827"/>
          </StackPanel>
          <StackPanel Grid.Column="1">
            <TextBlock Text="备份" FontSize="11" Foreground="#9CA3AF"/>
            <TextBlock x:Name="BakText" Text="—" FontSize="13" Margin="0,2,0,0" Foreground="#111827"/>
          </StackPanel>
          <StackPanel Grid.Column="2">
            <TextBlock Text="进程" FontSize="11" Foreground="#9CA3AF"/>
            <TextBlock x:Name="ProcText" Text="—" FontSize="13" Margin="0,2,0,0" Foreground="#111827"/>
          </StackPanel>
        </Grid>
      </StackPanel>
    </Border>

    <Border Grid.Row="2" Style="{StaticResource Card}" Margin="0,12,0,0">
      <Grid>
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/>
        </Grid.ColumnDefinitions>
        <StackPanel Grid.Column="0">
          <TextBlock Text="禁用 ACE" FontSize="14" FontWeight="SemiBold" Foreground="#111827"/>
          <TextBlock Text="把 ACE-Tray.exe 换成空白文件；关掉即恢复原程序"
                     FontSize="11.5" TextWrapping="Wrap" Margin="0,3,12,0" Foreground="#6B7280"/>
        </StackPanel>
        <CheckBox x:Name="Toggle" Grid.Column="1" Style="{StaticResource Switch}" VerticalAlignment="Center"/>
      </Grid>
    </Border>

    <Button x:Name="ApplyBtn" Grid.Row="3" Content="应用更改"
            Style="{StaticResource AccentBtn}" Margin="0,12,0,0" Height="40"/>
    <Grid Grid.Row="4" Margin="0,8,0,0">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="*"/><ColumnDefinition Width="8"/><ColumnDefinition Width="*"/>
      </Grid.ColumnDefinitions>
      <Button x:Name="RefreshBtn" Grid.Column="0" Content="刷新状态" Style="{StaticResource FlatBtn}" Height="36"/>
      <Button x:Name="OpenBtn" Grid.Column="2" Content="打开目录" Style="{StaticResource FlatBtn}" Height="36"/>
    </Grid>

    <Border Grid.Row="5" Style="{StaticResource Card}" Margin="0,12,0,0" Padding="16,12">
      <DockPanel>
        <TextBlock DockPanel.Dock="Top" Text="操作日志" FontSize="11.5" FontWeight="SemiBold"
                   Foreground="#6B7280" Margin="0,0,0,8"/>
        <ScrollViewer x:Name="LogScroll" VerticalScrollBarVisibility="Auto">
          <TextBlock x:Name="LogText" FontFamily="Consolas" FontSize="11.5" TextWrapping="Wrap"
                     LineHeight="18" Foreground="#6B7280"/>
        </ScrollViewer>
      </DockPanel>
    </Border>

    <Grid Grid.Row="6" Margin="0,10,0,0">
      <TextBlock Text="仅关闭托盘与 UI 层；内核驱动 ACE-BOOT.sys 仍会加载。"
                 FontSize="10.5" TextWrapping="Wrap" VerticalAlignment="Center"
                 Foreground="#9CA3AF" Margin="0,0,60,0"/>
      <Button x:Name="AboutBtn" Content="关于" Style="{StaticResource LinkBtn}"
              HorizontalAlignment="Right" VerticalAlignment="Center"/>
    </Grid>
  </Grid>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader ([xml]$xaml)
$win    = [Windows.Markup.XamlReader]::Load($reader)

# 控件引用
$dot        = $win.FindName('Dot')
$statusT    = $win.FindName('StatusTitle')
$statusD    = $win.FindName('StatusDetail')
$exeT       = $win.FindName('ExeText')
$bakT       = $win.FindName('BakText')
$procT      = $win.FindName('ProcText')
$toggle     = $win.FindName('Toggle')
$applyBtn   = $win.FindName('ApplyBtn')
$refreshBtn = $win.FindName('RefreshBtn')
$openBtn    = $win.FindName('OpenBtn')
$logText    = $win.FindName('LogText')
$logScroll  = $win.FindName('LogScroll')
$aboutBtn   = $win.FindName('AboutBtn')

$script:logSb = New-Object Text.StringBuilder

function Add-UiLog([string]$m) {
    [void]$script:logSb.AppendLine(("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m))
    $logText.Text = $script:logSb.ToString()
    if ($logScroll) { $logScroll.ScrollToEnd() }
    Write-Log $m
}

function Update-Ui {
    $st = Get-AceStatus
    $statusT.Text = $st.Title
    $statusD.Text = $st.Detail
    $exeT.Text = if ($st.ExeSize -lt 0) { '—' } else { ('{0:F2} MB' -f ($st.ExeSize / 1MB)) }
    $bakT.Text = if ($st.BakSize -lt 0) { '—' } else { ('{0:F2} MB' -f ($st.BakSize / 1MB)) }
    $procT.Text = if ($st.Running) { "运行中 #$($st.ProcId)" } else { '未运行' }

    $color = switch ($st.State) {
        'Enabled'  { '#16A34A' }
        'Disabled' { '#D97706' }
        'Broken'   { '#DC2626' }
        default    { '#9CA3AF' }
    }
    $brush = New-Object Windows.Media.SolidColorBrush ([Windows.Media.ColorConverter]::ConvertFromString($color))
    $dot.Fill = $brush
    $toggle.IsChecked = ($st.State -eq 'Disabled')
}

$applyBtn.Add_Click({
    $wantDisable = [bool]$toggle.IsChecked
    $st = Get-AceStatus
    if ($wantDisable -and $st.State -eq 'Disabled') { Add-UiLog '已是禁用状态，无需操作'; return }
    if (-not $wantDisable -and $st.State -eq 'Enabled') { Add-UiLog '已是启用状态，无需操作'; return }

    Add-UiLog $(if ($wantDisable) { '正在禁用 ACE…' } else { '正在恢复 ACE…' })
    $applyBtn.IsEnabled = $false
    try {
        $r = Invoke-AceOperation -disable $wantDisable
        Add-UiLog $r.Msg
        [System.Windows.MessageBox]::Show($win, $r.Msg, $(if($r.Ok){'成功'}else{'失败'}),
            'OK', $(if($r.Ok){'Information'}else{'Warning'})) | Out-Null
    } finally {
        Update-Ui
        $applyBtn.IsEnabled = $true
    }
})

$refreshBtn.Add_Click({ Update-Ui; Add-UiLog '已刷新状态' })

$openBtn.Add_Click({
    try {
        if (-not (Test-Path -LiteralPath $AceDir)) {
            [System.Windows.MessageBox]::Show($win, "目录不存在：`n$AceDir", '打开目录', 'OK', 'Warning') | Out-Null
            return
        }
        # 提权进程里拉 explorer.exe，用 ShellExecute 走系统外壳
        $shell = New-Object -ComObject Shell.Application
        $shell.Explore($AceDir)
        Add-UiLog '已打开安装目录'
    } catch {
        Add-UiLog ('打开目录失败: ' + $_.Exception.Message)
        [System.Windows.MessageBox]::Show($win, $_.Exception.Message, '打开目录失败', 'OK', 'Error') | Out-Null
    }
})

$aboutBtn.Add_Click({
    $msg = @"
F**kace v3.0

AntiCheatExpert 开关工具。
通过把 ACE-Tray.exe 换成空白文件来关闭 ACE 的托盘与 UI 层，
随时可一键恢复。原文件全程只是改名存放，不会被删除。

作者：pORSERX
方案：PowerShell + WPF（启动时请求一次管理员权限）

日志：$LogFile

注意：只处理 ACE-Tray.exe。
内核驱动 ACE-BOOT.sys 仍会随系统加载；
ACE 更新或游戏启动时可能自动恢复原程序。
"@
    [System.Windows.MessageBox]::Show($win, $msg, '关于', 'OK', 'Information') | Out-Null
})

$win.Add_Loaded({
    Update-Ui
    Add-UiLog 'F**kace v3.0 已启动（管理员权限）'
})

[void]$win.ShowDialog()

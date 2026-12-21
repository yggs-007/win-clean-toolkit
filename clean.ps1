#requires -Version 5.1
<#
.SYNOPSIS
    Windows 安全清理脚本：临时文件、浏览器缓存、应用更新包缓存、系统更新残留。

.DESCRIPTION
    默认（不带参数）：只清理当前用户级别的缓存与临时文件，不需要管理员权限。
    -System ：另外清理系统级缓存（Windows 更新缓存、WinRE 残留、系统日志、
              NVIDIA 更新包、传递优化缓存等）。需要管理员权限，会自动弹出 UAC。
    -DryRun ：预览模式，只统计可释放大小，不删除任何文件。
    -NoElevate：内部参数（提权后使用），可忽略。

    本脚本不会删除已安装的软件、游戏，以及桌面/文档/下载里的个人文件。

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\clean.ps1 -DryRun
    powershell -ExecutionPolicy Bypass -File .\clean.ps1
    powershell -ExecutionPolicy Bypass -File .\clean.ps1 -System

.NOTES
    适用系统：Windows 10 / 11
    建议：运行前关闭浏览器；系统级清理前保存好正在编辑的文件。
#>
[CmdletBinding()]
param(
    [switch]$System,
    [switch]$DryRun,
    [switch]$NoElevate,
    [string]$LogPath = (Join-Path $env:TEMP 'win-clean-toolkit.log')
)

$ErrorActionPreference = 'SilentlyContinue'
$script:Results = @()
$script:TotalFreed = 0
$script:LogLines = @()

function Write-Log([string]$Message) {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $Message
    $script:LogLines += $line
    Write-Host $line
}

function Test-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Format-Size([double]$Bytes) {
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N1} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N0} KB' -f ($Bytes / 1KB)) }
    return '0 KB'
}

function Get-Bytes([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return [double]0 }
    $sum = (Get-ChildItem -LiteralPath $Path -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
    if ($null -eq $sum) { return [double]0 }
    return [double]$sum
}

function Add-Row([string]$Item, [double]$Size, [string]$Freed, [string]$State) {
    $script:Results += [pscustomobject]@{
        '项目'   = $Item
        '可释放' = (Format-Size $Size)
        '已释放' = $Freed
        '结果'   = $State
    }
}

# 删除整个目录（或只清空目录里的内容）；先统计再删，记录释放量
function Remove-Dir([string]$Path, [string]$Label, [switch]$ContentsOnly) {
    if (-not (Test-Path -LiteralPath $Path)) { return }
    $before = Get-Bytes $Path
    if ($DryRun) { Add-Row $Label $before '-' '预览'; return }
    if ($ContentsOnly) {
        Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    } else {
        & cmd.exe /c ('rd /s /q "' + $Path + '"') 2>$null | Out-Null
    }
    $after = Get-Bytes $Path
    $freed = [Math]::Max(0, $before - $after)
    $script:TotalFreed += $freed
    $state = '完成'
    if (-not $ContentsOnly -and (Test-Path -LiteralPath $Path)) { $state = '部分残留（被占用）' }
    Add-Row $Label $before (Format-Size $freed) $state
}

# 只删除目录中 N 天以前的旧项目（可排除匹配的文件名）
function Remove-OldItems([string]$Dir, [int]$Days, [string]$Label, [string]$Exclude = '') {
    if (-not (Test-Path -LiteralPath $Dir)) { return }
    $cutoff = (Get-Date).AddDays(-$Days)
    $items = Get-ChildItem -LiteralPath $Dir -Force -ErrorAction SilentlyContinue | Where-Object {
        $_.LastWriteTime -lt $cutoff -and (-not $Exclude -or $_.Name -notmatch $Exclude)
    }
    if (-not $items) { return }
    $bytes = 0
    foreach ($it in $items) {
        if ($it.PSIsContainer) { $bytes += Get-Bytes $it.FullName } else { $bytes += $it.Length }
    }
    if ($DryRun) { Add-Row $Label $bytes '-' '预览'; return }
    $before = Get-Bytes $Dir
    $items | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    $after = Get-Bytes $Dir
    $freed = [Math]::Max(0, $before - $after)
    $script:TotalFreed += $freed
    Add-Row $Label $bytes (Format-Size $freed) '完成'
}

# ============================================================
# 开始
# ============================================================
$startFreeC = [double](Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'").FreeSpace
$startFreeD = [double](Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='D:'").FreeSpace

if ($DryRun) {
    Write-Log 'Windows 清理 — 预览模式（只统计，不删除）'
} elseif ($System) {
    Write-Log 'Windows 清理 — 用户级 + 系统级'
} else {
    Write-Log 'Windows 清理 — 用户级（无需管理员）'
}

# ------------------------------------------------------------
# 1) 用户级（不需要管理员）
# ------------------------------------------------------------
Write-Log '--- 用户级缓存 ---'

# 用户 TEMP：只删 1 天前的旧文件；保留 AutoCAD 的 .bak / .sv$ 等临时备份
Remove-OldItems $env:TEMP 1 '用户 TEMP 旧文件（>1 天）' '\.(bak|sv\$|dwg)$'

# 浏览器缓存（Edge / Chrome）——运行前请关闭浏览器
$edge = Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\User Data\Default'
foreach ($sub in @('Cache', 'Code Cache', 'GPUCache')) {
    Remove-Dir (Join-Path $edge $sub) ("Edge 缓存：" + $sub) -ContentsOnly
}
$chrome = Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data\Default'
foreach ($sub in @('Cache', 'Code Cache', 'GPUCache')) {
    Remove-Dir (Join-Path $chrome $sub) ("Chrome 缓存：" + $sub) -ContentsOnly
}

# 应用更新包缓存 / 着色器缓存（删了不影响软件，只是下次更新要重新下载）
$updaters = @(
    @{ Label = 'DeepSeek 更新包缓存'; Path = (Join-Path $env:LOCALAPPDATA '@deepseek-aidsh-desktop-updater') },
    @{ Label = '完美世界竞技平台更新包缓存'; Path = (Join-Path $env:LOCALAPPDATA 'perfectworldarena-updater') },
    @{ Label = '豆包更新包缓存'; Path = (Join-Path $env:LOCALAPPDATA 'Doubao\User Data\update\update_download') },
    @{ Label = '飞书更新包缓存'; Path = (Join-Path $env:APPDATA 'LarkShell\update\update_downloading') },
    @{ Label = 'D3D 着色器缓存'; Path = (Join-Path $env:LOCALAPPDATA 'D3DSCache') },
    @{ Label = 'NVIDIA DX 缓存'; Path = (Join-Path $env:LOCALAPPDATA 'NVIDIA\DXCache') },
    @{ Label = 'NVIDIA GL 缓存'; Path = (Join-Path $env:LOCALAPPDATA 'NVIDIA\GLCache') }
)
foreach ($u in $updaters) { Remove-Dir $u.Path $u.Label }

# 回收站
$rbBefore = (Get-Bytes 'C:\$Recycle.Bin') + (Get-Bytes 'D:\$Recycle.Bin')
if ($DryRun) {
    if ($rbBefore -gt 0) { Add-Row '回收站（C/D）' $rbBefore '-' '预览' }
} elseif ($rbBefore -gt 0) {
    Clear-RecycleBin -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 800
    $rbAfter = (Get-Bytes 'C:\$Recycle.Bin') + (Get-Bytes 'D:\$Recycle.Bin')
    $rbFreed = [Math]::Max(0, $rbBefore - $rbAfter)
    $script:TotalFreed += $rbFreed
    Add-Row '回收站（C/D）' $rbBefore (Format-Size $rbFreed) '完成'
}

# ------------------------------------------------------------
# 2) 系统级（需要管理员）
# ------------------------------------------------------------
if ($System) {
    if (-not (Test-Admin)) {
        if ($NoElevate) {
            Write-Host '需要管理员权限：请右键“以管理员身份运行”，或运行 clean-system.bat。'
            exit 1
        }
        Write-Host '系统级清理需要管理员权限，正在弹出 UAC 提权窗口（请点“是”）...'
        $argLine = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -System -NoElevate'
        if ($DryRun) { $argLine += ' -DryRun' }
        $p = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argLine -PassThru
        $p.WaitForExit()
        exit
    }

    Write-Log '--- 系统级缓存（管理员）---'

    # 临时停止 Windows 更新相关服务（清理完会重启它们）
    foreach ($svc in @('wuauserv', 'bits', 'UsoSvc', 'dosvc')) {
        Stop-Service -Name $svc -Force -ErrorAction SilentlyContinue
    }
    Get-Process MoUsoCoreWorker, usoclient, wuauclt -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2

    Remove-Dir 'C:\Windows\SoftwareDistribution.old' 'Windows 更新旧缓存（SoftwareDistribution.old）'
    Remove-Dir 'C:\Windows\SoftwareDistribution\Download' 'Windows 更新下载缓存（Download）'
    Remove-Dir 'C:\$WinREAgent' 'Windows 恢复环境残留（$WinREAgent）'
    Remove-Dir 'C:\ProgramData\NVIDIA Corporation\NVIDIA App\UpdateFramework' 'NVIDIA 更新包缓存'
    Remove-Dir 'D:\DeliveryOptimization' 'D 盘传递优化缓存（DeliveryOptimization）'
    Remove-Dir 'C:\Windows\Minidump' '系统蓝屏小转储（Minidump）'
    Remove-Dir 'C:\Windows\System32\AMD\EeuDumps' 'AMD 显卡转储日志' -ContentsOnly
    Remove-OldItems 'C:\Windows\Temp' 1 'Windows TEMP 旧文件（>1 天）'
    Remove-OldItems 'C:\Windows\Logs' 1 'Windows 旧日志（>1 天）'

    foreach ($svc in @('bits', 'wuauserv', 'UsoSvc', 'dosvc')) {
        Start-Service -Name $svc -ErrorAction SilentlyContinue
    }
}

# ------------------------------------------------------------
# 3) 汇总
# ------------------------------------------------------------
Write-Log '=== 清理结果 ==='
if ($script:Results.Count -gt 0) {
    $script:Results | Format-Table -AutoSize | Out-String -Width 200 | Write-Host
} else {
    Write-Host '没有发现可清理的项目。'
}

$endFreeC = [double](Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'").FreeSpace
$endFreeD = [double](Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='D:'").FreeSpace
Write-Log ('合计释放约 ' + (Format-Size $script:TotalFreed))
Write-Log ('C 盘空闲：' + (Format-Size $startFreeC) + ' -> ' + (Format-Size $endFreeC))
Write-Log ('D 盘空闲：' + (Format-Size $startFreeD) + ' -> ' + (Format-Size $endFreeD))

try {
    $script:LogLines | Out-File -FilePath $LogPath -Append -Encoding UTF8
    Write-Host ('日志已保存：' + $LogPath)
} catch { }

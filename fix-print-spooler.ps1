#requires -Version 5.1
<#
.SYNOPSIS
    修复打印机队列卡死（任务一直“错误 / 删除中 / 正在打印”不动）。

.DESCRIPTION
    停止 Print Spooler 服务 → 清空 C:\Windows\System32\spool\PRINTERS 里的卡住文件 → 重新启动服务。
    只清空打印队列，不会删除打印机、驱动或任何文档文件。
    需要管理员权限（会自动弹出 UAC）。

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\fix-print-spooler.ps1
#>
[CmdletBinding()]
param([switch]$NoElevate)

function Test-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-Admin)) {
    if ($NoElevate) { Write-Host '请以管理员身份运行本脚本。'; exit 1 }
    $argLine = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -NoElevate'
    Write-Host '需要管理员权限，正在弹出 UAC（请点“是”）...'
    Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argLine
    exit
}

Write-Host '正在停止 Print Spooler 服务...'
try { Stop-Service -Name Spooler -Force -ErrorAction Stop } catch { Write-Host ('停止失败：' + $_.Exception.Message) }
Start-Sleep -Seconds 2

$spool = 'C:\Windows\System32\spool\PRINTERS'
Get-ChildItem -LiteralPath $spool -Force -ErrorAction SilentlyContinue | ForEach-Object {
    Write-Host ('删除卡住的 spool 文件：' + $_.Name)
    Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
}

Write-Host '正在启动 Print Spooler 服务...'
try { Start-Service -Name Spooler -ErrorAction Stop } catch { Write-Host ('启动失败：' + $_.Exception.Message) }
Start-Sleep -Seconds 3

Write-Host '当前打印机状态：'
Get-Printer -ErrorAction SilentlyContinue | Select-Object Name, DriverName, PortName, PrinterStatus, JobCount | Format-Table -AutoSize | Out-String -Width 200 | Write-Host
Write-Host '完成。请重新打印一次试试。'

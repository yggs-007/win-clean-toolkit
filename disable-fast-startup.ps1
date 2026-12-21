#requires -Version 5.1
<#
.SYNOPSIS
    关闭（或重新开启）Windows 的“快速启动”（Fast Startup）。

.DESCRIPTION
    快速启动本质是“混合关机”：关机时把内核状态保存到 hiberfil.sys，下次开机再恢复。
    它可能导致桌面图标位置丢失、部分驱动状态异常等问题。
    本脚本把 HiberbootEnabled 设为 0，让“关机”变成真正的完全关机；
    不会关闭“休眠”功能（合盖休眠仍可用）。

    需要管理员权限；会自动弹出 UAC。

.PARAMETER Enable
    加上这个开关可重新开启快速启动。

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\disable-fast-startup.ps1
    powershell -ExecutionPolicy Bypass -File .\disable-fast-startup.ps1 -Enable
#>
[CmdletBinding()]
param([switch]$Enable, [switch]$NoElevate)

$ErrorActionPreference = 'Stop'

function Test-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-Admin)) {
    if ($NoElevate) { Write-Host '请以管理员身份运行本脚本。'; exit 1 }
    $argLine = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -NoElevate'
    if ($Enable) { $argLine += ' -Enable' }
    Write-Host '需要管理员权限，正在弹出 UAC（请点“是”）...'
    Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argLine
    exit
}

$regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power'
$before = (Get-ItemProperty -Path $regPath -Name HiberbootEnabled -ErrorAction SilentlyContinue).HiberbootEnabled

$target = 0
if ($Enable) { $target = 1 }

if ($null -eq $before) {
    New-ItemProperty -Path $regPath -Name HiberbootEnabled -Value $target -PropertyType DWord -Force | Out-Null
} else {
    Set-ItemProperty -Path $regPath -Name HiberbootEnabled -Value $target -Type DWord
}
$after = (Get-ItemProperty -Path $regPath -Name HiberbootEnabled -ErrorAction SilentlyContinue).HiberbootEnabled

Write-Host ('HiberbootEnabled: ' + $before + ' -> ' + $after)
if ($after -eq 0) {
    Write-Host '快速启动已关闭（下次关机为真正完全关机；休眠功能仍可用）。'
} else {
    Write-Host '快速启动已开启。'
}

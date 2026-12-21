# win-clean-toolkit

> Windows 10/11 安全清理 & 系统维护脚本集 —— **只清缓存与垃圾，不删软件、不动个人文件。**

一套给普通用户用的 PowerShell 小工具：清理 C/D 盘的临时文件、浏览器缓存、Windows 更新残留，
并提供「关闭快速启动」「修复打印队列卡死」两个维护脚本。

## 包含的脚本

| 文件 | 作用 | 需要管理员 |
|---|---|---|
| `clean.ps1` | 清理用户级缓存/临时文件；加 `-System` 清理系统级缓存 | 用户级：否；系统级：是 |
| `clean-system.bat` | 双击即提权运行 `clean.ps1 -System` | 是（UAC） |
| `disable-fast-startup.ps1` | 关闭「快速启动」；加 `-Enable` 可恢复 | 是（UAC） |
| `fix-print-spooler.ps1` | 打印任务卡在「错误/删除中」时，重启打印服务并清空卡住的任务 | 是（UAC） |

## 快速开始

> 需要 Windows PowerShell 5.1（Win10/11 自带）。从 GitHub 下载本仓库（Code → Download ZIP）解压到任意目录。

### 1) 先预览（安全，不删除任何东西）

```powershell
powershell -ExecutionPolicy Bypass -File .\clean.ps1 -DryRun
powershell -ExecutionPolicy Bypass -File .\clean.ps1 -System -DryRun
```

### 2) 用户级清理（不需要管理员，最安全）

```powershell
powershell -ExecutionPolicy Bypass -File .\clean.ps1
```

### 3) 用户级 + 系统级清理（会弹 UAC）

- 双击 `clean-system.bat`（推荐）
- 或者：在**管理员** PowerShell 里运行

```powershell
powershell -ExecutionPolicy Bypass -File .\clean.ps1 -System
```

### 4) 其它维护脚本

```powershell
# 关闭“快速启动”（真关机，桌面图标位置更不容易丢；保留休眠功能）
powershell -ExecutionPolicy Bypass -File .\disable-fast-startup.ps1

# 重新开启快速启动
powershell -ExecutionPolicy Bypass -File .\disable-fast-startup.ps1 -Enable

# 打印队列卡死（任务一直“错误/删除中”）
powershell -ExecutionPolicy Bypass -File .\fix-print-spooler.ps1
```

## 清理什么？

**用户级 `clean.ps1`（默认）：**
- 用户 `%TEMP%` 中 **1 天以前**的旧文件（保留 AutoCAD 的 `.bak / .sv$` 临时备份）
- Edge / Chrome 的 `Cache`、`Code Cache`、`GPUCache`
- 应用更新包缓存：DeepSeek、完美世界竞技平台、豆包、飞书
- D3D 着色器缓存、NVIDIA DX / GL 缓存
- 回收站（C / D）

**系统级 `clean.ps1 -System`：**
- `C:\Windows\SoftwareDistribution.old`、`SoftwareDistribution\Download`（Windows 更新缓存）
- `C:\$WinREAgent`（Windows 恢复环境残留）
- `C:\ProgramData\NVIDIA Corporation\NVIDIA App\UpdateFramework`（NVIDIA 更新包）
- `D:\DeliveryOptimization`（传递优化缓存）
- `C:\Windows\Minidump`、`C:\Windows\System32\AMD\EeuDumps`（崩溃/显卡转储日志）
- `C:\Windows\Temp`、`C:\Windows\Logs` 中 **1 天以前**的旧文件

清理系统级缓存时会**临时停止** Windows 更新相关服务（wuauserv / bits / UsoSvc / dosvc），
清完自动启动。

## 不清理什么（安全承诺）

- ❌ 已安装的软件、游戏（WeGame / Steam / 浏览器安装目录等）
- ❌ 桌面、文档、下载里的个人文件
- ❌ Windows 系统组件、驱动、程序文件
- ❌ 打印机配置、驱动
- ❌ TEMP 中 1 天内的文件、AutoCAD 临时备份

## 注意事项

1. **先 `-DryRun` 预览**，确认要清理的项目后再正式执行。
2. 清理浏览器缓存前请**关闭浏览器**，否则文件被占用删不掉（显示"部分残留"）。
3. 系统级清理前**保存好正在编辑的文件**（更新服务会被短暂停止）。
4. 清理日志：`%TEMP%\win-clean-toolkit.log`。
5. 系统级缓存清理后，Windows 更新可能变慢一点（缓存没了会重新下载），属正常现象。
6. 本脚本在 Windows 11 上实测通过；Windows 10 理论兼容，但未专门测试。
7. 杀毒软件可能对"删除系统缓存"的脚本报警，属正常；脚本内容全部开源可审查。

## 免责声明

脚本按"现状"提供，作者不对使用造成的任何数据丢失或系统问题负责。
清理操作不可逆（回收站会被清空），请自行确认重要文件已备份。

## License

[MIT](LICENSE)

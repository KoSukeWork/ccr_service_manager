<#
.CLAUDE.md
Claude Code Router 管理脚本 (Windows版本)
用于管理Node.js的CCR服务后台运行
#>

param(
    [Parameter(Mandatory=$false, Position=0)]
    [ValidateSet("start", "stop", "restart", "status", "logs", "errors", "clean", "help")]
    [string]$Command = "status",

    [Parameter(Mandatory=$false)]
    [string]$CCRPath = "ccr",

    [Parameter(Mandatory=$false)]
    [string]$WorkingDir = ".",

    [Parameter(Mandatory=$false)]
    [switch]$EnableLogging
)

# 配置
$PID_FILE = "ccr_manager.pid"
$MANAGER_LOG = "ccr_manager.log"
$MANAGER_ERROR_LOG = "ccr_manager_error.log"
$DAEMON_PID_FILE = "daemon.pid"
$HEALTH_CHECK_INTERVAL = 30

# 设置工作目录
Set-Location $WorkingDir

# 颜色输出函数
function Write-ColoredOutput {
    param(
        [string]$Message,
        [string]$Color = "White"
    )

    $originalColor = $Host.UI.RawUI.ForegroundColor
    $Host.UI.RawUI.ForegroundColor = $Color
    Write-Output $Message
    $Host.UI.RawUI.ForegroundColor = $originalColor
}

# 日志函数
function Write-Log {
    param(
        [string]$Message,
        [string]$Level = "INFO"
    )

    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logEntry = "[$timestamp] [$Level] $Message"

    # 根据级别选择颜色
    if ($Level -eq "ERROR") {
        Write-ColoredOutput $logEntry "Red"
    } elseif ($Level -eq "WARN") {
        Write-ColoredOutput $logEntry "Yellow"
    } else {
        Write-ColoredOutput $logEntry "Green"
    }

    # 只有在启用日志记录时才写入文件
    if ($EnableLogging) {
        if ($Level -eq "ERROR") {
            Add-Content -Path $MANAGER_ERROR_LOG -Value $logEntry
        } elseif ($Level -eq "WARN") {
            Add-Content -Path $MANAGER_LOG -Value $logEntry
        } else {
            Add-Content -Path $MANAGER_LOG -Value $logEntry
        }
    }
}

# 检查进程是否运行
function Test-Running {
    if (Test-Path $PID_FILE) {
        $processId = Get-Content $PID_FILE
        $process = Get-Process -Id $processId -ErrorAction SilentlyContinue
        if ($process -and $process.ProcessName -eq "node") {
            return $true
        } else {
            # PID文件存在但进程不存在，清理僵尸文件
            Remove-Item $PID_FILE -Force -ErrorAction SilentlyContinue
            return $false
        }
    }
    return $false
}

# 启动服务
function Start-Service {
    if (Test-Running) {
        $processId = Get-Content $PID_FILE
        Write-Log "CCR 服务已在运行 (PID: $processId)"
        return $true
    }

    Write-Log "启动 CCR 服务..."

    # 清理旧日志文件
    Clear-Content $MANAGER_LOG -ErrorAction SilentlyContinue
    Clear-Content $MANAGER_ERROR_LOG -ErrorAction SilentlyContinue

    try {
        # 检查CCR命令是否可用
        $ccrCommand = Get-Command $CCRPath -ErrorAction SilentlyContinue
        if (-not $ccrCommand) {
            Write-Log "CCR命令不存在: $CCRPath" "ERROR"
            Write-Log "请确保CCR命令已安装并在PATH中" "ERROR"
            return $false
        }

        Write-Log "使用CCR命令: $($ccrCommand.Source)"

        # 创建一个VBScript来完全隐藏窗口并独立运行
        $vbsContent = @"
Set WshShell = CreateObject("WScript.Shell")
WshShell.Run "cmd /c $CCRPath start", 0, false
"@
        $vbsFile = "$env:TEMP\ccr_launcher.vbs"
        $vbsContent | Out-File -FilePath $vbsFile -Encoding ASCII

        # 使用VBScript启动CCR，完全隐藏且独立
        $process = Start-Process -FilePath "wscript.exe" -ArgumentList $vbsFile -PassThru

        # 等待CCR启动
        Start-Sleep -Seconds 5

        # 查找CCR进程（查找包含claude-code-router的node进程）
        $ccrProcesses = Get-Process | Where-Object {
            $_.ProcessName -eq "node" -and $_.CommandLine -like "*claude-code-router*"
        }

        if ($ccrProcesses) {
            # 取得最新的CCR进程
            $ccrProcess = $ccrProcesses | Sort-Object StartTime -Descending | Select-Object -First 1
            $ccrProcess.Id | Out-File -FilePath $PID_FILE

            Write-Log "CCR 服务启动成功 (PID: $($ccrProcess.Id))" "WARN"

            # 清理临时文件
            Remove-Item $vbsFile -Force -ErrorAction SilentlyContinue

            # 启动守护进程
            Start-Daemon

            return $true
        }
    }
    catch {
        Write-Log "CCR 服务启动失败: $_" "ERROR"
        return $false
    }

    Write-Log "CCR 服务启动失败" "ERROR"
    Remove-Item $PID_FILE -Force -ErrorAction SilentlyContinue
    return $false
}

# 停止服务
function Stop-Service {
    # 先尝试使用CCR自己的stop命令
    try {
        $ccrCommand = Get-Command $CCRPath -ErrorAction SilentlyContinue
        if ($ccrCommand) {
            Write-Log "使用CCR stop命令停止服务..."
            Start-Process -FilePath "cmd.exe" -ArgumentList "/c", "$CCRPath stop" -NoNewWindow -Wait
        }
    }
    catch {
        Write-Log "CCR stop命令执行失败，将强制终止进程" "WARN"
    }

    if (-not (Test-Running)) {
        Write-Log "CCR 服务已停止" "WARN"
        return $true
    }

    $processId = Get-Content $PID_FILE
    Write-Log "强制终止 CCR 服务进程 (PID: $processId)..." "WARN"

    try {
        $process = Get-Process -Id $processId -ErrorAction SilentlyContinue
        if ($process) {
            # 强制终止进程
            Stop-Process -Id $processId -Force -ErrorAction SilentlyContinue

            # 等待进程退出
            for ($i = 0; $i -lt 10; $i++) {
                if (-not (Get-Process -Id $processId -ErrorAction SilentlyContinue)) {
                    break
                }
                Start-Sleep -Seconds 1
            }

            # 如果进程仍在运行，强制终止
            if (Get-Process -Id $processId -ErrorAction SilentlyContinue) {
                Write-Log "强制终止 CCR 服务" "WARN"
                taskkill /F /PID $processId 2>$null
            }
        }
    }
    catch {
        Write-Log "停止服务时出错: $_" "WARN"
    }

    # 清理文件
    Remove-Item $PID_FILE -Force -ErrorAction SilentlyContinue

    # 停止守护进程
    Stop-Daemon

    Write-Log "CCR 服务已停止" "WARN"
    return $true
}

# 重启服务
function Restart-Service {
    Stop-Service
    Start-Sleep -Seconds 2
    Start-Service
}

# 显示状态
function Show-Status {
    # 先尝试使用CCR自己的status命令
    try {
        $ccrCommand = Get-Command $CCRPath -ErrorAction SilentlyContinue
        if ($ccrCommand) {
            Write-Output "正在检查CCR服务状态..."
            $ccrStatus = cmd /c "$CCRPath status" 2>&1
            Write-ColoredOutput "CCR 内部状态:" "Cyan"
            Write-Output $ccrStatus
        }
    }
    catch {
        Write-Log "无法获取CCR内部状态" "WARN"
    }

    if (Test-Running) {
        $processId = Get-Content $PID_FILE
        $process = Get-Process -Id $processId -ErrorAction SilentlyContinue

        if ($process) {
            $startTime = $process.StartTime
            $uptime = (Get-Date) - $startTime

            Write-ColoredOutput "CCR 服务状态: 运行中" "Green"
            Write-Output "进程PID: $processId"
            Write-Output "进程名: $($process.ProcessName)"
            Write-Output "启动时间: $startTime"
            Write-Output "运行时间: $($uptime.TotalSeconds.ToString('0')) 秒"
            Write-Output "工作目录: $WorkingDir"
            Write-Output "CCR命令: $CCRPath"

            return $true
        }
    } else {
        Write-ColoredOutput "CCR 服务状态: 未运行" "Red"
        return $false
    }
}

# 启动守护进程
function Start-Daemon {
    # 避免重复启动
    if (Test-Path $DAEMON_PID_FILE) {
        $daemonPid = Get-Content $DAEMON_PID_FILE
        $daemonProcess = Get-Process -Id $daemonPid -ErrorAction SilentlyContinue
        if ($daemonProcess) {
            return
        }
    }

    # 创建守护进程脚本
    $daemonScript = @'
while ($true) {
    if (-not (Test-Running)) {
        Write-Log "CCR 服务意外退出，尝试重新启动..." "WARN"
        Start-Service
    }
    Start-Sleep -Seconds $HEALTH_CHECK_INTERVAL
}
'@

    # 在新的PowerShell窗口中启动守护进程
    $daemonProcess = Start-Process -FilePath "powershell" -ArgumentList "-Command", $daemonScript -PassThru -WindowStyle Hidden

    if ($daemonProcess) {
        $daemonProcess.Id | Out-File -FilePath $DAEMON_PID_FILE
        Write-Log "守护进程启动 (PID: $($daemonProcess.Id))" "WARN"
    }
}

# 停止守护进程
function Stop-Daemon {
    if (Test-Path $DAEMON_PID_FILE) {
        $daemonPid = Get-Content $DAEMON_PID_FILE
        $daemonProcess = Get-Process -Id $daemonPid -ErrorAction SilentlyContinue
        if ($daemonProcess) {
            Stop-Process -Id $daemonPid -Force -ErrorAction SilentlyContinue
        }
        Remove-Item $DAEMON_PID_FILE -Force -ErrorAction SilentlyContinue
        Write-Log "守护进程已停止" "WARN"
    }
}

# 查看实时日志
function Show-Logs {
    if (Test-Path $MANAGER_LOG) {
        Write-Output "显示管理器日志 (不是CCR日志):"
        Get-Content $MANAGER_LOG -Wait -Tail 20
    } else {
        Write-Output "管理器日志文件不存在: $MANAGER_LOG"
        Write-Output "注意: CCR有自己的日志管理系统"
    }
}

# 查看错误日志
function Show-ErrorLogs {
    if (Test-Path $MANAGER_ERROR_LOG) {
        Write-Output "显示管理器错误日志:"
        Get-Content $MANAGER_ERROR_LOG -Wait -Tail 20
    } else {
        Write-Output "管理器错误日志文件不存在: $MANAGER_ERROR_LOG"
    }
}

# 清理
function Clean-Files {
    Stop-Service
    Remove-Item $PID_FILE -Force -ErrorAction SilentlyContinue
    Remove-Item $MANAGER_LOG -Force -ErrorAction SilentlyContinue
    Remove-Item $MANAGER_ERROR_LOG -Force -ErrorAction SilentlyContinue
    Remove-Item $DAEMON_PID_FILE -Force -ErrorAction SilentlyContinue
    Write-Log "清理完成" "WARN"
}

# 显示帮助
function Show-Help {
    Write-Output "Claude Code Router 管理脚本 (Windows版本)"
    Write-Output ""
    Write-Output "用法: .\ccr_manager.ps1 [命令] [-EnableLogging]"
    Write-Output ""
    Write-Output "命令:"
    Write-Output "  start    - 启动 CCR 服务"
    Write-Output "  stop     - 停止 CCR 服务"
    Write-Output "  restart  - 重启 CCR 服务"
    Write-Output "  status   - 查看服务状态"
    Write-Output "  logs     - 查看管理器实时日志"
    Write-Output "  errors   - 查看管理器错误日志"
    Write-Output "  clean    - 清理所有文件"
    Write-Output "  help     - 显示此帮助"
    Write-Output ""
    Write-Output "参数:"
    Write-Output "  -EnableLogging  - 启用日志记录到文件"
    Write-Output ""
    Write-Output "注意: 此脚本管理CCR进程的生命周期，CCR使用自己的日志系统"
    Write-Output "      默认情况下不产生日志文件，只有使用-EnableLogging时才记录"
}

# 主程序
switch ($Command) {
    "start" {
        Start-Service
    }
    "stop" {
        Stop-Service
    }
    "restart" {
        Restart-Service
    }
    "status" {
        Show-Status
    }
    "logs" {
        Show-Logs
    }
    "errors" {
        Show-ErrorLogs
    }
    "clean" {
        Clean-Files
    }
    "help" {
        Show-Help
    }
    default {
        Show-Help
    }
}
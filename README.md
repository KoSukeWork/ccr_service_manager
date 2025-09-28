# Claude Code Router Manager (Windows)

Windows版本@musistudio/claude-code-router后台运行管理工具。

## 功能特性

### 服务管理
- ✅ 后台启动CCR服务器
- ✅ 优雅停止服务
- ✅ 重启服务
- ✅ 实时状态查询

### 守护进程
- ✅ 自动监控服务状态
- ✅ 服务崩溃后自动重启
- ✅ 防止僵尸进程
- ✅ 隐藏运行守护进程

### 日志管理
- ✅ 管理器操作日志
- ✅ 错误日志分离
- ✅ 实时日志查看
- ✅ 彩色输出支持

### 系统特性
- ✅ Windows PowerShell支持
- ✅ 无需管理员权限
- ✅ 独立进程管理
- ✅ 与CCR原生命令集成

## 文件结构

```
ccr_service_manager/
├── README.md           # 说明文档
└── ccr_manager.ps1     # Windows管理脚本
```

## 使用方法

```powershell
# 启动服务（不产生日志）
.\ccr_manager.ps1 start

# 启动服务并启用日志记录
.\ccr_manager.ps1 start -EnableLogging

# 查看状态
.\ccr_manager.ps1 status

# 停止服务
.\ccr_manager.ps1 stop

# 重启服务
.\ccr_manager.ps1 restart

# 查看实时日志（需要先启用日志记录）
.\ccr_manager.ps1 logs

# 查看错误日志（需要先启用日志记录）
.\ccr_manager.ps1 errors

# 清理所有文件
.\ccr_manager.ps1 clean

# 显示帮助
.\ccr_manager.ps1 help
```

## 工作原理

1. **进程管理**: 使用PID文件跟踪Node.js进程
2. **后台运行**: 使用PowerShell Start-Process实现后台运行
3. **守护进程**: 独立监控进程，定期检查服务状态
4. **日志处理**: 分离标准输出和错误输出到不同文件
5. **自动恢复**: 检测到服务崩溃时自动重启

## 生成的文件

- `ccr_manager.pid` - 主进程PID文件
- `ccr_manager.log` - 管理器日志
- `ccr_manager_error.log` - 管理器错误日志
- `daemon.pid` - 守护进程PID文件

## 注意事项

- **CCR**: @musistudio/claude-code-router，是一个Node.js包，提供Claude Code路由功能
- **原生命令**: CCR有自己的start/stop/status命令，本脚本与之集成
- **日志控制**: 默认情况下不产生任何日志文件，只有使用`-EnableLogging`参数时才记录
- **管理器日志**: 启用日志记录后，脚本会记录自身的操作日志，如启动、停止、错误等
- **日志管理**: CCR使用自己的日志管理系统，建议使用`ccr status`查看
- **命令检测**: 脚本会自动检测CCR命令是否在PATH中可用

## 特色功能

- **零依赖**: 仅需要Node.js和PowerShell
- **Windows专用**: 针对Windows系统优化
- **故障恢复**: 守护进程自动重启失败的服务
- **用户友好**: 彩色输出和详细的帮助信息
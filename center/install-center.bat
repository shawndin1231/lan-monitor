@echo off
chcp 65001 >nul
echo 正在安装 Lan Monitor Center 计划任务...

set TASK_NAME=LanMonitorCenter
set SCRIPT_PATH=%~dp0center.ps1

:: 检查是否以管理员身份运行
net session >nul 2>&1
if %errorLevel% == 0 (
    echo 管理员权限确认。
) else (
    echo 请以管理员身份运行此脚本！
    pause
    exit /b 1
)

:: 创建计划任务，每 1 分钟执行一次
schtasks /create /tn "%TASK_NAME%" /tr "powershell.exe -ExecutionPolicy Bypass -WindowStyle Hidden -File \"%SCRIPT_PATH%\"" /sc minute /mo 1 /ru SYSTEM /f

if %errorLevel% == 0 (
    echo 安装成功！计划任务 [%TASK_NAME%] 已创建，每分钟运行一次。
) else (
    echo 安装失败，请检查错误信息。
)
pause

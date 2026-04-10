@echo off
chcp 65001 >nul
echo 正在卸载 Lan Monitor Center 计划任务...

set TASK_NAME=LanMonitorCenter

:: 检查是否以管理员身份运行
net session >nul 2>&1
if %errorLevel% == 0 (
    echo 管理员权限确认。
) else (
    echo 请以管理员身份运行此脚本！
    pause
    exit /b 1
)

schtasks /delete /tn "%TASK_NAME%" /f

if %errorLevel% == 0 (
    echo 卸载成功！计划任务 [%TASK_NAME%] 已删除。
) else (
    echo 卸载失败，任务可能不存在或没有权限。
)
pause

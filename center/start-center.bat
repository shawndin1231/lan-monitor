@echo off
chcp 65001 >nul
echo 正在手动触发 Lan Monitor Center 脚本...

set SCRIPT_PATH=%~dp0center.ps1

powershell.exe -ExecutionPolicy Bypass -File "%SCRIPT_PATH%"

echo.
echo 执行完成。
pause

@echo off
chcp 65001 >nul
echo ========================================
echo Starting LAN Monitor Agent Manually...
echo ========================================

set "SCRIPT_DIR=%~dp0"
set "PS_SCRIPT=%SCRIPT_DIR%agent.ps1"

if not exist "%PS_SCRIPT%" (
    echo Error: agent.ps1 not found in %SCRIPT_DIR%
    pause
    exit /b 1
)

powershell.exe -ExecutionPolicy Bypass -NoProfile -File "%PS_SCRIPT%"

if %ERRORLEVEL% equ 0 (
    echo.
    echo Agent execution completed successfully.
) else (
    echo.
    echo Agent execution failed. Please check the errors above.
)
pause

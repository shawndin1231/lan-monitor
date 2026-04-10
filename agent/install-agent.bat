@echo off
chcp 65001 >nul
echo ========================================
echo Installing LAN Monitor Agent...
echo ========================================

set "SCRIPT_DIR=%~dp0"
set "PS_SCRIPT=%SCRIPT_DIR%agent.ps1"

if not exist "%PS_SCRIPT%" (
    echo Error: agent.ps1 not found in %SCRIPT_DIR%
    pause
    exit /b 1
)

:: Create scheduled task to run every 5 minutes under SYSTEM account
schtasks /create /tn "LANMonitorAgent" /tr "powershell.exe -ExecutionPolicy Bypass -WindowStyle Hidden -File \"%PS_SCRIPT%\"" /sc minute /mo 5 /ru "SYSTEM" /f

if %ERRORLEVEL% equ 0 (
    echo Agent installed successfully. Scheduled to run every 5 minutes.
) else (
    echo Failed to install Agent. Please ensure you are running this script as Administrator.
)
pause

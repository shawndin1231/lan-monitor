@echo off
chcp 65001 >nul
echo ========================================
echo Uninstalling LAN Monitor Agent...
echo ========================================

:: Delete scheduled task
schtasks /delete /tn "LANMonitorAgent" /f

if %ERRORLEVEL% equ 0 (
    echo Agent uninstalled successfully.
) else (
    echo Failed to uninstall Agent. Please ensure you are running this script as Administrator.
)
pause

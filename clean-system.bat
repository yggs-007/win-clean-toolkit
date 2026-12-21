@echo off
rem Windows system-level cleanup launcher (auto-elevates via UAC)
chcp 65001 >nul
net session >nul 2>&1
if %errorlevel% neq 0 (
    powershell -NoProfile -Command "Start-Process '%~f0' -Verb RunAs"
    exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0clean.ps1" -System -NoElevate
echo.
pause

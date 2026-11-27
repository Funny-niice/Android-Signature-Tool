@echo off
setlocal DisableDelayedExpansion
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0apk_tool.ps1" %*
exit /b %errorlevel%

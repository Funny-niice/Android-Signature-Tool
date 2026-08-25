@echo off
rem ASCII bootstrap for the portable core implementation.
set "DISPLAY_NAME=%~nx0"
call "%~dp0apk_tool_core.bat" %*
exit /b %errorlevel%

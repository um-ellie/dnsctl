@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0dnsctl.ps1" set %*
exit /b %ERRORLEVEL%

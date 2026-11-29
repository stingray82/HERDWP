@echo off
if /I "%~1"=="--version" goto :version
if /I "%~1"=="--help" goto :help
if /I "%~1"=="-h" goto :help
if /I "%~1"=="/?" goto :help
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0herdwp.ps1" %*
exit /b %errorlevel%

:help
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0herdwp.ps1" -Help
exit /b %errorlevel%

:version
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0herdwp.ps1" -Version
exit /b %errorlevel%

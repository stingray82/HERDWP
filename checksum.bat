@echo off
if "%~1"=="" exit /b

:loop
if "%~1"=="" goto done
set "TARGET=%~f1"
set "NAME=%~nx1"
powershell -NoProfile -Command "$f = $env:TARGET; $n = $env:NAME; $h = (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash.ToLower(); \"$h *$n\" | Out-File -LiteralPath \"$f.sha256\" -Encoding ascii"
shift
goto loop

:done
@echo off
setlocal
rem Let Windows PowerShell load its own modules when invoked from PowerShell 7.
set "PSModulePath="
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" -SourceRoot "%~dp0." -NoPauseOnError %*
set "IZIFY_INSTALL_EXIT=%ERRORLEVEL%"
echo.
if not "%IZIFY_INSTALL_EXIT%"=="0" echo Install failed. See the error above.
if not defined IZIFY_NO_PAUSE pause
exit /b %IZIFY_INSTALL_EXIT%

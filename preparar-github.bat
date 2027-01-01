@echo off
setlocal
rem Let Windows PowerShell load its own modules when invoked from PowerShell 7.
set "PSModulePath="
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\prepare-release.ps1"
set "IZIFY_RELEASE_EXIT=%ERRORLEVEL%"
if not defined IZIFY_NO_PAUSE pause
exit /b %IZIFY_RELEASE_EXIT%

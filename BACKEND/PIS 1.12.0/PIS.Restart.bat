@echo off

if not "%1"=="am_admin" (powershell start -verb runas '%0' am_admin & exit /b)

net stop PacsService

net start PacsService

if ERRORLEVEL 1 goto error
exit
:error
echo There was a problem
pause
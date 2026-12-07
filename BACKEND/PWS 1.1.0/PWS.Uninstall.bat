@ECHO OFF

if not "%1"=="am_admin" (powershell start -verb runas '%0' am_admin & exit /b)

set DOTNETFX2=%SystemRoot%\Microsoft.NET\Framework\v4.0.30319
set PATH=%PATH%;%DOTNETFX2%

echo uninstalling WindowsService
InstallUtil /u %~dp0\SignalRSelfHost.exe
echo Done.

if ERRORLEVEL 1 goto error
exit
:error
echo There was a problem
pause
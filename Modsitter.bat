@echo off
rem Drag your mod's .jar file onto this file, together with the mods it needs. Or double-click it: then it tells you what to do.
if not exist "%~dp0modsitter.ps1" (
	echo Unpack the whole zip first, then use Modsitter.bat in the new folder.
	echo.
	pause
	exit /b 2
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0modsitter.ps1" %*
set code=%errorlevel%
echo.
pause
exit /b %code%

@echo off
setlocal
cd /d "%~dp0"
if not defined GODOT_BIN (
 where.exe godot.exe >nul 2>nul
 if errorlevel 1 if exist "%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe" set "GODOT_BIN=%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
)
if not defined GODOT_BIN set "GODOT_BIN=godot"
"%GODOT_BIN%" --path "%~dp0." %*
if errorlevel 1 (
 echo Godot could not complete this command. Install Godot 4.7.2 and set GODOT_BIN to its executable path.
 pause
 exit /b 1
)

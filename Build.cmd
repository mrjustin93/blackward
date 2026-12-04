@echo off
setlocal
cd /d "%~dp0"
if not defined GODOT_BIN set "GODOT_BIN=godot"
if not exist "%~dp0build" mkdir "%~dp0build"
"%GODOT_BIN%" --headless --editor --path "%~dp0." --export-release "Windows Desktop" "%~dp0build\Blackward.exe"
if errorlevel 1 (
 echo Godot could not complete this command. Install Godot 4.7.2 and set GODOT_BIN to its executable path.
 pause
 exit /b 1
)

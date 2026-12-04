@echo off
setlocal
cd /d "%~dp0"
if not defined GODOT_BIN set "GODOT_BIN=godot"
"%GODOT_BIN%" --editor --path "%~dp0."
if errorlevel 1 (
 echo Godot could not complete this command. Install Godot 4.7.2 and set GODOT_BIN to its executable path.
 pause
 exit /b 1
)

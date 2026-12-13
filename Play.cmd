@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "BLACKWARD_ENGINE="

if defined GODOT_BIN goto configured_engine

if exist "%~dp0Godot.exe" (
    set "BLACKWARD_ENGINE=%~dp0Godot.exe"
    goto launch
)

for /f "delims=" %%G in ('where.exe godot.exe godot4.exe 2^>nul') do (
    set "BLACKWARD_ENGINE=%%G"
    goto launch
)

rem Use only the engine from an existing build, never its archived game pack.
for /d %%D in ("%~dp0build\*") do (
    if exist "%%~fD\Godot.exe" (
        set "BLACKWARD_ENGINE=%%~fD\Godot.exe"
        goto launch
    )
)

if exist "%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe" (
    set "BLACKWARD_ENGINE=%USERPROFILE%\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
    goto launch
)

echo Godot was not found. Install Godot 4.7.2 Standard, add it to PATH,
echo or set GODOT_BIN to the full path of its executable.
set "BLACKWARD_EXIT_CODE=1"
goto failed

:configured_engine
if not exist "%GODOT_BIN%" (
    echo GODOT_BIN does not point to an existing executable:
    echo "%GODOT_BIN%"
    set "BLACKWARD_EXIT_CODE=1"
    goto failed
)
for %%G in ("%GODOT_BIN%") do set "BLACKWARD_ENGINE=%%~fG"

:launch
if not exist "%~dp0project.godot" (
    echo project.godot is missing. Keep Play.cmd in the BLACKWARD project folder.
    set "BLACKWARD_EXIT_CODE=1"
    goto failed
)
pushd "%~dp0" >nul
if errorlevel 1 (
    echo Could not open the BLACKWARD project folder.
    set "BLACKWARD_EXIT_CODE=1"
    goto failed
)
rem The project main scene opens the menu for both The Wards and The Field.
"%BLACKWARD_ENGINE%" --path "%~dp0." %*
set "BLACKWARD_EXIT_CODE=%ERRORLEVEL%"
popd
if "%BLACKWARD_EXIT_CODE%"=="0" exit /b 0
echo BLACKWARD exited with Godot error code %BLACKWARD_EXIT_CODE%.

:failed
if "%~1"=="" pause
exit /b %BLACKWARD_EXIT_CODE%

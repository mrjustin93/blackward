@echo off
setlocal
set /p "BLACKWARD_TEAM_URL=Host WebSocket URL (Enter for local): "
set /p "BLACKWARD_TEAM_CODE=Team invite code: "
call "%~dp0Play.cmd" res://friends_field.tscn

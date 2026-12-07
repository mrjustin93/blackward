@echo off
setlocal
set /p "BLACKWARD_TEAM_URL=Host WebSocket URL (Enter for local): "
call "%~dp0Play.cmd" res://friends_field.tscn

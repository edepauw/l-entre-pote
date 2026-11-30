@echo off
set "GODOT=C:\Users\e.depauw\Tools\Godot_v4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%GODOT%" set "GODOT=E:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64.exe"
start "" "%GODOT%" -e --path "%~dp0"

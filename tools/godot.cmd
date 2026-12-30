@echo off
rem Wrapper so the repo does not require Godot on PATH.
rem Override with: set GODOT_BIN=D:\path\to\godot_console.exe
if not defined GODOT_BIN set "GODOT_BIN=D:\Programs\Godot\Godot_v4.7.2-stable_win64_console.exe"
"%GODOT_BIN%" %*

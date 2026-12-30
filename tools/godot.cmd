@echo off
rem Wrapper so the repo does not require Godot on PATH and stores no machine paths.
rem Local settings live in .env at the repo root (gitignored; copy .env.example), e.g.
rem   GODOT_BIN=C:\Tools\Godot\Godot_v4.7.2-stable_win64_console.exe
rem A GODOT_BIN value in .env wins over the process environment; when it is still empty,
rem godot_console.exe / godot.exe found on PATH is used.
setlocal
set "ENV_FILE=%~dp0..\.env"
if not exist "%ENV_FILE%" goto probe
for /f "usebackq eol=# tokens=1,* delims==" %%A in ("%ENV_FILE%") do if /i "%%A"=="GODOT_BIN" if not "%%B"=="" set "GODOT_BIN=%%~B"
:probe
if defined GODOT_BIN goto run
for %%B in (godot_console.exe godot.exe) do if not defined GODOT_BIN call :lookup %%B
if defined GODOT_BIN goto run
goto missing
:run
"%GODOT_BIN%" %*
exit /b %errorlevel%
:lookup
for /f "delims=" %%P in ('where %1 2^>nul') do if not defined GODOT_BIN set "GODOT_BIN=%%P"
exit /b 0
:missing
echo godot.cmd: GODOT_BIN is not set. Put it in .env (see .env.example) or in the environment. 1>&2
exit /b 1

@echo off
rem hontouniHelper build (Win64 Release). Output: Win64\Release\hontouniHelper.exe
rem Uses the Delphi command line tools (brcc32, dcc64) of Delphi 13 (37.0), or 12 (23.0) if 13 is not installed.
setlocal
cd /d "%~dp0"
set "DELPHI_BIN="
for %%V in (37.0 23.0) do if not defined DELPHI_BIN if exist "C:\Program Files (x86)\Embarcadero\Studio\%%V\bin\dcc64.exe" set "DELPHI_BIN=C:\Program Files (x86)\Embarcadero\Studio\%%V\bin"
if not defined DELPHI_BIN (
  echo Error : Delphi not found
  exit /b 1
)
rem Keep app.rc ASCII only (brcc32 garbles UTF-8). Write Japanese as UTF-16 numbers (0x672C, ...).
"%DELPHI_BIN%\brcc32.exe" -fo hontouniHelper.res app.rc
if errorlevel 1 exit /b 1
if not exist Win64\Release\dcu mkdir Win64\Release\dcu
"%DELPHI_BIN%\dcc64.exe" -B -Q -$O+ -$D- -NS"System;Winapi;System.Win;Vcl" -EWin64\Release -NUWin64\Release\dcu hontouniHelper.dpr
if errorlevel 1 exit /b 1
echo build ok: Win64\Release\hontouniHelper.exe

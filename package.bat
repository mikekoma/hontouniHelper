@echo off
rem Build and make the release zip (exe, README.html, images, LICENSE).
rem Usage : package.bat VERSION   (example: package.bat 1.1.0)
rem Output: Win64\Release\hontouniHelper_vVERSION_exe.zip
rem Requires md2html.exe in PATH.
setlocal
cd /d "%~dp0"
if "%~1"=="" (
  echo Usage : package.bat VERSION
  exit /b 1
)
set "PKG=Win64\Release\package"
set "ZIP=Win64\Release\hontouniHelper_v%~1_exe.zip"

call "%~dp0build.bat"
if errorlevel 1 exit /b 1

if exist "%PKG%" rmdir /s /q "%PKG%"
mkdir "%PKG%\images"
if errorlevel 1 exit /b 1
copy /y Win64\Release\hontouniHelper.exe "%PKG%" >nul
if errorlevel 1 exit /b 1
copy /y LICENSE "%PKG%" >nul
if errorlevel 1 exit /b 1
copy /y images\*.png "%PKG%\images" >nul
if errorlevel 1 exit /b 1
md2html.exe README.md "%PKG%\README.html"
if not exist "%PKG%\README.html" (
  echo Error : README.html was not created
  exit /b 1
)

if exist "%ZIP%" del "%ZIP%"
"%SystemRoot%\System32\tar.exe" -a -c -f "%ZIP%" -C "%PKG%" hontouniHelper.exe README.html LICENSE images
if errorlevel 1 exit /b 1
echo package ok: %ZIP%

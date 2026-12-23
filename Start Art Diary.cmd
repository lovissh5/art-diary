@echo off
rem Starts the art diary on this computer and opens it in your browser. Keep the window open while you use it.
title Art Diary
if not exist "%~dp0art-diary.html" goto unzip
if not exist "%~dp0art-diary-server.ps1" goto unzip
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0art-diary-server.ps1" -Open
if errorlevel 1 pause
exit /b
:unzip
echo Some files are missing. Unzip the whole folder first (right-click the ZIP, then Extract All), then try again.
pause

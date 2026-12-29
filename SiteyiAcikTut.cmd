@echo off
setlocal
title BankBackend - 127.0.0.1:5187 - Kapatmak icin Ctrl+C
cd /d "%~dp0" || exit /b 1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0SiteyiAcikTut.ps1"
if errorlevel 1 pause

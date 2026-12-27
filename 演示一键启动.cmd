@echo off
rem FDE project demo one-click launcher (UTF-8 menu runs inside PowerShell 7)
chcp 65001 >nul
title FDE Project Showcase Console
set "PWSH=C:\Program Files\PowerShell\7\pwsh.exe"
if not exist "%PWSH%" set "PWSH=pwsh.exe"
"%PWSH%" -NoProfile -ExecutionPolicy Bypass -NoExit -File "%~dp0scripts\demo-showcase.ps1"

@echo off
chcp 65001 >nul
title ACE 开关
cd /d "%~dp0"
start "" /min powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0Fkace.ps1"

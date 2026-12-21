@echo off
chcp 65001 >nul
cd /d "%~dp0"
if not exist "%~dp0install.ps1" (
  echo fetching installer ...
  curl -fsSL -o "%~dp0install.ps1" "https://raw.githubusercontent.com/hantanyinyue/crane-covenant/main/mcp/install/install.ps1"
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"

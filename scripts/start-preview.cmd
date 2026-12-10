@echo off
chcp 65001 >nul
cd /d "%~dp0.."
echo 极简 ERP 预览服务
echo   管理页  http://127.0.0.1:4173/
echo 关闭此窗口即停止服务
echo.
node scripts\serve.mjs ui 4173
pause

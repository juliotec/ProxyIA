@echo off
title proxy-ia-ctx (Puerto 1234 -> 1235)

set "BAT_DIR=%~dp0"
set "PYTHON_EXE=C:\Julio\Agente\Tools\Python\python.exe"
set "PROXY_SCRIPT=%BAT_DIR%proxy_ctx.py"

if not exist "%PYTHON_EXE%" (
    echo [ERROR] No se encontro python.exe en: %PYTHON_EXE%
    pause
    exit /b 1
)

if not exist "%PROXY_SCRIPT%" (
    echo [ERROR] No se encontro proxy_ctx.py en: %BAT_DIR%
    pause
    exit /b 1
)

echo Proxy activo en http://localhost:1234/v1 -^> http://127.0.0.1:1235
echo Cierra esta ventana o ejecuta el comando de reinicio sin tocar llama-server.
echo.

"%PYTHON_EXE%" -I -u -X utf8 "%PROXY_SCRIPT%"
if errorlevel 1 pause


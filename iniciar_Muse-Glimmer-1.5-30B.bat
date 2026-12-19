@echo off
title llama-server-rocm (Puerto 1235) - Muse Glimmer 1.5 (128K)

set "BAT_DIR=%~dp0"
set "LLAMA_DIR=C:\Julio\Binarios\llama-cpp"
set "MODEL_PATH=C:\Julio\Desarrollo\Modelos\Muse-Glimmer-1.5-30B-GGUF\Muse-Glimmer-1.5-30B-UD-Q3_K_XL.gguf"
set "LOG_FILE=%BAT_DIR%llama_server.log"

if not exist "%LLAMA_DIR%\llama-server.exe" (
    echo [ERROR] No se encontro llama-server.exe en: %LLAMA_DIR%
    pause
    exit /b 1
)

if not exist "%MODEL_PATH%" (
    echo [ERROR] No se encontro el modelo en: %MODEL_PATH%
    pause
    exit /b 1
)

del /q "%LOG_FILE%" 2>nul

echo Iniciando Muse-Glimmer-1.5-30B en RX 9070 XT (ROCm) - Puerto interno 1235...
echo Binario  : %LLAMA_DIR%
echo Modelo   : %MODEL_PATH%
echo Contexto : 131072 tokens (128K nativo), Salida max: 22528, KV q8_0
echo Log      : %LOG_FILE%
echo.

cd /d "%LLAMA_DIR%"
start "llama-server-rocm" /HIGH /B /WAIT "%LLAMA_DIR%\llama-server.exe" -m "%MODEL_PATH%" --alias muse-glimmer-1.5-30b -t 8 -ngl 99 --no-mmproj -lm none -lzm off -c 131072 -n 22528 -b 1024 -ub 512 -fa on -ctk q8_0 -ctv q8_0 -np 1 --temp 1.0 --top-p 0.95 --top-k 64 --presence-penalty 0.0 --repeat-penalty 1.00 --jinja --reasoning-format auto --no-reasoning-preserve --cache-ram 0 --log-file "%LOG_FILE%" --port 1235 -fit off

echo.
echo llama-server detenido. VRAM liberada.
pause

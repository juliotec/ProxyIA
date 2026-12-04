@echo off
title llama-server-rocm Inkling-2-Mini (Puerto 1235)

set "BAT_DIR=%~dp0"
set "LLAMA_DIR=C:\Julio\Binarios\llama-cpp"
set "MODEL_PATH=C:\Julio\Desarrollo\Modelos\Inkling-2-Mini-GGUF\Inkling-2-Mini-UD-Q3_K_XL.gguf"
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

echo Iniciando Inkling-2-Mini en RX 9070 XT (ROCm) - Puerto interno 1235...
echo Binario  : %LLAMA_DIR%
echo Modelo   : %MODEL_PATH%
echo Contexto : 73728 tokens (72K), KV q8_0, Looped MoE
echo Log      : %LOG_FILE%
echo.

cd /d "%LLAMA_DIR%"
"%LLAMA_DIR%\llama-server.exe" -m "%MODEL_PATH%" --alias inkling-2-mini -t 8 -ngl 99 -lm none -c 73728 -b 1024 -ub 512 -fa on -ctk q8_0 -ctv q8_0 -np 1 --temp 0.7 --top-p 0.95 --top-k 40 --min-p 0.0 --presence-penalty 0.0 --repeat-penalty 1.00 --jinja --reasoning-format auto --reasoning-budget 1024 --no-reasoning-preserve --cache-ram 0 --log-file "%LOG_FILE%" --port 1235

echo.
echo llama-server detenido. VRAM liberada.
pause

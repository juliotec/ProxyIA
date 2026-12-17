@echo off
title llama-server-rocm (Puerto 1235)

set "BAT_DIR=%~dp0"
set "LLAMA_DIR=C:\Julio\Binarios\llama-cpp"
set "MODEL_PATH=C:\Julio\Desarrollo\Modelos\Qwen3.8-27B-GGUF\Qwen3.8-27B-UD-Q3_K_XL.gguf"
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

echo Iniciando Qwen3.8-27B en RX 9070 XT (ROCm) - Puerto interno 1235...
echo Binario  : %LLAMA_DIR%
echo Modelo   : %MODEL_PATH%
echo Contexto : 73728 tokens (72K), Salida max: 22528, KV q8_0, MTP draft max 6
echo Log      : %LOG_FILE%
echo.

cd /d "%LLAMA_DIR%"
start "llama-server-rocm" /HIGH /B /WAIT "%LLAMA_DIR%\llama-server.exe" -m "%MODEL_PATH%" --alias qwen3.8-27b -t 8 -ngl 99 -lm none -lzm off -c 73728 -n 22528 -b 1024 -ub 512 -fa on -ctk q8_0 -ctv q8_0 -np 1 --spec-type draft-mtp --spec-draft-n-max 6 --temp 0.6 --top-p 0.95 --top-k 20 --min-p 0.05 --presence-penalty 0.0 --repeat-penalty 1.00 --jinja --reasoning-format deepseek --reasoning-budget 1024 --no-reasoning-preserve --cache-ram 0 --log-file "%LOG_FILE%" --port 1235 -fit off

echo.
echo llama-server detenido. VRAM liberada.
pause

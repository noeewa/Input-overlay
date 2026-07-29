@echo off
REM start_input_reader.bat
REM Menjalankan Input Reader (server.js) dengan Node.js.
REM Membuka Control Panel di browser setelah server siap.

set PROJECT_DIR=Z:\C. Alternate\Input-overlay
set PID_FILE=%PROJECT_DIR%\input-overlay.pid

REM Cek apakah sudah ada yang berjalan
if exist "%PID_FILE%" (
    set /p PID=<"%PID_FILE%"
    tasklist /FI "PID eq %PID%" 2>NUL | find /I /N "%PID%">NUL
    if "%ERRORLEVEL%"=="0" (
        echo Input Reader sudah berjalan (PID %PID%).
        echo Membuka Control Panel...
        start http://localhost:4456/control
        timeout /t 3 >nul
        exit /b
    ) else (
        echo PID file stale, menghapus...
        del /f "%PID_FILE%"
    )
)

cd /d "%PROJECT_DIR%"
echo Menjalankan Input Reader...
start "Input Reader" /B node server.js

REM Tunggu sebentar sampai server siap
timeout /t 2 /nobreak >nul

REM Buka control panel di browser
echo Membuka Control Panel...
start http://localhost:4456/control

echo.
echo Input Reader berjalan. Jangan tutup jendela CMD ini.
echo Control Panel: http://localhost:4456/control
echo Overlay untuk OBS: http://localhost:4456/
echo.
pause

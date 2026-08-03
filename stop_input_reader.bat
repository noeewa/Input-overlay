@echo off
REM stop_input_reader.bat
REM Menghentikan Input Reader dengan graceful shutdown.
REM Karena server berjalan fully-detached (tanpa console), ini adalah
REM SATU-SATUNYA cara resmi untuk menghentikannya selain Task Manager.

REM Deteksi folder project secara otomatis (tidak hardcoded)
set PROJECT_DIR=%~dp0
if %PROJECT_DIR:~-1%==\ set PROJECT_DIR=%PROJECT_DIR:~0,-1%
set PID_FILE=%PROJECT_DIR%\input-overlay.pid

if not exist "%PID_FILE%" (
    echo Input Reader tidak berjalan (PID file tidak ditemukan).
    pause
    exit /b
)

set /p PID=<"%PID_FILE%"

REM Cek apakah proses masih hidup
tasklist /FI "PID eq %PID%" 2>NUL | find /I /N "%PID%">NUL
if "%ERRORLEVEL%" NEQ "0" (
    echo Proses PID %PID% tidak ditemukan. Menghapus PID file...
    del /f "%PID_FILE%"
    pause
    exit /b
)

echo Menghentikan Input Reader (PID %PID%)...
taskkill /PID %PID% /F >nul 2>&1

REM Tunggu sebentar lalu hapus PID file
timeout /t 1 /nobreak >nul
if exist "%PID_FILE%" del /f "%PID_FILE%"

echo Input Reader dihentikan.
timeout /t 2 >nul

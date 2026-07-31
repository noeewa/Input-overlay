@echo off
REM start_input_reader.bat
REM Menjalankan Input Reader (server.js) dengan Node.js.
REM Membuka Control Panel di browser setelah server siap.
REM Versi diperbaiki: proses node dipisah dari session CMD, ada validasi node.exe.

REM Self-elevate ke Administrator kalau belum admin
net session >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    echo Meminta hak Administrator...
    powershell -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

set PROJECT_DIR=Z:\C. Alternate\Input-overlay
set PID_FILE=%PROJECT_DIR%\input-overlay.pid

REM Cari node.exe di lokasi umum kalau tidak ada di PATH
where node >nul 2>nul
if %ERRORLEVEL%==0 (
    set NODE_EXE=node
) else if exist "%ProgramFiles%\nodejs\node.exe" (
    set NODE_EXE="%ProgramFiles%\nodejs\node.exe"
) else if exist "%ProgramFiles(x86)%\nodejs\node.exe" (
    set NODE_EXE="%ProgramFiles(x86)%\nodejs\node.exe"
) else (
    echo [ERROR] node.exe tidak ditemukan di PATH maupun lokasi default.
    echo Install Node.js dari https://nodejs.org atau tambahkan ke PATH.
    pause
    exit /b 1
)

REM Cek apakah sudah ada yang berjalan
if exist "%PID_FILE%" (
    set /p PID=<"%PID_FILE%"
    tasklist /FI "PID eq %PID%" 2>NUL | find /I /N "%PID%">NUL
    if "%ERRORLEVEL%"=="0" (
        echo Input Reader sudah berjalan ^(PID %PID%^).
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

REM PENTING: TANPA /B, supaya node berjalan di window/process group sendiri,
REM tidak terikat ke session CMD ini. Window baru boleh muncul untuk mode manual.
start "Input Reader" %NODE_EXE% server.js

REM Tunggu sebentar sampai server siap
timeout /t 2 /nobreak >nul

echo Membuka Control Panel...
start http://localhost:4456/control

echo.
echo Input Reader berjalan di window terpisah "Input Reader".
echo Jendela CMD ini AMAN untuk ditutup - node.exe TIDAK akan ikut mati.
echo Control Panel: http://localhost:4456/control
echo Overlay untuk OBS: http://localhost:4456/
echo.
timeout /t 5
exit /b

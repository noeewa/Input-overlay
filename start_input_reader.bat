@echo off
setlocal enabledelayedexpansion
REM start_input_reader.bat
REM Menjalankan Input Reader (server.js) sebagai proses background yang
REM FULLY DETACHED dari console ini - tidak ada jendela node.exe sama sekali.
REM Boleh ditutup kapan saja setelah selesai, server tetap jalan.
REM Lihat Documentation/BACKGROUND_PROCESS.md untuk detail teknis.
REM
REM VERSI INI: dilengkapi error handling - output node.exe direkam ke file
REM log, lalu diverifikasi otomatis apakah proses+port benar-benar hidup.
REM Kalau gagal, error langsung ditampilkan di layar (tidak hilang diam-diam).

REM Self-elevate ke Administrator kalau belum admin
net session >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    echo Meminta hak Administrator...
    powershell -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

REM Deteksi folder project secara otomatis (tidak hardcoded)
set "PROJECT_DIR=%~dp0"
if "%PROJECT_DIR:~-1%"=="\" set "PROJECT_DIR=%PROJECT_DIR:~0,-1%"
set "PID_FILE=%PROJECT_DIR%\input-overlay.pid"
set "NODE_STDOUT=%PROJECT_DIR%\node-stdout.log"
set "NODE_STDERR=%PROJECT_DIR%\node-stderr.log"

REM %ProgramFiles(x86)% punya tanda kurung di namanya, yang bentrok dengan
REM parsing block if/else (...) di batch. Disalin dulu ke variabel biasa,
REM DI LUAR block manapun, baru dipakai di dalam if/else.
set "PF64=%ProgramFiles%"
set "PF86=%ProgramFiles(x86)%"
set "NODE_CANDIDATE_64=%PF64%\nodejs\node.exe"
set "NODE_CANDIDATE_86=%PF86%\nodejs\node.exe"

echo ========================================
echo   Input Reader - Startup
echo ========================================
echo.

REM --- Cari node.exe ---
set "NODE_EXE="
where node >nul 2>nul
if !ERRORLEVEL!==0 (
    for /f "delims=" %%N in ('where node') do if not defined NODE_EXE set "NODE_EXE=%%N"
)
if not defined NODE_EXE if exist "%NODE_CANDIDATE_64%" set "NODE_EXE=%NODE_CANDIDATE_64%"
if not defined NODE_EXE if exist "%NODE_CANDIDATE_86%" set "NODE_EXE=%NODE_CANDIDATE_86%"

if not defined NODE_EXE (
    echo [ERROR] node.exe TIDAK DITEMUKAN.
    echo   - Tidak ada di PATH
    echo   - Tidak ada di "%NODE_CANDIDATE_64%"
    echo   - Tidak ada di "%NODE_CANDIDATE_86%"
    echo.
    echo SOLUSI: Install Node.js dari https://nodejs.org, lalu restart CMD.
    pause
    exit /b 1
)
echo [OK] node.exe ditemukan: %NODE_EXE%
echo [OK] Project dir       : %PROJECT_DIR%
echo.

REM --- Pastikan file server.js memang ada di folder ini ---
if not exist "%PROJECT_DIR%\server.js" (
    echo [ERROR] server.js TIDAK DITEMUKAN di "%PROJECT_DIR%".
    echo Pastikan file .bat ini ada di dalam folder project yang sama dengan server.js.
    pause
    exit /b 1
)

REM --- Cek apakah instance lama masih berjalan ---
if exist "%PID_FILE%" (
    set /p OLDPID=<"%PID_FILE%"
    tasklist /FI "PID eq !OLDPID!" 2>NUL | find /I /N "!OLDPID!">NUL
    if "!ERRORLEVEL!"=="0" (
        echo [INFO] Input Reader sudah berjalan ^(PID !OLDPID!^).
        echo Membuka Control Panel...
        start http://localhost:4456/control
        timeout /t 3 >nul
        exit /b
    ) else (
        echo [INFO] PID file basi ^(proses !OLDPID! sudah tidak hidup^), menghapus...
        del /f "%PID_FILE%"
    )
)

REM --- Bersihkan log lama supaya tidak baca error dari run sebelumnya ---
del /f "%NODE_STDOUT%" 2>nul
del /f "%NODE_STDERR%" 2>nul

cd /d "%PROJECT_DIR%"
echo [INFO] Menjalankan node.exe sebagai proses background (hidden, fully-detached)...

REM PENTING: -RedirectStandardOutput/-RedirectStandardError supaya error dari
REM node.exe TETAP TERTANGKAP walau prosesnya tidak punya console/window.
REM Tanpa ini, kalau node.exe crash langsung, kita tidak akan pernah tahu kenapa.
powershell -NoProfile -Command ^
  "$ErrorActionPreference='Stop';" ^
  "try {" ^
  "  $p = Start-Process -FilePath '%NODE_EXE%' -ArgumentList 'server.js' -WorkingDirectory '%PROJECT_DIR%' -WindowStyle Hidden -RedirectStandardOutput '%NODE_STDOUT%' -RedirectStandardError '%NODE_STDERR%' -PassThru;" ^
  "  Write-Output ('SPAWNED_PID=' + $p.Id);" ^
  "} catch {" ^
  "  Write-Output ('SPAWN_FAILED: ' + $_.Exception.Message);" ^
  "}"

REM --- Verifikasi: tunggu sebentar lalu cek proses & port beneran hidup ---
echo.
echo [INFO] Menunggu server siap...
timeout /t 3 /nobreak >nul

set "SERVER_OK=0"
if exist "%PID_FILE%" (
    set /p NEWPID=<"%PID_FILE%"
    tasklist /FI "PID eq !NEWPID!" 2>NUL | find /I /N "!NEWPID!">NUL
    if "!ERRORLEVEL!"=="0" set "SERVER_OK=1"
)

netstat -ano | findstr ":4456" | findstr "LISTENING" >nul 2>&1
if !ERRORLEVEL! NEQ 0 set "SERVER_OK=0"

if "!SERVER_OK!"=="1" (
    echo [OK] Server berjalan dan port 4456 aktif.
    echo.
    echo Membuka Control Panel...
    start http://localhost:4456/control
    echo.
    echo ========================================
    echo Input Reader berjalan di background TANPA jendela terminal.
    echo Jendela CMD ini AMAN untuk ditutup.
    echo Untuk menghentikan server: stop_input_reader.bat
    echo Control Panel : http://localhost:4456/control
    echo Overlay OBS   : http://localhost:4456/
    echo ========================================
) else (
    echo [ERROR] SERVER GAGAL START atau PORT 4456 TIDAK AKTIF.
    echo.
    echo ---- isi node-stderr.log ----
    if exist "%NODE_STDERR%" (
        type "%NODE_STDERR%"
    ) else (
        echo ^(file tidak ada^)
    )
    echo ---- isi node-stdout.log ----
    if exist "%NODE_STDOUT%" (
        type "%NODE_STDOUT%"
    ) else (
        echo ^(file tidak ada^)
    )
    echo ------------------------------
    echo.
    echo Kemungkinan penyebab:
    echo  1. Port 4456 sudah dipakai proses lain -^> netstat -ano ^| findstr :4456
    echo  2. Error di server.js saat startup ^(lihat log di atas^)
    echo  3. Dependensi belum ter-install -^> jalankan: npm install
    echo  4. uIOhook.start^(^) gagal karena tidak run as admin
)

echo.
pause
exit /b
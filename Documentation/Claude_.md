# Instruksi Perbaikan Input Overlay — Untuk Dieksekusi oleh Cursor AI

> **Cara pakai dokumen ini:** Ini bukan dokumen analisis tambahan untuk dibaca manusia — ini adalah **daftar tindakan berurutan** yang harus dieksekusi langsung oleh AI (Cursor). Setiap bagian punya status, file target, dan kode/patch yang siap ditempel. Kerjakan **berurutan sesuai nomor prioritas**, jangan lompat, dan jalankan langkah verifikasi di akhir setiap bagian sebelum lanjut ke bagian berikutnya.

---

## RINGKASAN EKSEKUTIF (baca ini dulu)

Project ini sudah pernah dianalisis sebelumnya (lihat `Documentation/startup-analysis.md`), dan analisis itu **benar tapi tidak pernah benar-benar diterapkan** — semua bug yang didokumentasikan di sana masih ada persis di kode saat ini (`start_input_reader.bat` masih pakai `start /B` + `pause`, `server.js` masih `throw err` dari `startCapture()` sampai mematikan seluruh proses). Itu sebabnya prompting berkali-kali ke Cursor sebelumnya tidak membuahkan hasil — kemungkinan besar analisis dibuat tapi patch-nya tidak pernah commit/tersimpan, atau sesi terputus sebelum eksekusi.

**Namun ada temuan baru yang jauh lebih kritis dan belum pernah terdokumentasi**, ditemukan dari `.gitignore` dan isi folder `logs/`:

### 🚨 TEMUAN KRITIS: Kemungkinan ada aplikasi kedua yang bentrok di port yang sama

File `.gitignore` project ini berisi baris:
```
input-overlay-ws-windows/
```

Ini folder project **terpisah** yang di-gitignore (artinya tidak pernah masuk repo/export ini). Namanya sangat mirip dengan project ini ("ws" = websocket, "windows" = platform), dan **hampir pasti ini adalah rewrite/versi lain dari aplikasi yang sama, kemungkinan besar ditulis dalam Rust**.

Bukti pendukung — isi file `logs/2026-07-29_08-32-30.log` di project Node.js ini menunjukkan log dari program yang **BUKAN** `server.js`:
```
INFO input_overlay_ws_lib: generated auth token: Dyra****
INFO input_overlay_ws_lib::services::windows::raw_input: raw_input: started (min_delta=0)
INFO input_overlay_ws_lib::ws_server: ws server listening on ws://localhost:4455
INFO input_overlay_ws_lib::services::analog: analog: no compatible keyboards found (filter="auto")
INFO input_overlay_ws_lib::services::http_server: http: listening on http://localhost:4456
```

Format log ini (`crate_name::module::submodule: pesan`) adalah gaya output pustaka `tracing`/`env_logger` di **Rust**, bukan `console.log` Node.js. `server.js` di project ini menulis log dengan format `[timestamp] [TYPE] message` (lihat fungsi `addLog` di baris 75-80) — **beda total** dari yang muncul di file log.

Token yang ter-generate (`Dyra****`) juga **cocok** dengan `auth_token` di `config.json` (`Dyraay9huAxHIC7ZVQcL0ZM7BoeG4euT`) — jadi program misterius ini **membaca file `config.json` yang sama**, tapi dia punya sistem auth token WebSocket yang **tidak ada** di `server.js` versi Node.js ini (`server.js` versi ini tidak mengimplementasikan validasi token sama sekali — cek project, tidak ada `auth_token` dipakai di manapun pada `server.js`).

**Kesimpulan:** Kemungkinan sangat besar ada **binary/executable terkompilasi dari project Rust terpisah** (`input-overlay-ws-windows`) yang:
1. Ter-install sebagai startup app / masih berjalan sebagai proses lama di background Windows, ATAU
2. Pernah dijalankan manual sebelumnya dan prosesnya tidak pernah benar-benar mati.

Binary ini **memperebutkan port yang sama** (4456, dan sempat mencoba 4455/8000/3000 juga — pola ini mengindikasikan binary itu sendiri punya fallback port saat bentrok). Jika binary Rust ini yang "menang" bind ke port 4456, maka **semua perubahan yang Cursor buat di `server.js` tidak akan pernah terlihat efeknya**, karena yang benar-benar melayani `http://localhost:4456/` adalah proses lain sepenuhnya. Ini penjelasan paling masuk akal untuk keluhan "sudah prompting berkali-kali tapi aplikasi tetap tidak jalan."

---

## LANGKAH 0 (WAJIB PALING PERTAMA): Cari dan matikan proses/binary yang bentrok

Jangan edit kode apapun dulu sebelum langkah ini selesai — kalau tidak, hasil test di langkah-langkah berikutnya bisa menyesatkan.

### 0.1 — Cari semua proses yang menempati port yang relevan

Jalankan di Command Prompt / PowerShell Windows (user harus jalankan ini, laporkan hasilnya):

```cmd
netstat -ano | findstr ":4456 :4455 :8000 :3000"
```

Untuk setiap PID yang muncul, cek nama proses & lokasi executable-nya:

```cmd
tasklist /FI "PID eq <PID_DISINI>"
wmic process where processid=<PID_DISINI> get ExecutablePath
```

### 0.2 — Cari file/folder `input-overlay-ws-windows` di sistem

```cmd
dir /s /b "C:\input-overlay-ws-windows*" 2>nul
dir /s /b "Z:\input-overlay-ws-windows*" 2>nul
dir /s /b "%LOCALAPPDATA%\input-overlay-ws-windows*" 2>nul
where input-overlay-ws-windows.exe 2>nul
```

Juga cek lokasi project itu sendiri (folder saudara/sibling dari project Node.js ini, karena biasanya dua rewrite project disimpan berdekatan):
```cmd
dir "Z:\C. Alternate\" 
```

### 0.3 — Cek Task Scheduler & Startup folder untuk entry lama

```cmd
schtasks /query /fo LIST /v | findstr /i "input-overlay input_overlay"
dir "%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup"
```

Cek juga apakah ada shortcut/vbs LAMA yang mengarah ke binary Rust tersebut, bukan ke `start_input_reader_silent.vbs` versi Node.js ini.

### 0.4 — Kalau ditemukan proses/binary yang cocok

- Matikan proses: `taskkill /PID <PID> /F`
- Hapus atau rename shortcut startup lama yang mengarah ke binary itu, supaya tidak auto-start lagi
- **Jangan hapus foldernya dulu** — tanyakan ke user apakah project Rust itu memang sudah ditinggalkan/deprecated, atau justru project itu yang seharusnya dipakai (bukan versi Node.js ini). Ini keputusan produk, bukan keputusan teknis, dan HARUS dikonfirmasi ke user sebelum menghapus apapun.

### ✅ Kriteria selesai Langkah 0
`netstat -ano | findstr :4456` **tidak menunjukkan proses apapun** sebelum `server.js` dijalankan secara manual untuk testing di langkah berikutnya.

---

## LANGKAH 1 (PRIORITAS KRITIS): Jangan biarkan uIOhook crash mematikan seluruh server

**File:** `server.js`

**Masalah:** `startCapture()` melempar (`throw`) error ke `main().catch()`, yang langsung `process.exit(1)` — mematikan HTTP + WebSocket server juga, padahal harusnya server tetap hidup meski input-hook gagal.

### Patch — cari blok ini:

```javascript
function startCapture() {
  if (isRunning) return;
  try {
    uIOhook.start();
    isRunning = true;
    addLog("Input capture dimulai", "info");
    broadcast({ type: "status", running: true });
  } catch (err) {
    addLog(`Gagal memulai input capture: ${err.message}`, "error");
    throw err;
  }
}
```

### Ganti dengan:

```javascript
function startCapture() {
  if (isRunning) return;
  try {
    uIOhook.start();
    isRunning = true;
    addLog("Input capture dimulai", "info");
    broadcast({ type: "status", running: true });
  } catch (err) {
    addLog(`Gagal memulai input capture: ${err.message}`, "error");
    addLog("Server tetap berjalan, tapi input tidak terdeteksi. Cek hak Administrator.", "warn");
    isRunning = false;
    broadcast({ type: "status", running: false, error: err.message });
    // SENGAJA tidak throw — server HTTP/WebSocket harus tetap hidup
    // supaya Control Panel tetap bisa diakses untuk diagnosa.
  }
}
```

### Cari juga blok `main()` ini:

```javascript
async function main() {
  if (checkSingleInstance()) {
    process.exit(1);
  }

  createPidFile();
  setupInputHandlers();
  addLog("Input Reader dimulai...", "info");
  startServer();
  startCapture();
}

main().catch((err) => {
  console.error("[!] Fatal error:", err);
  removePidFile();
  process.exit(1);
});
```

### Ganti dengan (pisahkan startServer dari startCapture secara eksplisit, supaya jelas mana yang boleh gagal):

```javascript
async function main() {
  if (checkSingleInstance()) {
    process.exit(1);
  }

  createPidFile();
  setupInputHandlers();
  addLog("Input Reader dimulai...", "info");

  try {
    startServer();
  } catch (err) {
    // HTTP server gagal listen (misal port bentrok) — ini FATAL, boleh exit.
    console.error("[!] Fatal: HTTP server gagal start:", err.message);
    removePidFile();
    process.exit(1);
  }

  // startCapture TIDAK dibungkus try/catch di sini karena sekarang
  // fungsi itu sendiri sudah menangani errornya secara internal (lihat di atas)
  // dan tidak akan throw.
  startCapture();
}

main().catch((err) => {
  console.error("[!] Fatal error tak terduga:", err);
  removePidFile();
  process.exit(1);
});
```

### ✅ Kriteria selesai Langkah 1
Jalankan `node server.js` **tanpa** hak Administrator. Server harus tetap bisa diakses di `http://localhost:4456/control` meski input capture gagal, dan Control Panel harus menampilkan pesan error yang jelas soal kegagalan input capture (bukan server mati total).

---

## LANGKAH 2 (PRIORITAS KRITIS): Perbaiki mekanisme startup Windows

**File:** `start_input_reader.bat`

### Masalah gabungan (3 bug dalam 1 file):
1. `start "Input Reader" /B node server.js` — flag `/B` membuat proses node terikat ke session CMD yang sama; kalau CMD (apalagi CMD tersembunyi dari VBS) ditutup/dibersihkan Windows, node ikut mati.
2. `pause` di baris terakhir — memblokir CMD forever kalau dijalankan lewat VBS tersembunyi (tidak ada yang bisa menekan tombol).
3. Command `node` tanpa full path — bergantung PATH yang belum tentu ter-load saat Windows baru boot.

### Ganti SELURUH ISI `start_input_reader.bat` dengan:

```batch
@echo off
REM start_input_reader.bat
REM Menjalankan Input Reader (server.js) dengan Node.js.
REM Membuka Control Panel di browser setelah server siap.
REM Versi diperbaiki: proses node dipisah dari session CMD, ada validasi node.exe.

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
echo Jendela CMD ini AMAN untuk ditutup — node.exe TIDAK akan ikut mati.
echo Control Panel: http://localhost:4456/control
echo Overlay untuk OBS: http://localhost:4456/
echo.
timeout /t 5
exit /b
```

**Catatan penting soal perubahan ini:** `pause` di akhir sengaja **dihapus total** (diganti `timeout /t 5` yang otomatis lanjut) — karena file `.bat` ini dipakai baik untuk klik manual maupun dipanggil dari VBS untuk auto-start, dan `pause` yang menunggu keypress akan selalu bermasalah untuk skenario auto-start tersembunyi.

### Buat file BARU: `start_input_reader_silent.vbs` (ganti isi yang lama)

Alasan: memanggil `.bat` dari VBS itu menambah satu layer proses CMD yang tidak perlu dan berpotensi bikin proses node ikut tertahan sama alasannya seperti masalah `/B`. Lebih aman kalau VBS langsung memanggil `node.exe` tanpa lewat `.bat` sama sekali untuk skenario auto-start.

```vbscript
' start_input_reader_silent.vbs
' Menjalankan server.js langsung via node.exe TANPA jendela CMD sama sekali.
' Taruh file ini (atau shortcut-nya) di folder Startup Windows supaya
' input reader otomatis jalan diam-diam setiap kali Windows nyala.
'
' Berbeda dari versi sebelumnya: TIDAK memanggil start_input_reader.bat,
' langsung memanggil node.exe untuk menghindari proses CMD perantara
' yang bisa memutus proses node saat session ditutup.

Set objShell = CreateObject("WScript.Shell")
Set objFSO = CreateObject("Scripting.FileSystemObject")

projectDir = "Z:\C. Alternate\Input-overlay"
pidFile = projectDir & "\input-overlay.pid"

' Cek sederhana: kalau PID file ada dan masih valid, jangan start dobel.
' (Validasi penuh tetap dilakukan oleh server.js sendiri via checkSingleInstance.)

' Cari node.exe
nodeExe = ""
If objFSO.FileExists(objShell.ExpandEnvironmentStrings("%ProgramFiles%") & "\nodejs\node.exe") Then
    nodeExe = objShell.ExpandEnvironmentStrings("%ProgramFiles%") & "\nodejs\node.exe"
ElseIf objFSO.FileExists(objShell.ExpandEnvironmentStrings("%ProgramFiles(x86)%") & "\nodejs\node.exe") Then
    nodeExe = objShell.ExpandEnvironmentStrings("%ProgramFiles(x86)%") & "\nodejs\node.exe"
Else
    nodeExe = "node.exe" ' fallback ke PATH
End If

cmd = "cmd /c cd /d ""412" & projectDir & """ && """ & nodeExe & """ ""server.js"""
' NOTE: baris di atas placeholder — gunakan versi final di bawah ini:

cmdFinal = "cmd /c ""cd /d """ & projectDir & """ && """ & nodeExe & """ server.js"""

objShell.Run cmdFinal, 0, False
```

**PENTING untuk Cursor:** Baris `cmd = "cmd /c cd /d ""412" & projectDir & ...` di atas adalah placeholder yang salah — **JANGAN dimasukkan ke file final**. Gunakan hanya versi `cmdFinal` sebagai satu-satunya baris eksekusi. Susunan file VBS final yang benar (bersih, tanpa placeholder):

```vbscript
' start_input_reader_silent.vbs
' Menjalankan server.js langsung via node.exe TANPA jendela CMD.
' Taruh file ini (atau shortcut-nya) di folder Startup Windows.

Set objShell = CreateObject("WScript.Shell")
Set objFSO = CreateObject("Scripting.FileSystemObject")

projectDir = "Z:\C. Alternate\Input-overlay"

nodeExe = ""
If objFSO.FileExists(objShell.ExpandEnvironmentStrings("%ProgramFiles%") & "\nodejs\node.exe") Then
    nodeExe = objShell.ExpandEnvironmentStrings("%ProgramFiles%") & "\nodejs\node.exe"
ElseIf objFSO.FileExists(objShell.ExpandEnvironmentStrings("%ProgramFiles(x86)%") & "\nodejs\node.exe") Then
    nodeExe = objShell.ExpandEnvironmentStrings("%ProgramFiles(x86)%") & "\nodejs\node.exe"
Else
    nodeExe = "node.exe"
End If

cmdFinal = "cmd /c ""cd /d """ & projectDir & """ && """ & nodeExe & """ server.js"""
objShell.Run cmdFinal, 0, False
```

### ✅ Kriteria selesai Langkah 2
1. Double-click `start_input_reader.bat` → window "Input Reader" terpisah muncul, CMD utama bisa ditutup tanpa mematikan node.
2. Taruh `start_input_reader_silent.vbs` di folder Startup, restart Windows → proses `node.exe` muncul di Task Manager tanpa window CMD sama sekali.

---

## LANGKAH 3 (PRIORITAS TINGGI): Tambahkan pengecekan hak Administrator + pesan error yang jelas

**File:** `server.js`

**Masalah:** `uiohook-napi` di Windows butuh hak Administrator untuk global input hook system-wide. Tanpa admin, `uIOhook.start()` gagal dengan pesan error yang tidak jelas bagi user awam, dan (sebelum Langkah 1 diterapkan) mematikan seluruh server.

### Tambahkan blok ini tepat setelah baris `const config = JSON.parse(...)` (sekitar baris 28):

```javascript
// ---- Cek Hak Administrator (Windows) ----
function checkAdminWindows() {
  if (process.platform !== "win32") return null; // hanya relevan di Windows
  try {
    require("child_process").execSync("net session", {
      stdio: "ignore",
      windowsHide: true,
    });
    return true; // berhasil = admin
  } catch {
    return false; // gagal (access denied) = bukan admin
  }
}

const IS_ADMIN = checkAdminWindows();
if (IS_ADMIN === false) {
  console.warn("=".repeat(60));
  console.warn("[!] PERINGATAN: Aplikasi TIDAK berjalan sebagai Administrator.");
  console.warn("    uiohook-napi kemungkinan besar GAGAL menangkap input");
  console.warn("    keyboard/mouse system-wide di Windows tanpa hak admin.");
  console.warn("    Solusi: klik kanan start_input_reader.bat > Run as administrator,");
  console.warn("    atau atur shortcut untuk selalu 'Run as administrator'.");
  console.warn("=".repeat(60));
}
```

### Lalu cari fungsi `startCapture()` yang sudah dipatch di Langkah 1, dan tambahkan pesan spesifik soal admin di bagian `catch`:

```javascript
function startCapture() {
  if (isRunning) return;
  try {
    uIOhook.start();
    isRunning = true;
    addLog("Input capture dimulai", "info");
    broadcast({ type: "status", running: true });
  } catch (err) {
    let hint = "";
    if (IS_ADMIN === false) {
      hint = " Kemungkinan besar penyebabnya: aplikasi tidak dijalankan sebagai Administrator.";
    }
    addLog(`Gagal memulai input capture: ${err.message}.${hint}`, "error");
    addLog("Server tetap berjalan, tapi input tidak terdeteksi.", "warn");
    isRunning = false;
    broadcast({ type: "status", running: false, error: err.message, needsAdmin: IS_ADMIN === false });
  }
}
```

### Update juga `start_input_reader.bat` supaya bisa minta elevasi admin otomatis

Tambahkan di paling atas file `start_input_reader.bat` (sebelum baris `set PROJECT_DIR=...`), blok self-elevate berikut:

```batch
REM Self-elevate ke Administrator kalau belum admin
net session >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    echo Meminta hak Administrator...
    powershell -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
```

### ✅ Kriteria selesai Langkah 3
Jalankan `start_input_reader.bat` dengan klik biasa (bukan "Run as Administrator") → muncul prompt UAC otomatis. Setelah di-approve, Control Panel menampilkan input capture aktif tanpa error.

---

## LANGKAH 4 (PRIORITAS SEDANG): Pindahkan project keluar dari network drive (Z:)

**Masalah yang belum pernah didokumentasikan sebelumnya:** Seluruh project (termasuk `README.md` dan struktur project) mengasumsikan lokasi `Z:\C. Alternate\Input-overlay` — sebuah **mapped network drive**, bukan disk lokal. Ini berisiko tinggi untuk skenario auto-start:

1. **Network drive di-mount SETELAH user login**, tapi entry di folder Startup Windows bisa jalan sebelum mapping selesai (race condition) — terutama kalau drive Z: adalah network share yang butuh autentikasi/reconnect.
2. Native addon (`uiohook-napi`'s `.node` file) yang di-load dari network path bisa **diblokir oleh Windows Defender SmartScreen** ("Mark of the Web") atau gagal load karena I/O lebih lambat/tidak stabil dibanding disk lokal.
3. Kalau koneksi network drive putus sementara (WiFi/VPN reconnect, server file down sebentar), aplikasi otomatis crash meski tidak ada bug di kode sama sekali.

### Tindakan yang disarankan (perlu konfirmasi user dulu sebelum eksekusi, karena melibatkan pemindahan file):

1. Salin seluruh folder project ke disk lokal, misalnya:
   ```
   C:\Tools\Input-overlay\
   ```
2. Update **SEMUA** referensi path `Z:\C. Alternate\Input-overlay` di file-file berikut, ganti ke path lokal baru:
   - `start_input_reader.bat` (variabel `PROJECT_DIR`)
   - `start_input_reader_silent.vbs` (variabel `projectDir`)
   - `stop_input_reader.bat` (variabel `PROJECT_DIR`)
   - `README.md` (semua contoh path)
3. Jalankan ulang `npm install` (atau `bun install` — lihat Langkah 5 soal ini) di lokasi baru, supaya native module `uiohook-napi` ter-link dengan benar ke path baru (module native kadang menyimpan absolute path saat build/link).

### ✅ Kriteria selesai Langkah 4
Project berjalan normal dari `C:\Tools\Input-overlay` (atau lokasi lokal pilihan user), tidak ada lagi referensi ke drive `Z:` di file manapun.

---

## LANGKAH 5 (PRIORITAS RENDAH TAPI PERLU DIBERESKAN): Package manager tidak konsisten

**Temuan:** Ada file `bun.lock` di root project, dan `package.json` punya field `"trustedDependencies": ["uiohook-napi"]` — ini field **khusus Bun** (npm tidak mengenal field ini sama sekali, akan diabaikan diam-diam). Tapi `README.md` menginstruksikan `npm install`.

**Risiko:** Bun secara default **memblokir postinstall script** dari dependency kecuali terdaftar di `trustedDependencies` (fitur keamanan Bun) — field ini sengaja ditambahkan supaya `uiohook-napi` bisa jalankan script instalasi native binding-nya saat pakai `bun install`. Kalau user malah pakai `npm install` (sesuai README), field itu tidak berpengaruh apa-apa (npm selalu izinkan postinstall by default, jadi sebenarnya **tetap aman**), TAPI ini menandakan project pernah dikembangkan dengan asumsi Bun, dan campur-aduk tooling begini gampang bikin bingung siapapun (termasuk AI assistant) yang mencoba reproduce environment-nya dari nol.

### Tindakan:
Pilih **satu** package manager dan konsisten:
- Kalau pilih **npm** (sesuai README saat ini): hapus `bun.lock`, hapus field `trustedDependencies` dari `package.json` (tidak berbahaya dibiarkan, tapi membingungkan).
- Kalau pilih **Bun**: update `README.md` supaya instruksi instalasi pakai `bun install`, bukan `npm install`.

Tanyakan preferensi user kalau tidak yakin — ini keputusan tooling, bukan bug yang harus buru-buru diputuskan sepihak oleh AI.

---

## URUTAN EKSEKUSI RINGKAS (checklist)

- [ ] **Langkah 0** — Cari & matikan proses/binary `input-overlay-ws-windows` yang mungkin bentrok di port 4456. **WAJIB PALING PERTAMA.**
- [ ] **Langkah 1** — Patch `server.js`: `startCapture()` tidak boleh `throw`, `main()` dipisah try/catch.
- [ ] **Langkah 2** — Ganti isi `start_input_reader.bat` (hapus `/B` dan `pause`, tambah pencarian node.exe) dan `start_input_reader_silent.vbs` (langsung panggil node.exe, skip lapisan .bat).
- [ ] **Langkah 3** — Tambah cek Administrator di `server.js` + self-elevate di `.bat`.
- [ ] **Langkah 4** — (Perlu konfirmasi user) Pindahkan project dari `Z:\` ke disk lokal.
- [ ] **Langkah 5** — (Perlu konfirmasi user) Selaraskan npm vs Bun.

## VERIFIKASI AKHIR (jalankan setelah semua langkah di atas)

1. `netstat -ano | findstr :4456` sebelum start → kosong (tidak ada proses lain nyangkut).
2. Double-click `start_input_reader.bat` → muncul prompt UAC → approve → window "Input Reader" muncul terpisah.
3. Buka `http://localhost:4456/control` → status "running", input capture aktif.
4. Tutup window CMD awal (bukan window "Input Reader") → server TETAP hidup, cek lagi Control Panel.
5. Tambahkan Browser Source di OBS dengan URL `http://localhost:4456/` → status "connected" (cyan), tekan tombol keyboard → overlay merespons.
6. Restart Windows (dengan `start_input_reader_silent.vbs` di folder Startup) → tanpa membuka apapun manual, cek Task Manager: proses `node.exe` sudah berjalan, dan `http://localhost:4456/control` bisa diakses.
7. Matikan sengaja lewat Task Manager tanpa `stop_input_reader.bat`, lalu jalankan `start_input_reader.bat` lagi → pastikan `input-overlay.pid` yang stale terdeteksi & dibersihkan otomatis, server start ulang normal.
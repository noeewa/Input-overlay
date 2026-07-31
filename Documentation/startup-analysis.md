# Analisis Startup Input Overlay - Masalah dan Solusi

Dokumen ini menganalisis mengapa mekanisme startup Input Overlay tidak bekerja secara andal, terutama saat dijalankan otomatis saat Windows boot melalui `start_input_reader_silent.vbs`.

---

## Arsitektur Startup Saat Ini

```
Windows Startup
      │
      ▼
start_input_reader_silent.vbs (hidden window)
      │
      ▼
cmd /c start_input_reader.bat
      │
      ├── cek PID file (duplikasi?)
      ├── cd /d "Z:\C. Alternate\Input-overlay"
      ├── start "Input Reader" /B node server.js
      │       │
      │       ▼
      │   node server.js (child process)
      │       ├── HTTP server :4456
      │       ├── WebSocket server /ws
      │       └── uIOhook.start() ← BISA CRASH
      │
      ├── start http://localhost:4456/control
      └── pause (menunggu forever di hidden CMD)
```

---

## Masalah yang Teridentifikasi

### 1. `start /B` Tidak Memisahkan Proses secara Andal

**File:** `start_input_reader.bat:27`

```batch
start "Input Reader" /B node server.js
```

**Masalah:**
- Flag `/B` menjalankan `node server.js` di **session console yang sama** dengan CMD batch file, tanpa membuat window baru.
- Ketika dijalankan via VBS dengan jendela tersembunyi (`style 0`), proses node menjadi child dari CMD session tersembunyi.
- Jika CMD session tersembunyi ditutup atau di-terminate (misal saat logoff Windows, atau sistem membersihkan proses zombie), proses node juga ikut ter-terminate karena masih terikat pada session console yang sama.

**Dampak:**
- Server bisa hilang tanpa tanda sekaligus tanpa membersihkan PID file.
- `input-overlay.pid` tetap ada, sehingga restart berikutnya salah mendeteksi "instance lain berjalan".

---

### 2. uIOhook Crash Membuat Seluruh Server Mati

**File:** `server.js:450-466`

```javascript
async function main() {
  if (checkSingleInstance()) process.exit(1);
  createPidFile();
  setupInputHandlers();
  addLog("Input Reader dimulai...", "info");
  startServer();
  startCapture();  // ← Bisa throw error
}

main().catch((err) => {
  console.error("[!] Fatal error:", err);
  removePidFile();
  process.exit(1);  // ← SELURUH SERVER MATI
});
```

**File:** `server.js:115-126`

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
    throw err;  // ← ERROR DILEMPAR KE main().catch()
  }
}
```

**Masalah:**
- `uIOhook.start()` melempar error jika:
  - Tidak ada hak administrator (Windows)
  - Device input sedang digunakan oleh aplikasi lain
  - `uiohook-napi` gagal menginisialisasi native hook
- Error ini tidak ditangani secara lokal di `startCapture()`, melainkan dilempar ke `main().catch()`.
- Akibatnya, **seluruh server HTTP + WebSocket dimatikan**, bukan hanya fitur input capture-nya.

**Dampak:**
- User melihat "server tidak berjalan" padahal seharusnya HTTP server tetap hidup.
- Control Panel tidak bisa diakses.
- Overlay di OBS menampilkan "disconnected".

---

### 3. Tidak Ada Pengecekan Hak Administrator

**File:** `server.js` (seluruh file)

**Masalah:**
- `uiohook-napi` di Windows **mewajibkan hak administrator/elevated privileges** untuk menangkap input system-wide.
- Script startup (BAT/VBS) tidak memeriksa apakah dijalankan sebagai admin.
- Jika dijalankan tanpa admin, `uIOhook.start()` akan gagal dengan error yang tidak informatif.

**Dampak:**
- Startup via VBS (yang biasanya dijalankan tanpa admin) hampir pasti gagal.
- User tidak mendapatkan pesan yang jelas bahwa masalahnya adalah kurangnya hak akses.

---

### 4. `pause` di Batch File Saat Startup Tersembunyi

**File:** `start_input_reader.bat:41`

```batch
pause
```

**Masalah:**
- Ketika `start_input_reader.bat` dijalankan via VBS dengan jendela tersembunyi, baris `pause` akan memblokir CMD session secara forever.
- CMD session tersembunyi tetap hidup di background menunggu input user yang tidak mungkin datang.
- Ini bukan crash, tapi:
  - Menghabiskan resource (meski sedikit)
  - Membuat proses `cmd.exe` menumpuk jika dijalankan berkali-kali
  - Sulit di-track di Task Manager

---

### 5. PATH Environment di Startup Windows

**File:** `start_input_reader.bat:27`

```batch
start "Input Reader" /B node server.js
```

**Masalah:**
- Perintah `node` bergantung pada PATH environment variable.
- Ketika script dijalankan otomatis saat Windows boot (via Startup folder), environment mungkin belum ter-load dengan benar.
- Jika `node.exe` tidak ada di PATH, perintah `node` gagal dengan error `'node' is not recognized`.

**Dampak:**
- Server sama sekali tidak starts.
- Tidak ada pesan error yang jelas karena output CMD tersembunyi.

---

## Root Cause Summary

| No | Masalah | File | Dampak |
|----|---------|------|--------|
| 1 | `start /B` tidak memisahkan proses | `start_input_reader.bat:27` | Proses node ikut mati jika CMD ditutup |
| 2 | uIOhook crash mematikan seluruh server | `server.js:115-126, 450-466` | Server mati total jika input hook gagal |
| 3 | Tidak ada pengecekan admin | `server.js` (seluruh) | Startup gagal di VBS tanpa elevated privilege |
| 4 | `pause` memblokir CMD tersembunyi | `start_input_reader.bat:41` | Proses CMD menumpuk |
| 5 | PATH tidak ter-load saat startup | `start_input_reader.bat:27` | `node` tidak dikenali |

---

## Solusi yang Disarankan

### Solusi 1: Pisahkan Proses Node dari CMD Session

Gunakan `start` **tanpa** `/B` agar node berjalan di process group terpisah:

```batch
:: start_input_reader.bat
start "Input Reader" node server.js
```

Dengan menghapus `/B`, Windows membuat console window baru untuk node. Proses node lebih bebas dari CMD session batch file.

Jika tidak ingin window baru muncul, gunakan VBS untuk langsung menjalankan node:

```vbscript
' start_input_reader_silent.vbs
Set objShell = CreateObject("WScript.Shell")
objShell.Run "cmd /c ""Z:\C. Alternate\Input-overlay\node.exe"" ""Z:\C. Alternate\Input-overlay\server.js""", 0, False
```

Dan hapus `pause` dari batch file, atau buat versi khusus startup tanpa `pause`.

---

### Solusi 2: Jangan Biarkan uIOhook Crash Menghancurkan Server

Ubah `startCapture()` agar tidak melempar error:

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
    addLog("Server tetap berjalan, tapi input tidak terdeteksi.", "warn");
    isRunning = false;
    broadcast({ type: "status", running: false });
    // TIDAK throw error
  }
}
```

Dan di `main()`:

```javascript
async function main() {
  if (checkSingleInstance()) process.exit(1);
  createPidFile();
  setupInputHandlers();
  addLog("Input Reader dimulai...", "info");
  startServer();
  startCapture();  // Sekarang aman, tidak crash
}
```

Dengan begini, server tetap hidup meski uIOhook gagal. User masih bisa mengakses Control Panel dan melihat error di log.

---

### Solusi 3: Tambah Pengecekan Hak Administrator

Tambahkan pengecekan di awal `server.js`:

```javascript
const isAdmin = process.platform === 'win32' 
  ? require('child_process').execSync('net session', { windowsHide: true }).statusCode === 0
  : process.getuid && process.getuid() === 0;

if (!isAdmin && process.platform === 'win32') {
  console.warn("[!] PERINGATAN: Jalankan sebagai Administrator untuk input capture yang andal.");
  console.warn("    Tanpa hak admin, uIOhook mungkin gagal menangkap input.");
}
```

---

### Solusi 4: Hapus `pause` dari Versi Startup

Buat batch file terpisah untuk startup otomatis tanpa `pause`:

```batch
:: start_input_reader_silent.bat
@echo off
set PROJECT_DIR=Z:\C. Alternate\Input-overlay
set PID_FILE=%PROJECT_DIR%\input-overlay.pid

if exist "%PID_FILE%" (
    set /p PID=<"%PID_FILE%"
    tasklist /FI "PID eq %PID%" 2>NUL | find /I /N "%PID%">NUL
    if "%ERRORLEVEL%"=="0" exit /b
    del /f "%PID_FILE%"
)

cd /d "%PROJECT_DIR%"
start "" node server.js
exit /b
```

Dan update VBS untuk memanggil versi ini, atau gunakan cara yang lebih andal.

---

### Solusi 5: Gunakan Path Lengkap untuk Node

Di `start_input_reader.bat`, gunakan full path ke `node.exe`:

```batch
set NODE_EXE=C:\Program Files\nodejs\node.exe
start "Input Reader" "%NODE_EXE%" server.js
```

Atau di VBS:

```vbscript
objShell.Run "cmd /c ""C:\Program Files\nodejs\node.exe"" ""Z:\C. Alternate\Input-overlay\server.js""", 0, False
```

---

## Rekomendasi Final

Untuk memperbaiki mekanisme startup, lakukan perubahan berikut:

1. **server.js**: Tangani error `uIOhook.start()` tanpa mematikan server.
2. **server.js**: Tambah pengecekan/admin warning.
3. **start_input_reader.bat**: Hapus `/B` dari `start`, atau buat versi startup terpisah.
4. **start_input_reader_silent.vbs**: Gunakan full path ke `node.exe`, atau panggil batch file yang sudah di-update.
5. **Documentasi**: Dokumentasikan bahwa startup memerlukan hak administrator untuk input capture yang andal.

---

## Urutan Prioritas Perbaikan

1. **KRITIS**: Tangani error uIOhook tanpa crash server (`server.js`).
2. **TINGGI**: Perbaiki `start /B` agar proses node benar-benar terpisah.
3. **SEDANG**: Tambah admin check dan warning.
4. **SEDANG**: Hapus `pause` dari versi startup otomatis.
5. **RENDAH**: Gunakan full path untuk node.exe.

---

## Perbaikan yang Dilakukan

Perbaikan berikut telah diterapkan ke kode sumber untuk mengatasi masalah startup:

### 1. `server.js` - Tangani error uIOhook tanpa crash server

- `startCapture()` sekarang menangani error secara lokal dan tidak melempar error ke `main().catch()`.
- Jika `uIOhook.start()` gagal, server tetap berjalan dan input capture ditandai sebagai tidak aktif.
- User masih bisa mengakses Control Panel dan melihat error di log.

### 2. `server.js` - Tambah pengecekan hak administrator

- Fungsi `checkAdmin()` ditambahkan untuk mendeteksi apakah script berjalan dengan hak Administrator di Windows.
- Jika tidak berjalan sebagai admin, log akan menampilkan peringatan yang jelas.
- Ini membantu user memahami mengapa input capture gagal.

### 3. `start_input_reader.bat` - Hapus `/B` dari `start`

- Perintah `start "Input Reader" /B node server.js` diubah menjadi `start "Input Reader" node server.js`.
- Tanpa `/B`, node berjalan di process group terpisah dan tidak ikut mati jika CMD session ditutup.

### 4. `start_input_reader_silent.vbs` - Call node langsung dengan full path

- VBS sekarang memanggil `node.exe` langsung dengan full path, bypassing batch file entirely.
- Mencoba `C:\Program Files\nodejs\node.exe` dan `C:\Program Files (x86)\nodejs\node.exe`, fallback ke `node` jika tidak ditemukan.
- Ini mengatasi masalah:
  - `pause` di batch file yang memblokir hidden CMD
  - PATH environment yang belum ter-load saat startup Windows
  - Proses node menjadi child dari CMD session tersembunyi

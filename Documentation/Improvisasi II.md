# Spesifikasi Fitur: Input Reader Tetap Berjalan Meski Terminal Ditutup

> Dokumen pendamping `DEVELOPMENT_PLAN.md`. Fokus khusus pada satu requirement: **proses `server.js` harus tetap berjalan walau jendela terminal/CMD yang men-trigger-nya ditutup**, tanpa merusak kemampuan `uiohook-napi` membaca keyboard/mouse dari desktop aktif.

## 1. Klarifikasi Masalah

Ada dua interpretasi berbeda dari "jalan meski terminal ditutup", dan **hanya satu yang valid** untuk aplikasi ini:

| Opsi | Cara kerja | Cocok untuk aplikasi ini? |
|------|-----------|----------------------------|
| **A. Background process biasa** | Proses `node.exe` di-*detach* sepenuhnya dari console yang memunculkannya (tanpa jendela sama sekali), tapi tetap berjalan **di sesi login Windows milik user** | ✅ **Ya** |
| **B. Windows Service (services.msc)** | Proses dikelola Service Control Manager, berjalan di **Session 0** (bisa aktif bahkan sebelum ada yang login) | ❌ **Tidak** |

### Kenapa Opsi B tidak bisa dipakai
Sejak Windows Vista, Microsoft mengisolasi Windows Service ke **Session 0**, terpisah dari desktop interaktif tempat user login (Session 1+) — ini disebut *Session 0 Isolation*, diterapkan khusus demi keamanan (mencegah service dieksploitasi untuk shatter attack ke desktop user). Konsekuensinya: **global hook keyboard/mouse (yang dipakai `uiohook-napi`) tidak pernah menerima event dari desktop user** kalau prosesnya berjalan sebagai Service biasa. Fitur lama "Allow service to interact with desktop" yang dulu bisa menembus ini sudah **dihapus total** sejak Windows 8.

➡️ Kesimpulan: solusi yang benar adalah **Opsi A**, bukan konversi ke Windows Service.

---

## 2. Root Cause Kondisi Saat Ini

Di `start_input_reader.bat` versi sebelumnya:
```batch
start "Input Reader" %NODE_EXE% server.js
```
Perintah `start "Judul" ...` membuka **jendela console baru** untuk `node.exe`. Menutup jendela itu (klik X atau `taskkill` pada window-nya) mengirim `CTRL_CLOSE_EVENT` ke proses yang terpasang di console tersebut → Node.js secara default keluar saat menerima sinyal ini. Jadi "terminal" yang dimaksud user sebenarnya adalah jendela CMD berjudul "Input Reader" itu sendiri.

---

## 3. Solusi: Fully-Detached Background Process

### 3.1 Prinsip
Ganti mekanisme start dari `start "Judul" node.exe ...` (buat console baru yang attached) menjadi `Start-Process` PowerShell dengan `-WindowStyle Hidden` (buat proses baru **tanpa console sama sekali**). Karena tidak ada console yang terikat ke proses tersebut, tidak ada "jendela" untuk ditutup — proses hanya bisa dihentikan lewat `taskkill`, Task Manager, atau `stop_input_reader.bat` yang membaca `input-overlay.pid`.

### 3.2 Diagram Alur
```
start_input_reader.bat (boleh ditutup kapan saja setelah selesai)
      │
      ▼
powershell -WindowStyle Hidden -Command "Start-Process node.exe server.js -WindowStyle Hidden"
      │
      ▼
node.exe server.js   ← proses independen, TIDAK attached ke console manapun
      │
      ├── HTTP server :4456
      ├── WebSocket server /ws
      └── uIOhook.start()   ← tetap bisa baca input, karena masih di Session 1 (desktop user)
```

### 3.3 Tugas Spesifik

**T1. Ubah mekanisme spawn proses di `start_input_reader.bat`**
- Ganti `start "Input Reader" %NODE_EXE% server.js` dengan pemanggilan `powershell -WindowStyle Hidden -Command "Start-Process -FilePath '<node.exe>' -ArgumentList '<path server.js>' -WorkingDirectory '<project dir>' -WindowStyle Hidden"`.
- Acceptance criteria: setelah dijalankan, **tidak ada jendela console `node.exe` yang terlihat sama sekali** (cek Task Manager > Details, harus ada `node.exe` tapi tanpa window).

**T2. Hilangkan ketergantungan path hardcoded**
- Gunakan `%~dp0` di `.bat` dan `objFSO.GetParentFolderName(WScript.ScriptFullName)` di `.vbs` untuk mendeteksi folder project secara otomatis.
- Acceptance criteria: project dipindah ke drive/folder lain tetap berjalan tanpa edit manual file `.bat`/`.vbs`.

**T3. Uji closing terminal tidak mematikan server**
- Skenario tes: jalankan `start_input_reader.bat` → tutup jendela CMD yang muncul (baik manual maupun otomatis hilang) → cek `http://localhost:4456/api/status` masih merespons `running: true`.
- Acceptance criteria: status tetap `running: true` setelah semua jendela CMD terkait ditutup.

**T4. Pastikan `stop_input_reader.bat` tetap bisa menghentikan proses background**
- Karena proses tidak lagi terikat console manapun, satu-satunya cara berhenti adalah lewat PID file → `taskkill /PID <pid> /F`.
- Acceptance criteria: menjalankan `stop_input_reader.bat` benar-benar menghentikan `node.exe` dan menghapus `input-overlay.pid`.

**T5. Selaraskan auto-start Windows (`start_input_reader_silent.vbs`) dengan mekanisme yang sama**
- VBS untuk folder Startup sudah memakai `objShell.Run ..., 0, False` (window style 0 = hidden) sehingga secara prinsip sudah "fully detached" sejak awal — tinggal pastikan path-nya juga dinamis (lihat T2).
- **Catatan penting**: proses lewat folder Startup berjalan dengan privilege **user biasa**, bukan Administrator. Jika `uiohook-napi` di PC target butuh hak admin, folder Startup **tidak cukup** — harus pakai **Task Scheduler** dengan trigger "At log on" dan opsi **"Run with highest privileges"** dicentang, supaya proses otomatis elevated tanpa prompt UAC setiap boot.
- Acceptance criteria: didokumentasikan dengan jelas kapan harus pakai folder Startup vs Task Scheduler.

**T6. Update dokumentasi**
- `README.md` dan `Start.md`: perbarui bagian "Cara Menjalankan" agar menyebutkan eksplisit bahwa server sekarang jalan **tanpa jendela terminal**, dan cara mematikannya hanya lewat `stop_input_reader.bat` / Control Panel / Task Manager.
- Tambahkan catatan soal Session 0 Isolation di `Documentation/SECURITY.md` (atau file baru `Documentation/BACKGROUND_PROCESS.md`) agar keputusan "tidak pakai Windows Service" ini terdokumentasi dan tidak diulang-tanya di kemudian hari.

---

## 4. Test Checklist

- [ ] Jalankan `start_input_reader.bat` → tidak ada jendela `node.exe` yang muncul
- [ ] Tutup semua jendela CMD terkait → `GET /api/status` tetap `running: true`
- [ ] Restart komputer → (jika pakai Task Scheduler) server otomatis jalan sebelum/sesudah login sesuai konfigurasi, tanpa jendela
- [ ] Input keyboard/mouse tetap terbaca di overlay OBS setelah semua jendela terminal ditutup
- [ ] `stop_input_reader.bat` berhasil mematikan proses dan membersihkan `input-overlay.pid`
- [ ] Project dipindah ke path/drive berbeda tetap berfungsi tanpa edit manual

---

## 5. Non-Goals (Sengaja Tidak Dikerjakan di Fase Ini)

- ❌ Konversi ke Windows Service asli (`sc create`, `node-windows`, NSSM, dll) — ditolak karena Session 0 Isolation akan mematikan fungsi input capture.
- ❌ Konversi ke aplikasi GUI/system tray — sudah disepakati di `DEVELOPMENT_PLAN.md` bahwa aplikasi tetap berbasis terminal/CLI untuk fase ini; "background" di sini berarti *tanpa jendela terlihat*, bukan *tanpa terminal-based tooling sama sekali*.
# Background Process: Kenapa Bukan Windows Service

Dokumen ini menjelaskan keputusan arsitektur untuk fitur "server tetap
berjalan meski terminal ditutup", supaya tidak ditanya ulang di kemudian
hari. Ringkasan lengkap ada di `Improvisasi II.md`.

## Keputusan

Input Reader (`server.js`) dijalankan sebagai **fully-detached background
process** di sesi login Windows milik user (Session 1+), **BUKAN** sebagai
Windows Service (`services.msc`).

## Kenapa Tidak Windows Service

Sejak Windows Vista, Windows Service diisolasi ke **Session 0**, terpisah
dari desktop interaktif tempat user login (*Session 0 Isolation*). Ini
sengaja diterapkan Microsoft untuk keamanan (mencegah service dieksploitasi
untuk *shatter attack* ke desktop user).

Akibatnya: **global hook keyboard/mouse (`uiohook-napi`) tidak pernah
menerima event dari desktop user** kalau proses berjalan sebagai Service.
Fitur lama "Allow service to interact with desktop" yang dulu bisa
menembus batas ini sudah dihapus total sejak Windows 8.

Karena fungsi utama aplikasi ini bergantung pada input hook, Windows
Service **tidak bisa dipakai**, walau secara teori lebih "proper" untuk
proses yang jalan terus-menerus.

## Solusi yang Dipakai: Fully-Detached Process

- `start_input_reader.bat` menjalankan `node.exe server.js` lewat
  `powershell -WindowStyle Hidden -Command "Start-Process ... -WindowStyle Hidden"`,
  bukan `start "Judul" node.exe ...`.
- `start "Judul" ...` membuka console baru yang **attached** ke proses -
  menutup jendelanya mengirim `CTRL_CLOSE_EVENT` dan mematikan Node.js.
- `Start-Process -WindowStyle Hidden` membuat proses **tanpa console sama
  sekali** - tidak ada jendela yang bisa ditutup, sehingga tidak ada cara
  bagi user menutup server secara tidak sengaja.
- Satu-satunya cara menghentikan server adalah `stop_input_reader.bat`
  (baca `input-overlay.pid` lalu `taskkill /PID <pid> /F`), Task Manager,
  atau Control Panel aplikasi.

## Auto-start saat Boot: Startup Folder vs Task Scheduler

| Metode | Privilege | Kapan dipakai |
|--------|-----------|----------------|
| Folder Startup (`start_input_reader_silent.vbs`) | User biasa | Cukup jika `uiohook-napi` di PC target **tidak** butuh hak admin |
| Task Scheduler, trigger "At log on", **"Run with highest privileges"** dicentang | Admin/elevated, tanpa prompt UAC | Wajib jika input capture butuh hak admin |

Jika ragu, cek dulu apakah `start_input_reader.bat` versi manual perlu
klik "Yes" pada prompt UAC (self-elevate). Kalau ya, folder Startup saja
**tidak cukup** untuk auto-start yang andal - gunakan Task Scheduler.

## Non-Goals

- ❌ Konversi ke Windows Service asli (`sc create`, `node-windows`, NSSM,
  dll) - ditolak karena Session 0 Isolation.
- ❌ Konversi ke aplikasi GUI/system tray - di luar scope fase ini.

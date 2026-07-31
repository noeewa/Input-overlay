# Mulai - Input Overlay

## Apa itu Input Overlay?

Input Overlay adalah aplikasi companion untuk OBS yang menampilkan overlay keyboard dan mouse secara real-time. Aplikasi ini membaca input keyboard/mouse langsung dari sistem operasi dan meneruskannya ke overlay HTML melalui WebSocket.

## File Utama

| File | Fungsi |
|------|--------|
| `server.js` | Server utama: HTTP (port 4456) + WebSocket + input capture via uiohook-napi |
| `input_overlay_custom_mousepad.html` | Overlay yang ditampilkan di OBS Browser Source |
| `control-panel.html` | UI kontrol untuk start/stop/restart input capture dan melihat log |
| `config.json` | Konfigurasi port HTTP, auth token, dan pengaturan lainnya |
| `start_input_reader.bat` | Script startup untuk Windows (minta elevation otomatis) |
| `stop_input_reader.bat` | Script shutdown untuk Windows |
| `start_input_reader_silent.vbs` | Auto-start tanpa jendela CMD (untuk folder Startup) |
| `package.json` | Dependensi npm |

## Cara Menjalankan

### 1. Install dependensi

```cmd
npm install
```

### 2. Jalankan server

**Metode recommended (dengan auto-elevate):**
```cmd
start_input_reader.bat
```

Script ini akan:
- Minta hak Administrator otomatis (jika belum)
- Cek apakah server sudah berjalan (cek PID file)
- Jalankan `node server.js` di window terpisah
- Buka Control Panel di browser

**Metode manual:**
```cmd
node server.js
```

### 3. Akses Control Panel

Buka browser ke:
```
http://localhost:4456/control
```

### 4. Tambahkan ke OBS

Tambah **Browser Source** dengan URL:
```
http://localhost:4456/
```
Ukuran rekomendasi: **Width 545, Height 225**.

## Cara Mematikan

```cmd
stop_input_reader.bat
```

## Auto-start saat Windows nyala

Salin `start_input_reader_silent.vbs` (atau shortcut-nya) ke:
```
%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup
```

Server akan berjalan diam-diam di background setiap kali Windows menyala.

## Catatan

- Aplikasi ini butuh **hak Administrator** agar `uiohook-napi` bisa menangkap input system-wide.
- Jika port 4456 bentrok dengan aplikasi lain, ubah `http_port` di `config.json`.
- Log tersimpan di folder `logs/` dengan format `YYYY-MM-DD_HH-MM-SS.log`.

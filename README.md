# Input Overlay - Dokumentasi Proyek

Input Overlay adalah aplikasi companion yang menampilkan overlay keyboard dan mouse di OBS secara real-time. Aplikasi ini membaca input keyboard/mouse langsung dari sistem operasi dan meneruskannya ke overlay HTML melalui WebSocket.

## Arsitektur

```
┌─────────────────────────────────────────────────────────────┐
│                        PC / Laptop                           │
│                                                             │
│  ┌──────────────┐    WebSocket     ┌──────────────────────┐  │
│  │  server.js   │ ◄──────────────► │  Browser Source OBS  │  │
│  │  (Node.js)   │   ws://localhost │  (http://localhost:  │  │
│  │              │   :4456/ws)      │   4456/)             │  │
│  │  uiohook-napi│                  │  input_overlay_      │  │
│  │  (input hook)│                  │  custom_mousepad.html│  │
│  └──────┬───────┘                  └──────────────────────┘  │
│         │                                                     │
│         │ reads OS-level input                               │
│         ▼                                                     │
│  ┌─────────────────────┐                                      │
│  │  Keyboard + Mouse   │                                      │
│  │  (System-wide hook) │                                      │
│  └─────────────────────┘                                      │
│                                                             │
│  ┌─────────────────────┐                                      │
│  │  Control Panel      │  http://localhost:4456/control       │
│  │  (start/stop/logs)  │                                      │
│  └─────────────────────┘                                      │
└─────────────────────────────────────────────────────────────┘
```

## Komponen Utama

| File | Fungsi |
|------|--------|
| `server.js` | Server utama: HTTP + WebSocket + input capture |
| `input_overlay_custom_mousepad.html` | Overlay yang ditampilkan di OBS |
| `control-panel.html` | UI kontrol untuk start/stop/restart |
| `config.json` | Konfigurasi port, auth, key mapping |
| `start_input_reader.bat` | Script startup untuk Windows |
| `stop_input_reader.bat` | Script shutdown untuk Windows |
| `OBS_ERRORS.md` | Dokumentasi error umum dan troubleshooting |
| `Documentation/BACKGROUND_PROCESS.md` | Kenapa server jalan sebagai background process, bukan Windows Service |

## Instalasi

### Prasyarat
- Node.js >= 16 (disarankan Node.js 18+)
- Windows 10/11 (untuk `uiohook-napi`)

### Langkah-langkah

1. **Clone atau ekstrak proyek** ke folder misal `Z:\C. Alternate\Input-overlay`

2. **Install dependensi**
   ```cmd
   cd "Z:\C. Alternate\Input-overlay"
   npm install
   ```

3. **Jalankan server**
   ```cmd
   node server.js
   ```
   
   Atau gunakan script batch:
   ```cmd
   start_input_reader.bat
   ```

4. **Akses Control Panel** di browser:
   ```
   http://localhost:4456/control
   ```

## Konfigurasi

Edit `config.json` untuk mengubah:

```json
{
  "host": "localhost",
  "port": 4456,              // WebSocket port (tidak digunakan di server.js saat ini)
  "auth_token": "...",       // Token autentikasi (untuk kompatibilitas dengan versi lain)
  "key_whitelist": [],       // Daftar key yang difilter (kosong = semua)
  "raw_mouse_min_delta": 0,  // Minimum delta mouse sebelum dikirim
  "send_mouse_move": true,   // Kirim event mouse move
  "cpu_affinity": [0, 1],    // Core CPU yang digunakan (Windows only)
  "http_enabled": true,      // Enable HTTP server
  "http_port": 4456,         // HTTP + WebSocket port
  "linux_evdev_keyboard_device": "",
  "linux_raw_mouse_device": "",
  "dismissed_update_versions": [],
  "theme": "dark"
}
```

## Cara Pasang di OBS

### Metode 1: Via URL (Sangat Disarankan)

1. Buka OBS Studio
2. Di panel "Sumber", klik **+** > pilih **Browser**
3. Centang **URL** (bukan Local File)
4. Masukkan URL:
   ```
   http://localhost:4456/
   ```
5. Atur ukuran: **Width: 545**, **Height: 225** (atau sesuai kebutuhan)
6. Klik **OK**

### Metode 2: Local File (Tidak Disarankan)

Jika menggunakan Local File, pastikan server berjalan terlebih dahulu, lalu pilih file:
```
Z:\C. Alternate\Input-overlay\input_overlay_custom_mousepad.html
```

**Catatan**: Metode Local File kadang memiliki masalah dengan WebSocket connection di OBS. Metode URL lebih stabil.

### Verifikasi Koneksi

Setelah menambahkan Browser Source:
1. Overlay harus menampilkan status **"connected"** (warna cyan) di pojok kiri atas
2. Jika **"disconnected"** (warna merah), cek:
   - `server.js` masih berjalan
   - Control Panel: http://localhost:4456/control
   - Firewall tidak memblokir port 4456

## Control Panel

Buka `http://localhost:4456/control` untuk:

- **Melihat status** server (running/stopped)
- **Start/Stop/Restart** input capture
- **Monitor klien terhubung** (berapa Browser Source yang aktif)
- **Melihat log** server secara real-time
- **Menyalin URL** untuk OBS dengan satu klik

## Cara Pakai Harian

### Menyalakan
```cmd
start_input_reader.bat
```
Script ini akan:
- Cek apakah server sudah berjalan (mencegah duplikasi)
- Jika sudah berjalan, buka Control Panel di browser
- Jika belum, jalankan `node server.js` sebagai proses background
  **tanpa jendela terminal sama sekali**, lalu buka Control Panel

Karena tidak ada jendela `node.exe` yang terlihat, tidak ada "terminal"
untuk ditutup - server tetap berjalan meski semua jendela CMD terkait
ditutup. Lihat `Documentation/BACKGROUND_PROCESS.md` untuk alasan
teknisnya (Session 0 Isolation, kenapa bukan Windows Service).

### Mematikan
Karena server tidak terikat jendela manapun, mematikannya **hanya bisa**
lewat salah satu dari:
```cmd
stop_input_reader.bat
```
atau Task Manager (`node.exe`), atau tombol Stop di Control Panel.

### Auto-start saat Windows nyala
Taruh shortcut `start_input_reader_silent.vbs` di folder Startup Windows:
```
%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup
```

Server akan otomatis berjalan diam-diam di background setiap kali Windows menyala.

## Troubleshooting

### Overlay tidak muncul di OBS
1. Pastikan URL Browser Source adalah `http://localhost:4456/`
2. Pastikan `server.js` berjalan (cek Control Panel)
3. Izinkan `node.exe` di firewall Windows
4. Restart OBS setelah server berjalan

### ERR_CONNECTION_REFUSED
1. Jalankan `start_input_reader.bat`
2. Cek port bentrok: `netstat -ano | findstr :4456`
3. Matikan proses yang menggunakan port 4456

### WebSocket disconnected
- Auto-reconnect sudah built-in (retry setiap 1.5 detik)
- Pastikan `server.js` tetap berjalan selama streaming
- Di OBS, klik kanan Browser Source > Refresh Browser

### Input tidak terdeteksi di game
- Gunakan mode Borderless Windowed, bukan Exclusive Fullscreen
- Pastikan game tidak menggunakan anti-cheat yang memblokir input hooking
- Di macOS: berikan izin Accessibility/Input Monitoring

### Duplikasi proses
- Gunakan `stop_input_reader.bat` untuk mematikan dengan benar
- Jika PID file stale, hapus `input-overlay.pid` manual
- `start_input_reader.bat` sudah dilengkapi cek duplikasi

## Struktur Project

```
Z:\C. Alternate\Input-overlay/
├── server.js                    # Server utama (HTTP + WebSocket + input)
├── package.json                 # NPM config
├── config.json                  # Konfigurasi
├── input_overlay_custom_mousepad.html  # Overlay untuk OBS
├── control-panel.html           # UI kontrol panel
├── start_input_reader.bat       # Script startup Windows
├── stop_input_reader.bat        # Script shutdown Windows
├── start_input_reader_silent.vbs # Auto-start tanpa jendela CMD
├── input-overlay.pid            # PID file (dibuat saat runtime)
├── OBS_ERRORS.md                # Dokumentasi error umum
├── README.md                    # Dokumentasi proyek ini
├── logs/                        # Folder log server
│   └── YYYY-MM-DD_HH-MM-SS.log
└── node_modules/                 # Dependensi npm
```

## API Endpoints

Server menyediakan API REST pada `http://localhost:4456/`:

| Endpoint | Method | Deskripsi |
|----------|--------|-----------|
| `/api/status` | GET | Status server (running, clients, uptime) |
| `/api/logs` | GET | Log server (maks 200 entry) |
| `/api/start` | POST | Mulai input capture |
| `/api/stop` | POST | Hentikan input capture |
| `/api/restart` | POST | Restart input capture |
| `/` | GET | Overlay HTML |
| `/control` | GET | Control Panel HTML |

WebSocket endpoint:
- `ws://localhost:4456/ws` - Broadcast event keyboard/mouse

## Keterbatasan

1. **Windows only untuk input hook**: `uiohook-napi` saat ini hanya stabil di Windows. macOS memerlukan tambahan izin Accessibility.
2. **Single instance**: Hanya satu instance server yang bisa berjalan sekaligus (dilindungi PID file).
3. **Firewall**: Port 4456 harus diizinkan di firewall Windows.
4. **OBS Browser Source**: Tidak bisa membaca input sistem secara langsung - butuh companion app ini.

## FAQ

**Q: Apakah aman untuk streaming?**
A: Ya, semua proses berjalan lokal. Tidak ada data yang dikirim ke server eksternal.

**Q: Berapa penggunaan RAM/CPU?**
A: Server ini ringan: ~30-50 MB RAM, <1% CPU saat idle.

**Q: Bisa ditambahkan keybind lain?**
A: Ya, edit `KEY_NAME_MAP` di `server.js` dan tambahkan elemen HTML di overlay.

**Q: Port 4456 bentrok dengan aplikasi lain?**
A: Ubah `http_port` di `config.json` dan sesuaikan URL di overlay HTML.

**Q: Overlay lag di OBS?**
A: Pastikan "Control render via GPU" aktif di properti Browser Source. Jangan gunakan efek filter yang berat di Browser Source tersebut.

## Support

- Log tersimpan di folder `logs/` dengan format `YYYY-MM-DD_HH-MM-SS.log`
- Control Panel menampilkan 200 log terbaru secara real-time
- Dokumentasi error: `OBS_ERRORS.md`

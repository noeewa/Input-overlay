# Dokumentasi Error Umum - Input Overlay OBS

Dokumen ini mencakup error yang sering terjadi saat menggunakan Input Overlay di OBS beserta solusinya.

---

## 1. Overlay tidak muncul / layar hitam di OBS

### Gejala
- Browser Source di OBS menampilkan layar hitam atau blank
- Tidak ada key/keyboard yang terlihat

### Penyebab
- URL Browser Source salah (masih menggunakan Local File)
- Server belum berjalan
- Port 4456 diblokir firewall

### Solusi
1. Pastikan URL Browser Source adalah `http://localhost:4456/` (bukan Local File)
2. Pastikan `server.js` berjalan (cek Control Panel di `http://localhost:4456/control`)
3. Izinkan `node.exe` di firewall Windows
4. Coba restart OBS setelah server berjalan

---

## 2. ERR_CONNECTION_REFUSED di console OBS

### Gejala
- Di log OBS muncul error: `ERR_CONNECTION_REFUSED`
- Overlay menampilkan "disconnected"

### Penyebab
- `server.js` belum dijalankan
- Server crash atau force close
- Port 4456 bentrok dengan aplikasi lain

### Solusi
1. Jalankan `start_input_reader.bat` atau `node server.js`
2. Cek apakah ada proses lain di port 4456:
   ```cmd
   netstat -ano | findstr :4456
   ```
3. Jika ada, matikan proses tersebut atau ubah port di `config.json`

---

## 3. WebSocket tidak konek (status "disconnected")

### Gejala
- Overlay menampilkan status "disconnected (retrying...)"
- Input keyboard/mouse tidak muncul di overlay

### Penyebab
- `server.js` tidak berjalan
- WebSocket path salah di overlay HTML
- OBS memblokir koneksi WebSocket

### Solusi
1. Pastikan `server.js` aktif dan WebSocket mendengarkan di `/ws`
2. Buka `http://localhost:4456/control` untuk melihat status koneksi
3. Di OBS, pastikan Browser Source menggunakan URL `http://localhost:4456/`
4. Jangan gunakan mode "Local File" di OBS untuk overlay ini

---

## 4. Duplikasi proses / Port already in use

### Gejala
- Error: `Port 4456 already in use`
- Beberapa instance `server.js` berjalan sekaligus
- Input terdeteksi dua kali (key tertekan 2x)

### Penyebab
- Menjalankan `server.js` lebih dari sekali
- PID file stale (proses sebelumnya crash tanpa membersihkan PID file)

### Solusi
1. Tutup semua instance `node server.js` dari Task Manager
2. Hapus file `input-overlay.pid` di folder project
3. Gunakan `stop_input_reader.bat` untuk menghentikan dengan benar
4. Gunakan `start_input_reader.bat` yang sudah dilengkapi cek duplikasi

---

## 5. uIOhook permission denied (khusus macOS)

### Gejala
- Error: `uIOhook error: permission denied`
- Input tidak terdeteksi sama sekali

### Penyebab
- macOS memerlukan izin Accessibility / Input Monitoring

### Solusi
1. Buka System Settings > Privacy & Security > Accessibility
2. Tambahkan aplikasi Terminal / iTerm / app yang menjalankan `server.js`
3. Juga tambahkan di Input Monitoring
4. Restart `server.js` setelah memberikan izin

---

## 6. Mixed Content Error (HTTPS + WS)

### Gejala
- Error: `Mixed Content: The page at 'https://...' was loaded over HTTPS, but requested an insecure WebSocket connection`

### Penyebab
- Overlay diakses via HTTPS tapi WebSocket menggunakan `ws://` (bukan `wss://`)

### Solusi
- Project ini hanya dirancang untuk HTTP lokal (`http://localhost:4456/`)
- Jangan akses overlay via HTTPS
- Jika perlu HTTPS, gunakan reverse proxy (nginx/Caddy) dengan certificate lokal

---

## 7. OBS tidak menyimpan status koneksi saat ganti scene

### Gejala
- Setiap pindah scene, overlay menampilkan "connecting..." lalu "connected"
- Terus menampilkan status disconnected-retry meskipun server hidup

### Penyebab
- OBS memuat ulang Browser Source setiap scene switch
- WebSocket koneksi terputus dan harus reconnect

### Solusi
1. Pastikan auto-reconnect aktif di overlay (sudah built-in dengan retry 1.5 detik)
2. Di OBS, cek "Control render via GPU" di properti Browser Source
3. Atau gunakan plugin "OBS Input Overlay" yang menyimpan koneksi persistent
4. Pastikan `server.js` tetap berjalan selama streaming

---

## 8. Input tidak terdeteksi di game/fullscreen

### Gejala
- Keyboard/mouse bekerja di desktop tapi tidak di game fullscreen
- Overlay tidak update saat gaming

### Penyebab
- Beberapa game menggunakan mode exclusive fullscreen yang menghalangi input hook
- OBSBrowser Source tidak update saat game di foreground (tergantung driver)

### Solusi
1. Gunakan mode "Borderless Windowed" untuk game, bukan Exclusive Fullscreen
2. Pastikan game tidak menggunakan anti-cheat yang memblokir input hooking
3. Coba turunkan polling rate mouse jika input terdeteksi putus-putus

---

## 9. Keyboard/mouse terdeteksi tapi tidak di overlay

### Gejala
- Server log menampilkan event keydown/mousemove
- Tapi overlay di OBS tidak menampilkan aktivasi key

### Penyebab
- Overlay HTML tidak terhubung ke WebSocket
- Key tidak ada di KEY_NAME_MAP
- OBS Browser Source cached versi lama HTML

### Solusi
1. Buka `http://localhost:4456/control` untuk cek status koneksi
2. Pastikan jumlah "Klien Terhubung" lebih dari 0
3. Di OBS, klik kanan Browser Source > Refresh Browser
4. Jika tombol baru ditambahkan, edit `server.js` dan tambahkan ke `KEY_NAME_MAP`

---

## 10. Server crash saat startup

### Gejala
- `node server.js` langsung keluar dengan error
- Tidak ada output di console

### Penyebab
- `uiohook-napi` gagal compile untuk arsitektur tertentu
- Port 4456 diblokir
- `config.json` rusak / invalid JSON

### Solusi
1. Cek apakah `node_modules` terinstall: jalankan `npm install`
2. Cek `config.json` valid dengan JSON validator online
3. Coba ubah port di `config.json` (misal 4457)
4. Jika di Windows, pastikan Visual Studio Build Tools terinstall untuk native module

---

## 11. Overlay tidak resize dengan benar di OBS

### Gejala
- Overlay terpotong atau terlalu kecil/besar di OBS
- Mousepad tidak sesuai posisi

### Penyebab
- Ukuran Browser Source di OBS tidak sesuai ukuran overlay HTML
- Overlay HTML menggunakan ukuran fixed (545x225 px)

### Solusi
1. Di properti Browser Source OBS, atur Width: 545, Height: 225
2. Atau centang "Lock ratio" dan atur salah satu dimensi
3. Pastikan tidak ada scaling yang aktif di transformasi OBS

---

## 12. Auth rejected (no token)

### Gejala
- Log server menampilkan: `auth rejected: no token`

### Penyebab
- Versi sebelumnya menggunakan autentikasi token
- Client (overlay HTML) tidak mengirim token

### Solusi
- Versi `server.js` saat ini tidak memerlukan autentikasi
- Jika log ini muncul, berarti masih ada instance lama yang berjalan
- Matikan instance lama dan jalankan `server.js` yang baru

---

## Troubleshooting Cepat

| Masalah | Cek |
|---------|-----|
| Overlay blank | Server hidup? URL benar? |
| Disconnected | WebSocket path `/ws` benar? |
| Port conflict | PID file ada? Proses mati? |
| No input | uIOhook start? Permission OK? |
| Duplikasi key | Hanya 1 instance server? |

---

## Kontak & Support

- Repository: Z:\C. Alternate\Input-overlay
- Log tersimpan di folder `logs/`
- Control Panel: http://localhost:4456/control

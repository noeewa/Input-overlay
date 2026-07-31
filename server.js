/**
 * server.js
 * =========
 * Program companion untuk Input Overlay.
 *
 * Fitur:
 * - HTTP server lokal (port 4456) untuk menyajikan overlay HTML dan control panel
 * - WebSocket server untuk mengirim event keyboard/mouse ke overlay
 * - Single-instance lock (mencegah duplikasi proses)
 * - API kontrol untuk start/stop/restart input capture
 * - Kompatibel dengan OBS Browser Source (pakai URL, bukan Local File)
 *
 * CARA PAKAI
 * ----------
 * 1. node server.js
 * 2. Buka http://localhost:4456/control untuk kontrol panel
 * 3. Di OBS: tambah Browser Source > URL > http://localhost:4456/
 */

const http = require("http");
const fs = require("fs");
const path = require("path");
const { WebSocketServer } = require("ws");
const { uIOhook, UiohookKey } = require("uiohook-napi");

// ---- Konfigurasi ----
const CONFIG_PATH = path.join(__dirname, "config.json");
const config = JSON.parse(fs.readFileSync(CONFIG_PATH, "utf8"));
const HTTP_PORT = config.http_port || 4456;
const WS_PATH = "/ws";
const PID_FILE = path.join(__dirname, "input-overlay.pid");
const OVERLAY_HTML = path.join(__dirname, "input_overlay_custom_mousepad.html");
const CONTROL_HTML = path.join(__dirname, "control-panel.html");

function checkAdmin() {
  if (process.platform !== "win32") return true;
  try {
    const { execSync } = require("child_process");
    execSync("net session", { windowsHide: true, stdio: "ignore" });
    return true;
  } catch {
    return false;
  }
}

if (!checkAdmin()) {
  console.warn("[!] PERINGATAN: Tidak berjalan sebagai Administrator. uIOhook mungkin gagal menangkap input.");
} else {
  console.log("[i] Berjalan sebagai Administrator. Input capture diaktifkan.");
}

// ---- Cek Hak Administrator (Windows) ----
function checkAdminWindows() {
  if (process.platform !== "win32") return null;
  try {
    const { execSync } = require("child_process");
    execSync("net session", { stdio: "ignore", windowsHide: true });
    return true;
  } catch {
    return false;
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

// ---- Pemetaan keycode uiohook -> nama tombol overlay ----
const KEY_NAME_MAP = {
  [UiohookKey[1]]: "1",
  [UiohookKey[2]]: "2",
  [UiohookKey[3]]: "3",
  [UiohookKey[4]]: "4",
  [UiohookKey.Q]: "q",
  [UiohookKey.W]: "w",
  [UiohookKey.E]: "e",
  [UiohookKey.R]: "r",
  [UiohookKey.A]: "a",
  [UiohookKey.S]: "s",
  [UiohookKey.D]: "d",
  [UiohookKey.Tab]: "tab",
  [UiohookKey.Space]: "space",
  [UiohookKey.Shift]: "shift",
  [UiohookKey.ShiftRight]: "shift",
};

// ---- State ----
let isRunning = false;
const clients = new Set();
const logs = [];
const MAX_LOGS = 200;
const MIME_TYPES = {
  ".html": "text/html",
  ".js": "text/javascript",
  ".css": "text/css",
  ".json": "application/json",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".gif": "image/gif",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".wav": "audio/wav",
  ".mp3": "audio/mpeg",
};

// ---- Logging ----
function addLog(message, type = "info") {
  const entry = { timestamp: new Date().toISOString(), message, type };
  logs.push(entry);
  if (logs.length > MAX_LOGS) logs.shift();
  console.log(`[${entry.timestamp}] [${type.toUpperCase()}] ${message}`);
}

// ---- Single Instance ----
function createPidFile() {
  fs.writeFileSync(PID_FILE, process.pid.toString(), "utf8");
}

function removePidFile() {
  try { fs.unlinkSync(PID_FILE); } catch {}
}

function isProcessAlive(pid) {
  try {
    process.kill(pid, 0);
    return true;
  } catch {
    return false;
  }
}

function checkSingleInstance() {
  if (!fs.existsSync(PID_FILE)) return false;
  const pid = parseInt(fs.readFileSync(PID_FILE, "utf8"), 10);
  if (isNaN(pid)) return false;
  if (isProcessAlive(pid)) {
    console.error(`[!] Instance lain sudah berjalan (PID ${pid}).`);
    console.error(`    Jika yakin tidak ada proses, hapus file: ${PID_FILE}`);
    return true;
  }
  console.warn(`[!] PID file stale (PID ${pid} tidak hidup). Menghapus...`);
  removePidFile();
  return false;
}

// ---- Input Capture Control ----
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

function stopCapture() {
  if (!isRunning) return;
  try {
    uIOhook.stop();
    isRunning = false;
    addLog("Input capture dihentikan", "info");
    broadcast({ type: "status", running: false });
  } catch (err) {
    addLog(`Gagal menghentikan input capture: ${err.message}`, "error");
    throw err;
  }
}

// ---- WebSocket Broadcast ----
function broadcast(payload) {
  if (clients.size === 0) return;
  const message = JSON.stringify(payload);
  for (const ws of clients) {
    if (ws.readyState === ws.OPEN) {
      ws.send(message);
    }
  }
}

// ---- uIOhook Event Handlers ----
function setupInputHandlers() {
  uIOhook.on("keydown", (e) => {
    const name = KEY_NAME_MAP[e.keycode];
    if (name) broadcast({ type: "key", name, state: "down" });
  });

  uIOhook.on("keyup", (e) => {
    const name = KEY_NAME_MAP[e.keycode];
    if (name) broadcast({ type: "key", name, state: "up" });
  });

  let lastX = null;
  let lastY = null;

  uIOhook.on("mousemove", (e) => {
    if (lastX === null) {
      lastX = e.x;
      lastY = e.y;
      return;
    }
    const dx = e.x - lastX;
    const dy = e.y - lastY;
    lastX = e.x;
    lastY = e.y;
    if (dx !== 0 || dy !== 0) {
      broadcast({ type: "mousemove", dx, dy });
    }
  });

  function mouseButtonName(button) {
    if (button === 1) return "left";
    if (button === 2) return "right";
    return null;
  }

  uIOhook.on("mousedown", (e) => {
    const name = mouseButtonName(e.button);
    if (name) broadcast({ type: "mousebutton", button: name, state: "down" });
  });

  uIOhook.on("mouseup", (e) => {
    const name = mouseButtonName(e.button);
    if (name) broadcast({ type: "mousebutton", button: name, state: "up" });
  });
}

// ---- HTTP Server ----
const server = http.createServer((req, res) => {
  const url = new URL(req.url, `http://${req.headers.host}`);

  res.setHeader("Access-Control-Allow-Origin", "*");
  res.setHeader("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
  res.setHeader("Access-Control-Allow-Headers", "Content-Type");

  if (req.method === "OPTIONS") {
    res.writeHead(204);
    res.end();
    return;
  }

  // API: Status
  if (url.pathname === "/api/status" && req.method === "GET") {
    res.writeHead(200, { "Content-Type": "application/json", "Cache-Control": "no-cache" });
    res.end(JSON.stringify({
      running: isRunning,
      clients: clients.size,
      uptime: process.uptime(),
      version: require("./package.json").version,
      mousepad_image: config.mousepad_image || "/assets/mousepad-bg.jpg",
      mousepad_position_x: config.mousepad_position_x,
      mousepad_position_y: config.mousepad_position_y,
    }));
    return;
  }

  // API: Logs
  if (url.pathname === "/api/logs" && req.method === "GET") {
    res.writeHead(200, { "Content-Type": "application/json", "Cache-Control": "no-cache" });
    res.end(JSON.stringify({ logs }));
    return;
  }

  // API: Start
  if (url.pathname === "/api/start" && req.method === "POST") {
    try {
      startCapture();
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(JSON.stringify({ ok: true, running: isRunning }));
    } catch (err) {
      res.writeHead(500, { "Content-Type": "application/json" });
      res.end(JSON.stringify({ ok: false, error: err.message }));
    }
    return;
  }

  // API: Stop
  if (url.pathname === "/api/stop" && req.method === "POST") {
    try {
      stopCapture();
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(JSON.stringify({ ok: true, running: isRunning }));
    } catch (err) {
      res.writeHead(500, { "Content-Type": "application/json" });
      res.end(JSON.stringify({ ok: false, error: err.message }));
    }
    return;
  }

  // API: Restart
  if (url.pathname === "/api/restart" && req.method === "POST") {
    try {
      stopCapture();
      startCapture();
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(JSON.stringify({ ok: true, running: isRunning }));
    } catch (err) {
      res.writeHead(500, { "Content-Type": "application/json" });
      res.end(JSON.stringify({ ok: false, error: err.message }));
    }
    return;
  }

  // API: Upload Background
  if (url.pathname === "/api/upload-background" && req.method === "POST") {
    let body = [];
    let size = 0;
    const MAX_SIZE = 8 * 1024 * 1024;

    req.on("data", chunk => {
      size += chunk.length;
      if (size > MAX_SIZE) {
        req.destroy();
        return;
      }
      body.push(chunk);
    });

    req.on("end", () => {
      if (size > MAX_SIZE) {
        res.writeHead(413, { "Content-Type": "application/json" });
        res.end(JSON.stringify({ ok: false, error: "File terlalu besar (maks 8MB)" }));
        addLog("Upload gambar ditolak: ukuran melebihi 8MB", "warn");
        return;
      }
      try {
        const { filename, dataBase64, mimeType, positionX, positionY } = JSON.parse(Buffer.concat(body).toString());

        const ALLOWED_MIME = {
          "image/jpeg": ".jpg",
          "image/png": ".png",
          "image/webp": ".webp",
        };
        const ext = ALLOWED_MIME[mimeType];
        if (!ext) throw new Error(`Tipe file tidak didukung: ${mimeType}`);

        const ASSETS_DIR = path.join(__dirname, "assets");
        if (!fs.existsSync(ASSETS_DIR)) fs.mkdirSync(ASSETS_DIR);

        const savedFilename = `mousepad-bg${ext}`;
        const savedPath = path.join(ASSETS_DIR, savedFilename);
        const buffer = Buffer.from(dataBase64, "base64");
        fs.writeFileSync(savedPath, buffer);

        config.mousepad_image = `/assets/${savedFilename}`;
        if (positionX !== undefined) config.mousepad_position_x = Number(positionX);
        if (positionY !== undefined) config.mousepad_position_y = Number(positionY);
        fs.writeFileSync(CONFIG_PATH, JSON.stringify(config, null, 2), "utf8");

        addLog(`Gambar mousepad diganti: ${savedFilename} (${(size / 1024).toFixed(0)} KB)`, "info");

        broadcast({ type: "config-update", mousepad_image: config.mousepad_image, mousepad_position_x: config.mousepad_position_x, mousepad_position_y: config.mousepad_position_y });

        res.writeHead(200, { "Content-Type": "application/json" });
        res.end(JSON.stringify({ ok: true, path: config.mousepad_image }));
      } catch (err) {
        addLog(`Gagal upload gambar: ${err.message}`, "error");
        res.writeHead(400, { "Content-Type": "application/json" });
        res.end(JSON.stringify({ ok: false, error: err.message }));
      }
    });
    return;
  }

  // Static files
  let filePath = url.pathname === "/" ? OVERLAY_HTML :
                 url.pathname === "/control" ? CONTROL_HTML :
                 path.join(__dirname, decodeURIComponent(url.pathname));

  // Security: prevent directory traversal
  if (!filePath.startsWith(__dirname)) {
    res.writeHead(403);
    res.end("Forbidden");
    return;
  }

  const ext = path.extname(filePath).toLowerCase();
  const contentType = MIME_TYPES[ext] || "application/octet-stream";

  fs.readFile(filePath, (err, data) => {
    if (err) {
      if (err.code === "ENOENT") {
        res.writeHead(404, { "Content-Type": "text/plain" });
        res.end("Not Found");
      } else {
        res.writeHead(500, { "Content-Type": "text/plain" });
        res.end("Internal Server Error");
      }
      return;
    }
    res.writeHead(200, {
      "Content-Type": contentType,
      "Cache-Control": "no-cache, no-store, must-revalidate",
      "Pragma": "no-cache",
      "Expires": "0",
    });
    res.end(data);
  });
});

// ---- WebSocket Server (manual upgrade) ----
const wss = new WebSocketServer({ noServer: true });

server.on("upgrade", (request, socket, head) => {
  if (request.url === WS_PATH) {
    wss.handleUpgrade(request, socket, head, (ws) => {
      wss.emit("connection", ws, request);
    });
  } else {
    socket.destroy();
  }
});

wss.on("connection", (ws, req) => {
  const clientAddr = req.socket.remoteAddress;
  clients.add(ws);
  addLog(`Klien terhubung dari ${clientAddr} (total: ${clients.size})`, "info");

  ws.send(JSON.stringify({ type: "status", running: isRunning }));

  ws.on("close", () => {
    clients.delete(ws);
    addLog(`Klien terputus dari ${clientAddr} (total: ${clients.size})`, "info");
  });

  ws.on("error", (err) => {
    addLog(`WebSocket error: ${err.message}`, "error");
  });
});

// ---- Startup ----
function startServer() {
  server.listen(HTTP_PORT, () => {
    addLog(`HTTP + WebSocket server listening di http://localhost:${HTTP_PORT}`, "info");
    addLog(`Overlay URL: http://localhost:${HTTP_PORT}/`, "info");
    addLog(`Control Panel: http://localhost:${HTTP_PORT}/control`, "info");
  });

  server.on("error", (err) => {
    if (err.code === "EADDRINUSE") {
      addLog(`Port ${HTTP_PORT} sudah digunakan. Tutup instance lain terlebih dahulu.`, "error");
      console.error(`[!] Port ${HTTP_PORT} sudah digunakan.`);
      process.exit(1);
    } else {
      addLog(`Server error: ${err.message}`, "error");
      console.error(err);
      process.exit(1);
    }
  });
}

// ---- Shutdown ----
function shutdown() {
  addLog("Menghentikan server...", "info");
  stopCapture();

  for (const ws of clients) {
    if (ws.readyState === ws.OPEN) ws.close(1000, "Server shutting down");
  }
  clients.clear();

  server.close(() => {
    addLog("Server dihentikan.", "info");
    removePidFile();
    process.exit(0);
  });

  setTimeout(() => {
    addLog("Force exit.", "warn");
    removePidFile();
    process.exit(1);
  }, 5000);
}

process.on("SIGINT", shutdown);
process.on("SIGTERM", shutdown);

// ---- Main ----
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
    console.error("[!] Fatal: HTTP server gagal start:", err.message);
    removePidFile();
    process.exit(1);
  }

  startCapture();
}

main().catch((err) => {
  console.error("[!] Fatal error tak terduga:", err);
  removePidFile();
  process.exit(1);
});

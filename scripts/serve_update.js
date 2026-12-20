/**
 * AturDana Mobile — Local OTA Update Server (Port 8787)
 * Jalankan: node scripts/serve_update.js "Catatan pembaruan..."
 *
 * Melayani:
 *   GET /version.json    -> metadata versi otomatis dibaca dari pubspec.yaml
 *   GET /app-release.apk -> streaming APK release terbaru langsung ke HP via WiFi / Tailscale
 */
const http = require('http');
const fs = require('fs');
const os = require('os');
const path = require('path');

const PORT = Number(process.env.UPDATE_PORT || 8787);
const ROOT = path.resolve(__dirname, '..');
const PUBSPEC_PATH = path.join(ROOT, 'pubspec.yaml');
const APK_PATH = path.join(ROOT, 'build', 'app', 'outputs', 'flutter-apk', 'app-release.apk');
const NOTES = process.argv.slice(2).join(' ').trim() || 'Perbaikan & pembaruan terbaru AturDana Mobile.';

function readPubspecVersion() {
  const content = fs.readFileSync(PUBSPEC_PATH, 'utf8');
  const match = content.match(/^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)/m);
  if (!match) return { version: '1.1.0', buildNumber: 2 };
  return { version: match[1], buildNumber: Number(match[2]) };
}

function getLocalAddresses() {
  const ifaces = os.networkInterfaces();
  const list = [];
  for (const name of Object.keys(ifaces)) {
    for (const info of ifaces[name] || []) {
      if (info.family === 'IPv4' && !info.internal) {
        list.push({ name, address: info.address });
      }
    }
  }
  return list;
}

if (!fs.existsSync(APK_PATH)) {
  console.error('APK belum ditemukan di:', APK_PATH);
  console.error('Jalankan dulu: flutter build apk --release');
  process.exit(1);
}

const server = http.createServer((req, res) => {
  const host = req.headers.host || `100.81.231.16:${PORT}`;
  const { version, buildNumber } = readPubspecVersion();

  if (req.url === '/version.json' || req.url === '/') {
    const stat = fs.statSync(APK_PATH);
    const payload = {
      version,
      build_number: buildNumber,
      apk_url: `http://${host}/app-release.apk`,
      size_bytes: stat.size,
      notes: NOTES,
      updated_at: stat.mtime.toISOString(),
    };
    res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8' });
    res.end(JSON.stringify(payload, null, 2));
    return;
  }

  if (req.url === '/app-release.apk') {
    const stat = fs.statSync(APK_PATH);
    res.writeHead(200, {
      'Content-Type': 'application/vnd.android.package-archive',
      'Content-Length': stat.size,
      'Content-Disposition': `attachment; filename="AturDana-v${version}.apk"`,
    });
    fs.createReadStream(APK_PATH).pipe(res);
    return;
  }

  res.writeHead(404, { 'Content-Type': 'text/plain' });
  res.end('Not Found');
});

server.listen(PORT, '0.0.0.0', () => {
  const { version, buildNumber } = readPubspecVersion();
  console.log(`\nAturDana Local Update Server aktif (v${version}+${buildNumber})`);
  console.log('Alamat yang bisa dimasukkan ke "Sumber Update" di HP:');
  for (const ip of getLocalAddresses()) {
    console.log(`  - [${ip.name}] http://${ip.address}:${PORT}/version.json`);
  }
  console.log('\nTekan Ctrl+C untuk menghentikan server.\n');
});

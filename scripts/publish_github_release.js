/**
 * AturDana Mobile — Auto-Publish APK ke GitHub Releases (AtomNano/aturdana_mobile)
 * Jalankan: node scripts/publish_github_release.js "Catatan pembaruan..."
 *
 * Otomatis:
 * 1. Membaca versionName & buildNumber dari pubspec.yaml
 * 2. Mengambil token GitHub dari env GITHUB_TOKEN atau Windows Git Credential Manager
 * 3. Membuat / memperbarui GitHub Release tag vX.Y.Z
 * 4. Mengunggah build/app/outputs/flutter-apk/app-release.apk sebagai asset release
 */
const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');

const OWNER = 'AtomNano';
const REPO = 'aturdana_mobile';
const ROOT = path.resolve(__dirname, '..');
const PUBSPEC_PATH = path.join(ROOT, 'pubspec.yaml');
const APK_PATH = path.join(ROOT, 'build', 'app', 'outputs', 'flutter-apk', 'app-release.apk');
const NOTES =
  process.argv.slice(2).join(' ').trim() ||
  'Pembaruan AturDana Mobile (tampilan selaras website + In-App Self-Updater).';

function readPubspecVersion() {
  const content = fs.readFileSync(PUBSPEC_PATH, 'utf8');
  const match = content.match(/^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)/m);
  if (!match) throw new Error('Format version di pubspec.yaml tidak ditemukan');
  return { version: match[1], buildNumber: Number(match[2]) };
}

function getGithubToken() {
  if (process.env.GITHUB_TOKEN) return process.env.GITHUB_TOKEN.trim();
  const res = spawnSync('git', ['credential', 'fill'], {
    input: 'protocol=https\nhost=github.com\n\n',
    encoding: 'utf8',
  });
  if (res.status === 0 && res.stdout) {
    const match = res.stdout.match(/^password=(.+)$/m);
    if (match) return match[1].trim();
  }
  throw new Error('Token GitHub tidak ditemukan. Set GITHUB_TOKEN atau login via git/gh.');
}

async function main() {
  if (!fs.existsSync(APK_PATH)) {
    throw new Error(`APK tidak ditemukan: ${APK_PATH}. Jalankan flutter build apk --release dulu.`);
  }

  const token = getGithubToken();
  const { version, buildNumber } = readPubspecVersion();
  const tag = `v${version}`;
  const assetName = `AturDana-v${version}.apk`;

  const headers = {
    Authorization: `Bearer ${token}`,
    Accept: 'application/vnd.github+json',
    'User-Agent': 'AturDana-Release-Publisher',
    'X-GitHub-Api-Version': '2022-11-28',
  };

  // 1. Cek apakah release tag sudah ada
  let release = null;
  const checkRes = await fetch(
    `https://api.github.com/repos/${OWNER}/${REPO}/releases/tags/${tag}`,
    { headers }
  );
  if (checkRes.status === 200) {
    release = await checkRes.json();
    console.log(`Release ${tag} sudah ada (id=${release.id}), memperbarui asset...`);
  } else {
    const createRes = await fetch(
      `https://api.github.com/repos/${OWNER}/${REPO}/releases`,
      {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          tag_name: tag,
          target_commitish: 'main',
          name: `AturDana Mobile ${tag} (build ${buildNumber})`,
          body: NOTES,
          draft: false,
          prerelease: false,
        }),
      }
    );
    if (!createRes.ok) {
      throw new Error(`Gagal membuat release ${tag}: HTTP ${createRes.status} ${await createRes.text()}`);
    }
    release = await createRes.json();
    console.log(`Release ${tag} berhasil dibuat (id=${release.id})`);
  }

  // 2. Hapus asset lama dengan nama sama (jika ada)
  for (const a of release.assets || []) {
    if (a.name === assetName || a.name.endsWith('.apk')) {
      await fetch(
        `https://api.github.com/repos/${OWNER}/${REPO}/releases/assets/${a.id}`,
        { method: 'DELETE', headers }
      );
    }
  }

  // 3. Upload APK
  const apkBuffer = fs.readFileSync(APK_PATH);
  const uploadUrl = release.upload_url.replace(/\{[^}]+\}$/, '') + `?name=${encodeURIComponent(assetName)}`;
  console.log(`Mengunggah ${assetName} (${(apkBuffer.length / (1024 * 1024)).toFixed(2)} MB)...`);

  const uploadRes = await fetch(uploadUrl, {
    method: 'POST',
    headers: {
      ...headers,
      'Content-Type': 'application/vnd.android.package-archive',
      'Content-Length': String(apkBuffer.length),
    },
    body: apkBuffer,
  });

  if (!uploadRes.ok) {
    throw new Error(`Gagal upload APK: HTTP ${uploadRes.status} ${await uploadRes.text()}`);
  }

  const uploaded = await uploadRes.json();
  console.log(`\nSUKSES! Release ${tag} sudah live di GitHub:`);
  console.log(`- Halaman Release : ${release.html_url}`);
  console.log(`- Link Download   : ${uploaded.browser_download_url}`);
}

main().catch((err) => {
  console.error('ERROR:', err.message);
  process.exit(1);
});

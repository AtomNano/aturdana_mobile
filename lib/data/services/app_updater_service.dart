import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppVersionInfo {
  final String versionName;
  final int versionCode;

  const AppVersionInfo({
    required this.versionName,
    required this.versionCode,
  });

  String get display => 'v$versionName (build $versionCode)';
}

class UpdateInfo {
  final String latestVersion;
  final int? latestBuildNumber;
  final String apkUrl;
  final String releaseNotes;
  final bool hasUpdate;
  final AppVersionInfo currentVersion;

  const UpdateInfo({
    required this.latestVersion,
    this.latestBuildNumber,
    required this.apkUrl,
    required this.releaseNotes,
    required this.hasUpdate,
    required this.currentVersion,
  });
}

class AppUpdaterService {
  static const _channel = MethodChannel('id.aturdana.mobile/updater');
  static const _kUpdateSourceUrl = 'aturdana_update_source_url';

  /// Default: GitHub Releases API publik (gratis 24/7).
  /// Bisa juga diganti ke URL server lokal laptop (mis. http://100.81.231.16:8787/version.json).
  static const String defaultGithubReleaseUrl =
      'https://api.github.com/repos/AtomNano/aturdana_mobile/releases/latest';
  static const String defaultLocalTailscaleUrl =
      'http://100.81.231.16:8787/version.json';

  static Future<AppVersionInfo> getCurrentVersion() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('getAppVersion');
      return AppVersionInfo(
        versionName: (res?['versionName'] as String?) ?? '1.1.0',
        versionCode: (res?['versionCode'] as int?) ?? 2,
      );
    } catch (_) {
      return const AppVersionInfo(versionName: '1.1.0', versionCode: 2);
    }
  }

  static Future<String> getUpdateSourceUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kUpdateSourceUrl) ?? defaultGithubReleaseUrl;
  }

  static Future<void> setUpdateSourceUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      await prefs.remove(_kUpdateSourceUrl);
    } else {
      await prefs.setString(_kUpdateSourceUrl, trimmed);
    }
  }

  /// Bandingkan dua versi semantik (mis. "1.2.0" vs "1.1.0")
  static bool isNewerVersion(
    String latest,
    String current, {
    int? latestBuild,
    int? currentBuild,
  }) {
    if (latestBuild != null && currentBuild != null && latestBuild > currentBuild) {
      return true;
    }
    List<int> parse(String s) {
      final clean = s.replaceFirst(RegExp(r'^[vV]'), '').split('+').first;
      return clean
          .split('.')
          .map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
          .toList();
    }

    final a = parse(latest);
    final b = parse(current);
    final maxLen = a.length > b.length ? a.length : b.length;
    for (int i = 0; i < maxLen; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av > bv) return true;
      if (av < bv) return false;
    }
    return false;
  }

  /// Cek update ke GitHub Releases API atau custom `version.json` lokal.
  static Future<UpdateInfo?> checkForUpdate() async {
    final current = await getCurrentVersion();
    final sourceUrl = await getUpdateSourceUrl();
    final uri = Uri.tryParse(sourceUrl);
    if (uri == null) return null;

    final response = await http
        .get(
          uri,
          headers: const {
            'Accept': 'application/vnd.github+json, application/json',
            'User-Agent': 'AturDana-Mobile-Updater',
          },
        )
        .timeout(const Duration(seconds: 6));

    if (response.statusCode != 200) {
      throw HttpException('Server update merespons HTTP ${response.statusCode}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;

    // Format 1: GitHub Releases API (`tag_name` & `assets`)
    if (data.containsKey('tag_name')) {
      final tag = (data['tag_name'] as String? ?? '').replaceFirst(RegExp(r'^[vV]'), '');
      final body = (data['body'] as String? ?? 'Perbaikan & pembaruan fitur AturDana.').trim();
      final assets = (data['assets'] as List?) ?? [];
      String apkUrl = '';
      for (final a in assets) {
        final m = a as Map<String, dynamic>;
        final name = (m['name'] as String? ?? '').toLowerCase();
        if (name.endsWith('.apk')) {
          apkUrl = (m['browser_download_url'] as String? ?? '');
          break;
        }
      }
      if (apkUrl.isEmpty) return null;
      final hasUpdate = isNewerVersion(tag, current.versionName);
      return UpdateInfo(
        latestVersion: tag,
        apkUrl: apkUrl,
        releaseNotes: body.isEmpty ? 'Pembaruan terbaru tersedia.' : body,
        hasUpdate: hasUpdate,
        currentVersion: current,
      );
    }

    // Format 2: Custom JSON (`version`, `build_number`, `apk_url`, `notes`)
    final version = (data['version'] as String? ?? '').replaceFirst(RegExp(r'^[vV]'), '');
    final buildNum = (data['build_number'] as num?)?.toInt();
    final apkUrl = (data['apk_url'] as String? ?? '').trim();
    final notes = (data['notes'] as String? ?? 'Pembaruan terbaru dari laptop.').trim();
    if (version.isEmpty || apkUrl.isEmpty) return null;

    final hasUpdate = isNewerVersion(
      version,
      current.versionName,
      latestBuild: buildNum,
      currentBuild: current.versionCode,
    );
    return UpdateInfo(
      latestVersion: version,
      latestBuildNumber: buildNum,
      apkUrl: apkUrl,
      releaseNotes: notes,
      hasUpdate: hasUpdate,
      currentVersion: current,
    );
  }

  /// Unduh APK dengan progress streaming ke folder cache aplikasi.
  static Future<File> downloadApk(
    String apkUrl, {
    required void Function(double progress, int receivedBytes, int totalBytes)
        onProgress,
  }) async {
    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(apkUrl));
      req.headers['User-Agent'] = 'AturDana-Mobile-Updater';
      final res = await client.send(req).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) {
        throw HttpException('Gagal mengunduh APK (HTTP ${res.statusCode})');
      }

      final total = res.contentLength ?? 0;
      final tempDir = await getTemporaryDirectory();
      final apkFile = File(p.join(tempDir.path, 'aturdana_update.apk'));
      if (await apkFile.exists()) {
        await apkFile.delete();
      }

      final sink = apkFile.openWrite();
      int received = 0;
      await for (final chunk in res.stream) {
        sink.add(chunk);
        received += chunk.length;
        final ratio = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
        onProgress(ratio, received, total);
      }
      await sink.flush();
      await sink.close();
      return apkFile;
    } finally {
      client.close();
    }
  }

  /// Buka Android Package Installer langsung lewat FileProvider native.
  /// Mengembalikan "INSTALLER_OPENED" atau "NEED_PERMISSION".
  static Future<String> triggerInstall(String filePath) async {
    final res = await _channel.invokeMethod<String>('installApk', {
      'filePath': filePath,
    });
    return res ?? 'INSTALLER_OPENED';
  }
}

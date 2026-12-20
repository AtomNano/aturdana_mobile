import 'dart:io';
import 'package:flutter/material.dart';
import '../data/services/app_updater_service.dart';
import '../theme/app_theme.dart';

class UpdateDialog extends StatefulWidget {
  final UpdateInfo info;

  const UpdateDialog({super.key, required this.info});

  static Future<void> show(BuildContext context, UpdateInfo info) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => UpdateDialog(info: info),
    );
  }

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  bool _downloading = false;
  double _progress = 0;
  int _received = 0;
  int _total = 0;
  File? _downloadedFile;
  String? _statusMessage;
  String? _error;

  String _fmtMb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  Future<void> _startDownloadAndInstall() async {
    setState(() {
      _downloading = true;
      _error = null;
      _statusMessage = 'Mengunduh pembaruan...';
    });

    try {
      final file = _downloadedFile ??
          await AppUpdaterService.downloadApk(
            widget.info.apkUrl,
            onProgress: (p, rec, tot) {
              if (!mounted) return;
              setState(() {
                _progress = p;
                _received = rec;
                _total = tot;
              });
            },
          );

      if (!mounted) return;
      setState(() {
        _downloadedFile = file;
        _downloading = false;
        _statusMessage = 'Membuka installer Android...';
      });

      final res = await AppUpdaterService.triggerInstall(file.path);
      if (!mounted) return;
      if (res == 'NEED_PERMISSION') {
        setState(() {
          _statusMessage =
              'Aktifkan izin "Izinkan dari sumber ini" untuk AturDana, lalu kembali dan tekan "Pasang Sekarang".';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = 'Gagal memproses update: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pct = (_progress * 100).round();

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.orangeSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.system_update_rounded,
              color: AppColors.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Pembaruan Tersedia',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.orangeSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'v${widget.info.currentVersion.versionName}  →  v${widget.info.latestVersion}',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            widget.info.releaseNotes,
            style: TextStyle(
              fontSize: 13,
              color: AppColors.bodyText(context),
              height: 1.4,
            ),
          ),
          if (_downloading) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: _total > 0 ? _progress : null,
                minHeight: 8,
                backgroundColor: AppColors.cardBorder(context),
                valueColor: const AlwaysStoppedAnimation(AppColors.primary),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _total > 0
                  ? '$pct% · ${_fmtMb(_received)} / ${_fmtMb(_total)}'
                  : 'Mengunduh ${_fmtMb(_received)}...',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.mutedText(context),
              ),
            ),
          ],
          if (_statusMessage != null && !_downloading) ...[
            const SizedBox(height: 12),
            Text(
              _statusMessage!,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.expense,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
      actions: [
        if (!_downloading)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Nanti Saja'),
          ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(140, 42),
          ),
          onPressed: _downloading ? null : _startDownloadAndInstall,
          icon: Icon(
            _downloadedFile != null
                ? Icons.install_mobile_rounded
                : Icons.download_rounded,
            size: 18,
          ),
          label: Text(
            _downloading
                ? 'Mengunduh...'
                : (_downloadedFile != null ? 'Pasang Sekarang' : 'Unduh & Pasang'),
          ),
        ),
      ],
    );
  }
}

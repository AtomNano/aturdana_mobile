import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/db/database_helper.dart';
import '../data/services/sync_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';

class SyncScreen extends StatefulWidget {
  final VoidCallback? onDataSynced;

  const SyncScreen({super.key, this.onDataSynced});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  final _serverCtrl = TextEditingController(text: SyncService.defaultServerUrl);
  final _codeCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  bool _usePairingCode = true;
  bool _loading = true;
  bool _busy = false;
  String? _statusMessage;
  bool _isError = false;

  SyncConfig? _config;
  ServerSyncOverview? _overview;
  List<Map<String, dynamic>> _localAccounts = [];
  int _localTxCount = 0;
  int _pendingDirty = 0;
  Map<String, dynamic> _walletMapping = {};

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  @override
  void dispose() {
    _serverCtrl.dispose();
    _codeCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadState({bool forceLoadOverview = false}) async {
    setState(() => _loading = true);
    try {
      final cfg = await SyncService.getConfig();
      _serverCtrl.text = cfg.serverUrl;

      final db = await DatabaseHelper.instance.database;
      final localAccs = await db.query(
        'accounts',
        where: 'deleted_at IS NULL',
        orderBy: 'id ASC',
      );
      final txCountRes = await db.rawQuery(
        'SELECT COUNT(*) AS c FROM transactions WHERE deleted_at IS NULL',
      );
      final localTxCnt = (txCountRes.first['c'] as num?)?.toInt() ?? 0;
      final dirty = await SyncService.getPendingDirtyCount();

      ServerSyncOverview? overview;
      Map<String, dynamic> mapping = _walletMapping;

      if (cfg.isConnected && (!cfg.initialMerged || forceLoadOverview)) {
        try {
          overview = await SyncService.fetchServerOverview();
          mapping = SyncService.suggestWalletMapping(
            localAccounts: localAccs,
            serverAccounts: overview.accounts,
          );
        } catch (e) {
          _statusMessage = 'Terhubung, namun gagal memuat ringkasan server: $e';
          _isError = true;
        }
      }

      if (!mounted) return;
      setState(() {
        _config = cfg;
        _localAccounts = localAccs;
        _localTxCount = localTxCnt;
        _pendingDirty = dirty;
        _overview = overview;
        _walletMapping = mapping;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Gagal memuat status sinkronisasi: $e';
        _isError = true;
        _loading = false;
      });
    }
  }

  Future<void> _connect() async {
    setState(() {
      _busy = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      if (_usePairingCode) {
        if (_codeCtrl.text.trim().isEmpty) {
          throw Exception('Masukkan Kode Sambung 8 karakter dari Website.');
        }
        await SyncService.connectWithPairingCode(
          serverUrl: _serverCtrl.text,
          code: _codeCtrl.text,
        );
      } else {
        if (_emailCtrl.text.trim().isEmpty || _passCtrl.text.isEmpty) {
          throw Exception('Email dan password wajib diisi.');
        }
        await SyncService.connectWithEmailPassword(
          serverUrl: _serverCtrl.text,
          email: _emailCtrl.text,
          password: _passCtrl.text,
        );
      }
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Berhasil tersambung ke Website! Lanjutkan pemetaan dompet di bawah.';
        _isError = false;
      });
      await _loadState(forceLoadOverview: true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = e.toString().replaceFirst('Exception: ', '');
          _isError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runInitialMerge() async {
    if (_overview == null) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      final res = await SyncService.runInitialMerge(
        walletMapping: _walletMapping,
        serverAccounts: _overview!.accounts,
      );
      if (!mounted) return;
      widget.onDataSynced?.call();
      setState(() {
        _statusMessage =
            'Penggabungan sukses! ${res.pushedTransactions} transaksi baru HP dikirim ke Website & ${res.pulledTransactions} riwayat transaksi Website tersinkron di HP (${res.syncedAccounts} dompet).';
        _isError = false;
        _overview = null;
      });
      await _loadState();
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Gagal menggabungkan data: ${e.toString().replaceFirst('Exception: ', '')}';
          _isError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _syncNow() async {
    setState(() {
      _busy = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      final res = await SyncService.syncNow(silent: false);
      if (!mounted) return;
      widget.onDataSynced?.call();
      setState(() {
        _statusMessage = res == null
            ? 'Sinkronisasi sudah mutakhir.'
            : 'Tersinkron! Dikirim: ${res.pushedTransactions} tx · Ditarik: ${res.pulledTransactions} tx.';
        _isError = false;
      });
      await _loadState();
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Gagal sinkronisasi: ${e.toString().replaceFirst('Exception: ', '')}';
          _isError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnect() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Putuskan Sambungan Website?'),
        content: const Text(
          'Data transaksi lokal di HP TIDAK akan dihapus. Anda hanya memutus sinkronisasi otomatis ke Website.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Putuskan'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await SyncService.disconnect();
    setState(() {
      _overview = null;
      _statusMessage = 'Sambungan Website diputus. Aplikasi kembali ke mode 100% lokal.';
      _isError = false;
    });
    await _loadState();
  }

  String _formatSyncTime(String? iso) {
    if (iso == null || iso.isEmpty) return 'Belum pernah';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    return DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final cfg = _config;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sinkronisasi Website'),
      ),
      body: _loading || cfg == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
              children: [
                if (_statusMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: _isError
                          ? AppColors.expense.withValues(alpha: 0.1)
                          : AppColors.income.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: (_isError ? AppColors.expense : AppColors.income)
                            .withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _isError
                              ? Icons.error_outline_rounded
                              : Icons.check_circle_outline_rounded,
                          color: _isError ? AppColors.expense : AppColors.income,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _statusMessage!,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.titleText(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (!cfg.isConnected)
                  _buildConnectCard(context)
                else if (!cfg.initialMerged || _overview != null)
                  _buildInitialMergeWizard(context, cfg)
                else
                  _buildConnectedDashboard(context, cfg),
              ],
            ),
    );
  }

  Widget _buildConnectCard(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.orangeSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.cloud_sync_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Hubungkan ke Website AturDana',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.titleText(context),
                            ),
                          ),
                          Text(
                            'Gabungkan riwayat transaksi lama Website & transaksi baru HP tanpa dobel saldo.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.mutedText(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _serverCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Alamat API Backend Website',
                    prefixIcon: Icon(Icons.link_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Kode Sambung (Google/Web)'),
                        selected: _usePairingCode,
                        onSelected: (_) =>
                            setState(() => _usePairingCode = true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Email & Password'),
                        selected: !_usePairingCode,
                        onSelected: (_) =>
                            setState(() => _usePairingCode = false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_usePairingCode) ...[
                  TextField(
                    controller: _codeCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Kode Sambung 8 Karakter (contoh: ABCD-2345)',
                      prefixIcon: Icon(Icons.vpn_key_rounded),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Cara dapat kode: buka Website AturDana → Pengaturan → klik "Buat Kode Sambung HP Android".',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.mutedText(context),
                    ),
                  ),
                ] else ...[
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email Akun Website',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Password',
                      prefixIcon: Icon(Icons.lock_outline_rounded),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _busy ? null : _connect,
                    icon: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.link_rounded),
                    label: Text(
                      _busy ? 'Menyambungkan...' : 'Sambungkan ke Website',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInitialMergeWizard(BuildContext context, SyncConfig cfg) {
    final ov = _overview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Langkah 2: Wizard Gabung Data Awal',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.titleText(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Akun Website: ${cfg.userEmail ?? '-'}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 12),
                if (ov == null)
                  Center(
                    child: OutlinedButton.icon(
                      onPressed: () => _loadState(forceLoadOverview: true),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Muat Ringkasan Data Website'),
                    ),
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: _PreviewBox(
                          title: 'DATA LAMA WEBSITE',
                          big: '${ov.transactionCount} Transaksi',
                          sub:
                              '${ov.accounts.length} dompet · ${RupiahFormatter.format(ov.totalBalance)}',
                          color: AppColors.transfer,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _PreviewBox(
                          title: 'DATA BARU DI HP',
                          big: '$_localTxCount Transaksi',
                          sub: '${_localAccounts.length} dompet lokal',
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Pemetaan Dompet HP → Website (Anti Saldo Dobel)',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.titleText(context),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Cocokkan dompet di HP ke dompet yang sama di Website. Saldo awal HP TIDAK menimpa saldo Website — hanya transaksi barunya yang ditambahkan secara ACID.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.mutedText(context),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_localAccounts.isEmpty)
                    Text(
                      'Belum ada dompet lokal di HP. Seluruh dompet & transaksi Website akan langsung ditarik ke HP.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.mutedText(context),
                      ),
                    )
                  else
                    ..._localAccounts.map((acc) {
                      final uuid = acc['sync_uuid'] as String;
                      final name = (acc['name'] as String?) ?? 'Dompet';
                      final bal = (acc['balance'] as num?)?.round() ?? 0;
                      final currentVal = _walletMapping[uuid] ?? 'CREATE_NEW';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.subtleBg(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.cardBorder(context)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'HP: $name (${RupiahFormatter.format(bal)})',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<dynamic>(
                              initialValue: currentVal,
                              isDense: true,
                              decoration: const InputDecoration(
                                labelText: 'Gabungkan ke Dompet Website',
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                              ),
                              items: [
                                const DropdownMenuItem<dynamic>(
                                  value: 'CREATE_NEW',
                                  child: Text(
                                    '+ Buat Dompet Baru di Website',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                ...ov.accounts.map(
                                  (sa) => DropdownMenuItem<dynamic>(
                                    value: sa.id,
                                    child: Text(
                                      '${sa.name} (${RupiahFormatter.format(sa.balance)})',
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _walletMapping[uuid] = v);
                                }
                              },
                            ),
                          ],
                        ),
                      );
                    }),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.orangeSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.shield_outlined,
                            color: AppColors.primary, size: 18),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Backup JSON lokal otomatis dibuat sebelum penggabungan berjalan.',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _busy ? null : _runInitialMerge,
                      icon: _busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.merge_type_rounded),
                      label: Text(
                        _busy
                            ? 'Menggabungkan Data...'
                            : 'Gabungkan & Sinkronkan Sekarang',
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Center(
                  child: TextButton(
                    onPressed: _busy ? null : _disconnect,
                    child: const Text(
                      'Batalkan / Ganti Akun',
                      style: TextStyle(color: AppColors.expense),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildConnectedDashboard(BuildContext context, SyncConfig cfg) {
    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.income.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.cloud_done_rounded,
                        color: AppColors.income,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tersambung 2 Arah ke Website',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.titleText(context),
                            ),
                          ),
                          Text(
                            cfg.userEmail ?? cfg.serverUrl,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.mutedText(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Divider(height: 22),
                _InfoRow('Server', cfg.serverUrl),
                const SizedBox(height: 6),
                _InfoRow('Sinkron Terakhir', _formatSyncTime(cfg.lastSyncAt)),
                const SizedBox(height: 6),
                _InfoRow(
                  'Antrean Lokal HP',
                  _pendingDirty == 0
                      ? 'Semua sudah terkirim ✓'
                      : '$_pendingDirty perubahan menunggu dikirim',
                ),
                const SizedBox(height: 10),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Auto-Sync Otomatis',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Otomatis sinkron saat buka aplikasi & catat transaksi (tetap aman saat offline).',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  value: cfg.autoSyncEnabled,
                  onChanged: (v) async {
                    await SyncService.setAutoSyncEnabled(v);
                    await _loadState();
                  },
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _busy ? null : _syncNow,
                    icon: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.sync_rounded),
                    label: Text(
                      _busy ? 'Menyinkronkan...' : 'Sinkronkan Sekarang',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _loadState(forceLoadOverview: true),
                        icon: const Icon(Icons.merge_type_rounded, size: 16),
                        label: const Text('Wizard Gabung', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.expense,
                        ),
                        onPressed: _busy ? null : _disconnect,
                        icon: const Icon(Icons.link_off_rounded, size: 16),
                        label: const Text('Putuskan', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PreviewBox extends StatelessWidget {
  final String title;
  final String big;
  final String sub;
  final Color color;

  const _PreviewBox({
    required this.title,
    required this.big,
    required this.sub,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            big,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.titleText(context),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            sub,
            style: TextStyle(
              fontSize: 10.5,
              color: AppColors.mutedText(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, color: AppColors.mutedText(context)),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.titleText(context),
            ),
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import '../data/models/models.dart';
import '../data/services/finance_service.dart';
import '../theme/app_theme.dart';
import '../utils/rupiah_formatter.dart';
import '../widgets/rupiah_input_field.dart';
import 'account_detail_screen.dart';
import 'statement_reconcile_screen.dart';

class WalletsScreen extends StatefulWidget {
  const WalletsScreen({super.key});

  @override
  State<WalletsScreen> createState() => _WalletsScreenState();
}

class _WalletsScreenState extends State<WalletsScreen> {
  List<AccountModel> _accounts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await FinanceService.instance.getAccounts();
    if (mounted) {
      setState(() {
        _accounts = list;
        _loading = false;
      });
    }
  }

  Future<void> _openWalletForm({AccountModel? edit}) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: edit?.name ?? '');
    final initialCtrl = TextEditingController(
      text: edit != null ? RupiahFormatter.format(edit.initialBalance, withPrefix: false) : '',
    );
    final heldCtrl = TextEditingController(
      text: edit != null && edit.heldBalance > 0
          ? RupiahFormatter.format(edit.heldBalance, withPrefix: false)
          : '',
    );
    String type = edit?.type ?? 'bank';
    String role = edit?.walletRole ?? 'operational';
    String bookType = edit?.bookType ?? 'personal';
    bool excludeFromTotal = edit?.excludeFromTotal ?? false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                decoration: BoxDecoration(
                  color: AppColors.cardBg(ctx),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          edit == null ? 'Tambah Dompet / Rekening' : 'Edit Dompet',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: nameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nama Dompet / Rekening',
                            hintText: 'Contoh: SeaBank / Bank Nagari / GoPay',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Nama dompet wajib diisi'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: type,
                                decoration: const InputDecoration(labelText: 'Jenis'),
                                items: const [
                                  DropdownMenuItem(value: 'cash', child: Text('Tunai')),
                                  DropdownMenuItem(value: 'bank', child: Text('Bank')),
                                  DropdownMenuItem(value: 'ewallet', child: Text('E-Wallet')),
                                  DropdownMenuItem(value: 'investment', child: Text('Investasi')),
                                ],
                                onChanged: (v) {
                                  if (v != null) setModalState(() => type = v);
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: bookType,
                                decoration: const InputDecoration(labelText: 'Buku Kas'),
                                items: const [
                                  DropdownMenuItem(value: 'personal', child: Text('Pribadi')),
                                  DropdownMenuItem(value: 'business', child: Text('Bisnis')),
                                ],
                                onChanged: (v) {
                                  if (v != null) setModalState(() => bookType = v);
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: role,
                          decoration: const InputDecoration(
                            labelText: 'Peran Fungsi Dompet',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'operational',
                              child: Text('Operasional / Harian'),
                            ),
                            DropdownMenuItem(
                              value: 'cold_saving',
                              child: Text('Tabungan Dingin'),
                            ),
                            DropdownMenuItem(
                              value: 'business',
                              child: Text('Operasional Bisnis'),
                            ),
                            DropdownMenuItem(
                              value: 'entrusted',
                              child: Text('Dana Titipan / Kos-kosan'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setModalState(() {
                                role = v;
                                if (v == 'entrusted') excludeFromTotal = true;
                              });
                            }
                          },
                        ),
                        if (edit == null) ...[
                          const SizedBox(height: 12),
                          RupiahInputField(
                            controller: initialCtrl,
                            label: 'Saldo Awal Saat Ini',
                            hintText: '0',
                          ),
                        ],
                        const SizedBox(height: 12),
                        RupiahInputField(
                          controller: heldCtrl,
                          label: 'Saldo Ditahan / Titipan di Rekening Ini (Opsional)',
                          hintText: '0',
                        ),
                        const SizedBox(height: 8),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Pisahkan dari Total Aset Pribadi',
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Cocok untuk rekening dana titipan agar tidak tercampur dengan uang pribadi',
                            style: TextStyle(fontSize: 11.5),
                          ),
                          value: excludeFromTotal,
                          onChanged: (v) => setModalState(() => excludeFromTotal = v),
                        ),
                        const SizedBox(height: 14),
                        ElevatedButton(
                          onPressed: () async {
                            if (!formKey.currentState!.validate()) return;
                            if (edit == null) {
                              await FinanceService.instance.createAccount(
                                name: nameCtrl.text.trim(),
                                type: type,
                                walletRole: role,
                                bookType: bookType,
                                initialBalance:
                                    RupiahFormatter.parseInt(initialCtrl.text),
                                heldBalance:
                                    RupiahFormatter.parseInt(heldCtrl.text),
                                excludeFromTotal: excludeFromTotal,
                              );
                            } else {
                              await FinanceService.instance.updateAccount(
                                id: edit.id!,
                                name: nameCtrl.text.trim(),
                                type: type,
                                walletRole: role,
                                bookType: bookType,
                                heldBalance:
                                    RupiahFormatter.parseInt(heldCtrl.text),
                                excludeFromTotal: excludeFromTotal,
                              );
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                            await _load();
                          },
                          child: Text(edit == null ? 'Simpan Dompet' : 'Simpan Perubahan'),
                        ),
                        if (edit != null) ...[
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.expense,
                                side: BorderSide(
                                  color: AppColors.expense.withValues(alpha: 0.45),
                                ),
                              ),
                              onPressed: () async {
                                if (ctx.mounted) Navigator.pop(ctx);
                                await _confirmDeleteWallet(edit);
                              },
                              icon: const Icon(Icons.delete_outline_rounded, size: 18),
                              label: const Text('Hapus Dompet Ini'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openOpnameDialog(AccountModel acc) async {
    final ctrl = TextEditingController(
      text: RupiahFormatter.format(acc.balance, withPrefix: false),
    );
    final noteCtrl = TextEditingController(text: 'Opname saldo fisik');
    int actualVal = acc.balance;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final diff = actualVal - acc.balance;
          final diffColor = diff == 0
              ? AppColors.income
              : (diff > 0 ? AppColors.income : AppColors.expense);
          final diffText = diff == 0
              ? 'Saldo sudah cocok ✓'
              : (diff > 0
                  ? 'Selisih +${RupiahFormatter.format(diff)} (dicatat Pemasukan Penyesuaian)'
                  : 'Selisih -${RupiahFormatter.format(diff.abs())} (dicatat Pengeluaran Penyesuaian)');

          return AlertDialog(
            title: Text('Opname Cepat · ${acc.name}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Saldo tercatat di aplikasi: ${RupiahFormatter.format(acc.balance)}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  RupiahInputField(
                    controller: ctrl,
                    label: 'Saldo Nyata Saat Ini (M-Banking / Tunai)',
                    autofocus: true,
                    onChangedValue: (v) => setDialogState(() => actualVal = v),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: diffColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      diffText,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: diffColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Catatan Opname',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Batal'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(120, 42),
                ),
                onPressed: diff == 0
                    ? null
                    : () async {
                        await FinanceService.instance.opnameAccountBalance(
                          account: acc,
                          actualPhysicalBalance: actualVal,
                          note: noteCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _load();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Opname "${acc.name}" berhasil disimpan (${RupiahFormatter.format(actualVal)})',
                              ),
                            ),
                          );
                        }
                      },
                child: const Text('Simpan Opname'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmDeleteWallet(AccountModel acc) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus Dompet "${acc.name}"?'),
        content: Text(
          'Dompet dengan saldo ${RupiahFormatter.format(acc.balance)} akan dinonaktifkan dan dikeluarkan dari daftar dompet aktif. Riwayat transaksi lama tetap aman tersimpan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.expense,
              minimumSize: const Size(90, 40),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok == true && acc.id != null) {
      await FinanceService.instance.deleteAccount(acc.id!);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Dompet "${acc.name}" berhasil dihapus')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalAll = _accounts
        .where((a) => !a.excludeFromTotal)
        .fold<int>(0, (s, a) => s + a.balance);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dompet & Rekening'),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const StatementReconcileScreen(),
                ),
              );
              _load();
            },
            icon: const Icon(Icons.picture_as_pdf_rounded,
                size: 18, color: AppColors.primary),
            label: const Text(
              'PDF / CSV',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openWalletForm(),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Dompet'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Total Saldo Aset Aktif',
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        RupiahFormatter.format(totalAll),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Rumus: Jumlah seluruh saldo dompet aktif yang tidak ditandai terpisah (dana titipan).',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (_accounts.isEmpty)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('Belum ada dompet. Tekan + Dompet untuk menambahkan.'),
                    ),
                  )
                else
                  ..._accounts.map((a) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  a.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                  decoration: BoxDecoration(
                                    color: a.excludeFromTotal
                                        ? AppColors.warning.withValues(alpha: 0.14)
                                        : AppColors.orangeSoft,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    a.walletRoleLabel,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: a.excludeFromTotal
                                          ? AppColors.warning
                                          : AppColors.primary,
                                    ),
                                  ),
                              ),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                  Text(
                                    RupiahFormatter.format(a.balance),
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.titleText(context),
                                    ),
                                  ),
                                if (a.heldBalance > 0)
                                  Text(
                                    'Ditahan: ${RupiahFormatter.format(a.heldBalance)} · Siap pakai: ${RupiahFormatter.format(a.usableBalance)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.warning,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                if (a.excludeFromTotal)
                                  const Text(
                                    'Dipisahkan dari Total Aset Pribadi',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 34),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                        foregroundColor: AppColors.transfer,
                                        side: BorderSide(
                                          color: AppColors.transfer
                                              .withValues(alpha: 0.45),
                                        ),
                                      ),
                                      onPressed: () async {
                                        if (a.id != null) {
                                          await Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  AccountDetailScreen(
                                                      accountId: a.id!),
                                            ),
                                          );
                                          await _load();
                                        }
                                      },
                                      icon: const Icon(
                                          Icons.receipt_long_rounded,
                                          size: 15),
                                      label: const Text('Mutasi',
                                          style: TextStyle(fontSize: 11.5)),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 34),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                        foregroundColor: AppColors.primary,
                                        side: BorderSide(
                                          color: AppColors.primary
                                              .withValues(alpha: 0.45),
                                        ),
                                      ),
                                      onPressed: () => _openOpnameDialog(a),
                                      icon: const Icon(Icons.tune_rounded,
                                          size: 15),
                                      label: const Text('Opname Saldo',
                                          style: TextStyle(fontSize: 11.5)),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 34),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                      ),
                                      onPressed: () => _openWalletForm(edit: a),
                                      icon: const Icon(Icons.edit_outlined,
                                          size: 15),
                                      label: const Text('Edit',
                                          style: TextStyle(fontSize: 11.5)),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 34),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                        foregroundColor: AppColors.expense,
                                        side: BorderSide(
                                          color: AppColors.expense
                                              .withValues(alpha: 0.4),
                                        ),
                                      ),
                                      onPressed: () => _confirmDeleteWallet(a),
                                      icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 15),
                                      label: const Text('Hapus',
                                          style: TextStyle(fontSize: 11.5)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}

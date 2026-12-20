import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'data/services/local_auth_service.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'screens/pin_lock_screen.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Pastikan error widget di mode release tidak pernah menampilkan layar hitam/abu kosong
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      color: AppColors.bgPageLight,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Terjadi kendala tampilan:\n${details.exceptionAsString()}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.expense, fontSize: 13),
          ),
        ),
      ),
    );
  };

  // Langsung render frame pertama tanpa blocking await agar tidak pernah stuck black screen
  runApp(const AturDanaApp());
}

class AturDanaApp extends StatelessWidget {
  const AturDanaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance,
      builder: (_, mode, _) => MaterialApp(
        title: 'AturDana',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        home: const _AppGate(),
      ),
    );
  }
}

class _AppGate extends StatefulWidget {
  const _AppGate();

  @override
  State<_AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<_AppGate> {
  bool _loading = true;
  bool _setupDone = false;
  bool _needsPin = false;
  String? _bootError;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      await initializeDateFormatting('id_ID', null)
          .timeout(const Duration(seconds: 4));
    } catch (_) {}

    try {
      await ThemeController.instance.load().timeout(const Duration(seconds: 3));
    } catch (_) {}

    try {
      final setupDone = await LocalAuthService.isSetupDone()
          .timeout(const Duration(seconds: 4));
      final pinEnabled = await LocalAuthService.isPinEnabled()
          .timeout(const Duration(seconds: 4));
      if (mounted) {
        setState(() {
          _setupDone = setupDone;
          _needsPin = setupDone && pinEnabled;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _bootError = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: AppColors.bgPageLight,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.asset(
                  'assets/images/logo-aturdana-icon.png',
                  width: 72,
                  height: 72,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.account_balance_wallet_rounded,
                    size: 56,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const CircularProgressIndicator(color: AppColors.primary),
            ],
          ),
        ),
      );
    }

    if (_bootError != null) {
      return Scaffold(
        backgroundColor: AppColors.bgPageLight,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline,
                    size: 44, color: AppColors.expense),
                const SizedBox(height: 12),
                Text(
                  'Gagal memuat data lokal:\n$_bootError',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    setState(() {
                      _loading = true;
                      _bootError = null;
                    });
                    _bootstrap();
                  },
                  child: const Text('Coba Lagi'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!_setupDone) {
      return OnboardingScreen(
        onCompleted: () => setState(() {
          _setupDone = true;
          _needsPin = false;
        }),
      );
    }
    if (_needsPin) {
      return PinLockScreen(
        onUnlocked: () => setState(() => _needsPin = false),
      );
    }
    return const MainShell();
  }
}

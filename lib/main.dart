import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'data/services/local_auth_service.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'screens/pin_lock_screen.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);
  await ThemeController.instance.load();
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

  @override
  void initState() {
    super.initState();
    _checkState();
  }

  Future<void> _checkState() async {
    final setupDone = await LocalAuthService.isSetupDone();
    final pinEnabled = await LocalAuthService.isPinEnabled();
    if (mounted) {
      setState(() {
        _setupDone = setupDone;
        _needsPin = setupDone && pinEnabled;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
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

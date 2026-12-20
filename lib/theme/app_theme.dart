import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Design System v2 — 100% selaras dengan Website AturDana (`resources/css/app.css`)
/// Brand: Orange #F97316 -> #EA6C0A | Light Page: #FFF7ED | Sidebar: #FFF3E0
/// Dark Page: #141414 | Dark Surface: #14171F / #1E1E1E | Dark Sidebar: #181818
class AppColors {
  // Brand Orange
  static const Color primary = Color(0xFFF97316); // --orange
  static const Color primaryDark = Color(0xFFEA6C0A); // --orange-dark
  static const Color primaryDeeper = Color(0xFFC2601A); // --orange-deeper (teks/link)
  static const Color primaryLight = Color(0xFFFFF7ED); // --color-primary-light
  static const Color orangeSoft = Color(0x1AF97316); // rgba(249,115,22,.10)

  // Light Mode Surfaces
  static const Color bgPageLight = Color(0xFFFFF7ED); // --bg-page
  static const Color bgSidebarLight = Color(0xFFFFF3E0); // sidebar warm
  static const Color bgSurfaceLight = Color(0xFFFFFFFF);
  static const Color borderLight = Color(0xFFE2E8F0);
  static const Color borderOrangeSoft = Color(0x2EF97316);

  // Dark Mode Surfaces
  static const Color bgPageDark = Color(0xFF141414);
  static const Color bgSidebarDark = Color(0xFF181818);
  static const Color bgSurfaceDark = Color(0xFF14171F);
  static const Color bgHeaderDark = Color(0xFF242424);
  static const Color borderDark = Color(0xFF27272A);

  // Semantic Text (Light)
  static const Color textPrimary = Color(0xFF1C1917); // Stone 900
  static const Color textSecondary = Color(0xFF44403C); // Stone 700
  static const Color textMuted = Color(0xFF78716C); // Stone 500
  static const Color border = Color(0xFFE7E5E4);
  static const Color surface = bgPageLight;
  static const Color card = bgSurfaceLight;

  // Semantic Status Colors (identik dengan Tailwind website AturDana)
  static const Color income = Color(0xFF059669); // emerald-600
  static const Color incomeBg = Color(0xFFECFDF5);
  static const Color expense = Color(0xFFE11D48); // rose-600
  static const Color expenseBg = Color(0xFFFFF1F2);
  static const Color transfer = Color(0xFF2563EB); // blue-600
  static const Color transferBg = Color(0xFFEFF6FF);
  static const Color warning = Color(0xFFD97706); // amber-600
  static const Color warningBg = Color(0xFFFFFBEB);
  static const Color business = Color(0xFF059669); // emerald-600 (Bisnis di web)
  static const Color businessBg = Color(0xFFECFDF5);
  static const Color custodial = Color(0xFFF59E0B); // amber-500 (Kos/Titipan)
  static const Color custodialBg = Color(0xFFFFFBEB);
  static const Color slateDark = Color(0xFF0F172A);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color pageBg(BuildContext context) =>
      isDark(context) ? bgPageDark : bgPageLight;

  static Color cardBg(BuildContext context) =>
      isDark(context) ? bgSurfaceDark : bgSurfaceLight;

  static Color sidebarBg(BuildContext context) =>
      isDark(context) ? bgSidebarDark : bgSidebarLight;

  static Color headerBg(BuildContext context) =>
      isDark(context) ? bgHeaderDark : Colors.white;

  static Color cardBorder(BuildContext context) =>
      isDark(context) ? borderDark : borderLight;

  static Color titleText(BuildContext context) =>
      isDark(context) ? const Color(0xFFFAFAF9) : textPrimary;

  static Color bodyText(BuildContext context) =>
      isDark(context) ? const Color(0xFFD6D3D1) : textSecondary;

  static Color mutedText(BuildContext context) =>
      isDark(context) ? const Color(0xFFA8A29E) : textMuted;
}

class ThemeController extends ValueNotifier<ThemeMode> {
  static final ThemeController instance = ThemeController._internal();
  static const _kThemeKey = 'aturdana_theme_mode';

  ThemeController._internal() : super(ThemeMode.light);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kThemeKey);
    value = saved == 'dark' ? ThemeMode.dark : ThemeMode.light;
  }

  Future<void> toggle() async {
    final next = value == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    value = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kThemeKey, next == ThemeMode.dark ? 'dark' : 'light');
  }
}

class AppTheme {
  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.primaryDark,
        surface: AppColors.bgPageLight,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: AppColors.bgPageLight,
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.bgSurfaceLight,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.borderLight),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.8),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          minimumSize: const Size(48, 46),
          side: const BorderSide(color: AppColors.borderLight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }

  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.primaryDark,
        surface: AppColors.bgPageDark,
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: AppColors.bgPageDark,
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.bgHeaderDark,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.bgSurfaceDark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.borderDark),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF1E1E1E),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.borderDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.borderDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.8),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Design System v2 — 100% selaras dengan Website AturDana (`resources/css/app.css`)
/// Font: Plus Jakarta Sans (offline TTF)
/// Brand: Orange #F97316 -> #EA6C0A | Light Page: #FFF7ED | Sidebar: #FFF3E0
/// Dark Page: #141414 | Dark Surface: #14171F / #1E1E1E | Dark Sidebar: #181818
class AppColors {
  static const String fontFamily = 'PlusJakartaSans';

  // Brand Orange
  static const Color primary = Color(0xFFF97316);
  static const Color primaryDark = Color(0xFFEA6C0A);
  static const Color primaryDeeper = Color(0xFFC2601A);
  static const Color primaryLight = Color(0xFFFFF7ED);
  static const Color orangeSoft = Color(0x1AF97316);

  // Light Mode Surfaces
  static const Color bgPageLight = Color(0xFFFFF7ED);
  static const Color bgSidebarLight = Color(0xFFFFF3E0);
  static const Color bgSurfaceLight = Color(0xFFFFFFFF);
  static const Color borderLight = Color(0xFFE7E5E4);
  static const Color borderOrangeSoft = Color(0x2EF97316);

  // Dark Mode Surfaces
  static const Color bgPageDark = Color(0xFF141414);
  static const Color bgSidebarDark = Color(0xFF181818);
  static const Color bgSurfaceDark = Color(0xFF1E1E1E);
  static const Color bgHeaderDark = Color(0xFF1F1F1F);
  static const Color borderDark = Color(0xFF2E2E32);

  // Semantic Text (Light)
  static const Color textPrimary = Color(0xFF1C1917);
  static const Color textSecondary = Color(0xFF44403C);
  static const Color textMuted = Color(0xFF78716C);
  static const Color border = borderLight;
  static const Color surface = bgPageLight;
  static const Color card = bgSurfaceLight;

  // Semantic Status Colors
  static const Color income = Color(0xFF059669);
  static const Color incomeBg = Color(0xFFECFDF5);
  static const Color expense = Color(0xFFE11D48);
  static const Color expenseBg = Color(0xFFFFF1F2);
  static const Color transfer = Color(0xFF2563EB);
  static const Color transferBg = Color(0xFFEFF6FF);
  static const Color warning = Color(0xFFD97706);
  static const Color warningBg = Color(0xFFFFFBEB);
  static const Color business = Color(0xFF059669);
  static const Color businessBg = Color(0xFFECFDF5);
  static const Color custodial = Color(0xFFF59E0B);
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

  static Color subtleBg(BuildContext context) =>
      isDark(context) ? const Color(0xFF262626) : const Color(0xFFF8FAFC);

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

  void _applySystemUi(ThemeMode mode) {
    final isDark = mode == ThemeMode.dark;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor:
            isDark ? AppColors.bgHeaderDark : Colors.white,
        systemNavigationBarIconBrightness:
            isDark ? Brightness.light : Brightness.dark,
      ),
    );
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kThemeKey);
    final mode = saved == 'dark' ? ThemeMode.dark : ThemeMode.light;
    value = mode;
    _applySystemUi(mode);
  }

  Future<void> toggle() async {
    final next = value == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    value = next;
    _applySystemUi(next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kThemeKey, next == ThemeMode.dark ? 'dark' : 'light');
  }
}

class AppTheme {
  static TextTheme _buildTextTheme(Color title, Color body, Color muted) {
    return TextTheme(
      headlineSmall: TextStyle(
        fontFamily: AppColors.fontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: title,
        height: 1.3,
      ),
      titleLarge: TextStyle(
        fontFamily: AppColors.fontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: title,
        height: 1.3,
      ),
      titleMedium: TextStyle(
        fontFamily: AppColors.fontFamily,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: title,
      ),
      bodyLarge: TextStyle(
        fontFamily: AppColors.fontFamily,
        fontSize: 14.5,
        fontWeight: FontWeight.w400,
        color: body,
        height: 1.45,
      ),
      bodyMedium: TextStyle(
        fontFamily: AppColors.fontFamily,
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        color: body,
        height: 1.4,
      ),
      bodySmall: TextStyle(
        fontFamily: AppColors.fontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: muted,
      ),
      labelMedium: TextStyle(
        fontFamily: AppColors.fontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: muted,
      ),
    );
  }

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: AppColors.fontFamily,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.primaryDark,
        surface: AppColors.bgSurfaceLight,
        onSurface: AppColors.textPrimary,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: AppColors.bgPageLight,
    );

    return base.copyWith(
      textTheme: _buildTextTheme(
        AppColors.textPrimary,
        AppColors.textSecondary,
        AppColors.textMuted,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: AppColors.fontFamily,
          color: AppColors.textPrimary,
          fontSize: 16.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.bgSurfaceLight,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.borderLight),
        ),
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          fontFamily: AppColors.fontFamily,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.borderLight,
        thickness: 1,
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: AppColors.primary,
        unselectedLabelColor: AppColors.textMuted,
        indicatorColor: AppColors.primary,
        labelStyle: TextStyle(
          fontFamily: AppColors.fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: AppColors.fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: AppColors.orangeSoft,
        labelStyle: const TextStyle(
          fontFamily: AppColors.fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
        ),
        side: const BorderSide(color: AppColors.borderLight),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        labelStyle: const TextStyle(
          fontFamily: AppColors.fontFamily,
          fontSize: 13,
          color: AppColors.textMuted,
        ),
        hintStyle: const TextStyle(
          fontFamily: AppColors.fontFamily,
          fontSize: 13,
          color: Color(0xFFA8A29E),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size.fromHeight(46),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: AppColors.fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          minimumSize: const Size(48, 44),
          side: const BorderSide(color: AppColors.borderLight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: AppColors.fontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  static ThemeData dark() {
    const title = Color(0xFFFAFAF9);
    const body = Color(0xFFD6D3D1);
    const muted = Color(0xFFA8A29E);

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: AppColors.fontFamily,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.primaryDark,
        surface: AppColors.bgSurfaceDark,
        onSurface: title,
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: AppColors.bgPageDark,
    );

    return base.copyWith(
      textTheme: _buildTextTheme(title, body, muted),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.bgHeaderDark,
        foregroundColor: title,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: AppColors.fontFamily,
          color: title,
          fontSize: 16.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.bgSurfaceDark,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.borderDark),
        ),
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.bgSurfaceDark,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          fontFamily: AppColors.fontFamily,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: title,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.borderDark,
        thickness: 1,
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: AppColors.primary,
        unselectedLabelColor: muted,
        indicatorColor: AppColors.primary,
        labelStyle: TextStyle(
          fontFamily: AppColors.fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: AppColors.fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: const Color(0xFF262626),
        selectedColor: AppColors.primary.withValues(alpha: 0.22),
        labelStyle: const TextStyle(
          fontFamily: AppColors.fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: body,
        ),
        side: const BorderSide(color: AppColors.borderDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF262626),
        labelStyle: const TextStyle(
          fontFamily: AppColors.fontFamily,
          fontSize: 13,
          color: muted,
        ),
        hintStyle: const TextStyle(
          fontFamily: AppColors.fontFamily,
          fontSize: 13,
          color: Color(0xFF78716C),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.borderDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.borderDark),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size.fromHeight(46),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: AppColors.fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: title,
          minimumSize: const Size(48, 44),
          side: const BorderSide(color: AppColors.borderDark),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontFamily: AppColors.fontFamily,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

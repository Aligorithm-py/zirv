import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'local_store.dart';

/// ZİRV — "Summit Night" tasarım sistemi.
/// Koyu mod varsayılan; volt-lime vurgu, elektrik moru ana renk, közlü turuncu seri rengi.
class AppThemeController extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.dark;

  ThemeMode get themeMode => _themeMode;
  bool get isDark => _themeMode == ThemeMode.dark;

  /// Kayıtlı tema tercihini yükler (main içinde LocalStore.init sonrası).
  void loadSaved() {
    final saved = LocalStore.themeDark;
    if (saved != null) {
      _themeMode = saved ? ThemeMode.dark : ThemeMode.light;
    }
  }

  void toggleTheme() {
    _themeMode = isDark ? ThemeMode.light : ThemeMode.dark;
    LocalStore.setThemeDark(isDark);
    notifyListeners();
  }

  void setDark(bool dark) {
    final next = dark ? ThemeMode.dark : ThemeMode.light;
    if (_themeMode != next) {
      _themeMode = next;
      LocalStore.setThemeDark(dark);
      notifyListeners();
    }
  }
}

/// Sabit marka renkleri (moddan bağımsız)
class ZirvColors {
  ZirvColors._();

  static const Color volt = Color(0xFFD4FF3A); // imza vurgu
  static const Color voltDeep = Color(0xFFA8D600);
  static const Color violet = Color(0xFF8B6CFF);
  static const Color violetDeep = Color(0xFF5B3DF5);
  static const Color ember = Color(0xFFFF6B2C); // seri / ateş
  static const Color gold = Color(0xFFFFC93C); // XP
  static const Color mint = Color(0xFF3DDC97); // başarı
  static const Color ink = Color(0xFF08090C);
  static const Color night = Color(0xFF12141A);
}

typedef ZirvPalette = BecomePalette;

class BecomePalette {
  final bool isDark;

  const BecomePalette._(this.isDark);

  factory BecomePalette.of(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return BecomePalette._(brightness == Brightness.dark);
  }

  // Ana arka plan
  Color get background =>
      isDark ? const Color(0xFF08090C) : const Color(0xFFF2F0EA);

  // Kart ve yüzeyler
  Color get surface => isDark ? const Color(0xFF12141A) : Colors.white;

  // İkincil iç kart / liste elemanı yüzeyi
  Color get surfaceAlt =>
      isDark ? const Color(0xFF1A1D25) : const Color(0xFFF6F4EF);

  // Tamamlanan / olumlu kart yüzeyi
  Color get successSurface =>
      isDark ? const Color(0xFF0E2A1F) : const Color(0xFFE3F7EC);

  // Ana metin rengi
  Color get textPrimary =>
      isDark ? const Color(0xFFF4F4F0) : const Color(0xFF0B0C10);

  // İkincil / soluk metin rengi
  Color get textSecondary => isDark
      ? const Color(0xFF9A9DA8)
      : const Color(0xFF0B0C10).withValues(alpha: 0.58);

  Color get slateDark =>
      isDark ? const Color(0xFFF4F4F0) : const Color(0xFF0B0C10);

  // Kahraman kartı (her iki modda da koyu ve iddialı)
  Color get heroCard =>
      isDark ? const Color(0xFF17132B) : const Color(0xFF0B0C10);

  // Ana etkileşim rengi (butonlar, seçili durumlar)
  Color get slateBlue => isDark ? ZirvColors.violet : ZirvColors.violetDeep;

  // Başarı rengi
  Color get sageGreen => isDark ? ZirvColors.mint : const Color(0xFF0FA968);

  Color get border => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : Colors.black.withValues(alpha: 0.07);

  Color get shadow => isDark
      ? Colors.black.withValues(alpha: 0.45)
      : Colors.black.withValues(alpha: 0.06);

  // Yeni tasarım yardımcıları
  Color get volt => ZirvColors.volt;
  Color get ember => ZirvColors.ember;
  Color get gold => ZirvColors.gold;

  /// Metin olarak kullanılacak volt tonu (açık modda okunur kalması için koyulaştırılır)
  Color get voltText => isDark ? ZirvColors.volt : const Color(0xFF5E7A00);

  LinearGradient get heroGradient => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF2A1F5C), Color(0xFF120F22), Color(0xFF08090C)],
        stops: [0.0, 0.55, 1.0],
      );

  LinearGradient get accentGradient => const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [ZirvColors.violet, ZirvColors.violetDeep],
      );

  // Eski renk sabitleriyle uyumluluk
  Color get backgroundCream => background;
  Color get surfaceWhite => surface;
  Color get textDark => textPrimary;
  Color get textMuted => textSecondary;
  Color get primarySlate => slateDark;
  Color get softSky => slateBlue;
  Color get accentSage => sageGreen;
}

TextTheme _buildTextTheme(TextTheme base, Color color) {
  final body = GoogleFonts.plusJakartaSansTextTheme(base);
  TextStyle? display(TextStyle? s, {double? spacing}) =>
      GoogleFonts.spaceGrotesk(textStyle: s).copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: spacing ?? -0.5,
      );
  return body
      .copyWith(
        displayLarge: display(body.displayLarge, spacing: -1.5),
        displayMedium: display(body.displayMedium, spacing: -1.2),
        displaySmall: display(body.displaySmall, spacing: -1),
        headlineLarge: display(body.headlineLarge),
        headlineMedium: display(body.headlineMedium),
        headlineSmall: display(body.headlineSmall),
        titleLarge: display(body.titleLarge, spacing: -0.2),
      )
      .apply(bodyColor: color, displayColor: color);
}

ThemeData _buildTheme({
  required Brightness brightness,
  required Color bg,
  required Color surface,
  required Color primary,
  required Color onBg,
}) {
  final base = brightness == Brightness.dark
      ? ThemeData.dark(useMaterial3: true)
      : ThemeData.light(useMaterial3: true);

  return base.copyWith(
    brightness: brightness,
    scaffoldBackgroundColor: bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primary,
      brightness: brightness,
      primary: primary,
      secondary: ZirvColors.volt,
      tertiary: ZirvColors.ember,
      surface: surface,
    ),
    textTheme: _buildTextTheme(base.textTheme, onBg),
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      foregroundColor: onBg,
      titleTextStyle: GoogleFonts.spaceGrotesk(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: onBg,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: GoogleFonts.plusJakartaSans(
          fontWeight: FontWeight.w800,
          fontSize: 15,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: primary, width: 1.5),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: brightness == Brightness.dark
          ? const Color(0xFF1F2330)
          : ZirvColors.ink,
      contentTextStyle: GoogleFonts.plusJakartaSans(
        color: Colors.white,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: ZirvColors.volt,
    ),
  );
}

ThemeData buildLightTheme() => _buildTheme(
      brightness: Brightness.light,
      bg: const Color(0xFFF2F0EA),
      surface: Colors.white,
      primary: ZirvColors.violetDeep,
      onBg: const Color(0xFF0B0C10),
    );

ThemeData buildDarkTheme() => _buildTheme(
      brightness: Brightness.dark,
      bg: const Color(0xFF08090C),
      surface: const Color(0xFF12141A),
      primary: ZirvColors.violet,
      onBg: const Color(0xFFF4F4F0),
    );

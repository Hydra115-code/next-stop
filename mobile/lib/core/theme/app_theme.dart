import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens y componentes compartidos de NextStop.
class AppTheme {
  AppTheme._();

  static const Color rojo = Color(0xFFE32636);
  static const Color rojoOscuro = Color(0xFFB91C2A);
  static const Color rojoClarito = Color(0xFFFFF1F2);
  static const Color negro = Color(0xFF171A20);
  static const Color grisFondo = Color(0xFFF5F6F8);
  static const Color grisTarjeta = Color(0xFFFFFFFF);
  static const Color grisTexto = Color(0xFF596579);
  static const Color verde = Color(0xFF16834A);
  static const Color borde = Color(0xFFE1E5EB);

  static const _r12 = 12.0;
  static const _r16 = 16.0;
  static const _r20 = 20.0;

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: rojo,
      onPrimary: Colors.white,
      primaryContainer: rojoClarito,
      onPrimaryContainer: rojoOscuro,
      secondary: grisTexto,
      onSecondary: Colors.white,
      surface: grisTarjeta,
      onSurface: negro,
      error: Color(0xFFB42318),
      onError: Colors.white,
    );
    final base = GoogleFonts.interTextTheme(ThemeData.light().textTheme);
    return _base(
      brightness: Brightness.light,
      scheme: scheme,
      background: grisFondo,
      divider: borde,
      textTheme: base.copyWith(
        headlineLarge: base.headlineLarge?.copyWith(
            color: negro, fontWeight: FontWeight.w700, letterSpacing: -0.8),
        headlineMedium: base.headlineMedium?.copyWith(
            color: negro, fontWeight: FontWeight.w700, letterSpacing: -0.5),
        titleLarge: base.titleLarge?.copyWith(
            color: negro, fontWeight: FontWeight.w700, letterSpacing: -0.25),
        titleMedium: base.titleMedium
            ?.copyWith(color: negro, fontWeight: FontWeight.w600),
        bodyLarge: base.bodyLarge?.copyWith(color: negro, height: 1.35),
        bodyMedium: base.bodyMedium?.copyWith(color: grisTexto, height: 1.4),
        labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }

  static ThemeData dark() {
    const background = Color(0xFF111318);
    const surface = Color(0xFF1A1D24);
    const elevated = Color(0xFF222630);
    const line = Color(0xFF303540);
    const text = Color(0xFFF4F5F7);
    const muted = Color(0xFFADB5C2);
    const scheme = ColorScheme.dark(
      primary: Color(0xFFFF5865),
      onPrimary: Color(0xFF30070B),
      primaryContainer: Color(0xFF4A171D),
      onPrimaryContainer: Color(0xFFFFDADD),
      secondary: Color(0xFFB6C0CF),
      onSecondary: Color(0xFF1A1D24),
      surface: surface,
      onSurface: text,
      surfaceContainerHighest: elevated,
      error: Color(0xFFFF8A80),
      onError: Color(0xFF3B0906),
    );
    final base = GoogleFonts.interTextTheme(ThemeData.dark().textTheme);
    return _base(
      brightness: Brightness.dark,
      scheme: scheme,
      background: background,
      divider: line,
      textTheme: base.copyWith(
        headlineLarge: base.headlineLarge?.copyWith(
            color: text, fontWeight: FontWeight.w700, letterSpacing: -0.8),
        headlineMedium: base.headlineMedium?.copyWith(
            color: text, fontWeight: FontWeight.w700, letterSpacing: -0.5),
        titleLarge: base.titleLarge?.copyWith(
            color: text, fontWeight: FontWeight.w700, letterSpacing: -0.25),
        titleMedium: base.titleMedium
            ?.copyWith(color: text, fontWeight: FontWeight.w600),
        bodyLarge: base.bodyLarge?.copyWith(color: text, height: 1.35),
        bodyMedium: base.bodyMedium?.copyWith(color: muted, height: 1.4),
        labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }

  static ThemeData _base({
    required Brightness brightness,
    required ColorScheme scheme,
    required Color background,
    required Color divider,
    required TextTheme textTheme,
  }) {
    final dark = brightness == Brightness.dark;
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(_r12),
      borderSide: BorderSide(color: divider),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      dividerColor: divider,
      textTheme: textTheme,
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
      }),
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? const Color(0xFF171A20) : Colors.white,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 1,
        shadowColor: Colors.black.withValues(alpha: .08),
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(_r20),
          side: BorderSide(color: divider),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: rojo,
          foregroundColor: Colors.white,
          disabledBackgroundColor:
              dark ? elevatedDark : const Color(0xFFE2E5E9),
          disabledForegroundColor:
              dark ? const Color(0xFF818A98) : const Color(0xFF798291),
          minimumSize: const Size(48, 54),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(_r16)),
          elevation: 0,
          textStyle: textTheme.labelLarge?.copyWith(fontSize: 15),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: rojo,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(_r16)),
          textStyle: textTheme.labelLarge?.copyWith(fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.onSurface,
          minimumSize: const Size(48, 50),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(_r16)),
          side: BorderSide(color: divider),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: dark ? const Color(0xFFFF7480) : rojoOscuro,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(_r12)),
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? elevatedDark : Colors.white,
        hintStyle: textTheme.bodyLarge?.copyWith(
            color: dark ? const Color(0xFF858E9D) : const Color(0xFF778294)),
        labelStyle: textTheme.bodyMedium,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_r12),
          borderSide: BorderSide(color: scheme.primary, width: 1.7),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_r12),
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(_r12),
          borderSide: BorderSide(color: scheme.error, width: 1.7),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurface.withValues(alpha: .65),
        labelStyle: textTheme.labelLarge?.copyWith(fontSize: 13),
        unselectedLabelStyle: textTheme.labelLarge?.copyWith(fontSize: 13),
        indicatorColor: scheme.primary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: divider,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            dark ? const Color(0xFF30343D) : const Color(0xFF20242C),
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(_r16)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      dividerTheme: DividerThemeData(color: divider, thickness: 1, space: 1),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? Colors.white : null),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? scheme.primary : null),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        side: BorderSide(
            color: dark ? const Color(0xFF697384) : const Color(0xFF929CAB)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    );
  }

  static const Color elevatedDark = Color(0xFF252A34);
}

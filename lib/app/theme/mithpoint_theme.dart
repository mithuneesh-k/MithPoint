import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class MithPointTheme {
  static const Color mithBlue = Color(0xFF2563EB);
  static const Color mithDeepBlue = Color(0xFF1D4ED8);
  static const Color mithIceBlue = Color(0xFFEFF6FF);
  static const Color mithBlueTint = Color(0xFFDBEAFE);
  static const Color mithCanvas = Color(0xFFF8FAFC);
  static const Color mithInk = Color(0xFF0F172A);
  static const Color mithMuted = Color(0xFF64748B);
  static const Color mithBorder = Color(0xFFE2E8F0);

  static ColorScheme buildLightColorScheme([Color primary = mithBlue]) {
    return ColorScheme.light(
      primary: primary,
      onPrimary: Colors.white,
      primaryContainer: mithBlueTint,
      onPrimaryContainer: mithDeepBlue,
      secondary: const Color(0xFF1E40AF),
      onSecondary: Colors.white,
      secondaryContainer: mithIceBlue,
      onSecondaryContainer: mithDeepBlue,
      tertiary: const Color(0xFF0284C7),
      onTertiary: Colors.white,
      surface: Colors.white,
      onSurface: mithInk,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: mithCanvas,
      surfaceContainer: const Color(0xFFF1F5F9),
      surfaceContainerHigh: const Color(0xFFE2E8F0),
      surfaceContainerHighest: const Color(0xFFCBD5E1),
      onSurfaceVariant: mithMuted,
      outline: const Color(0xFFCBD5E1),
      outlineVariant: mithBorder,
      error: const Color(0xFFDC2626),
      onError: Colors.white,
    );
  }

  static ColorScheme buildDarkColorScheme({
    Color primary = const Color(0xFF3B82F6),
    bool amoled = false,
  }) {
    final bg = amoled ? Colors.black : const Color(0xFF0B1120);
    final surface = amoled ? const Color(0xFF0D1424) : const Color(0xFF111827);
    return ColorScheme.dark(
      primary: primary,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFF1E3A8A),
      onPrimaryContainer: const Color(0xFFDBEAFE),
      secondary: const Color(0xFF60A5FA),
      onSecondary: const Color(0xFF0B1120),
      secondaryContainer: const Color(0xFF172554),
      onSecondaryContainer: const Color(0xFFBFDBFE),
      surface: surface,
      onSurface: const Color(0xFFF8FAFC),
      surfaceContainerLowest: bg,
      surfaceContainerLow: surface,
      surfaceContainer: const Color(0xFF1E293B),
      surfaceContainerHigh: const Color(0xFF334155),
      surfaceContainerHighest: const Color(0xFF475569),
      onSurfaceVariant: const Color(0xFF94A3B8),
      outline: const Color(0xFF334155),
      outlineVariant: const Color(0xFF1E293B),
      error: const Color(0xFFF87171),
      onError: const Color(0xFF0B1120),
    );
  }

  static ThemeData buildTheme({
    required ColorScheme colorScheme,
    bool amoledDark = false,
    double cardRadius = 16.0,
    bool compactDensity = false,
  }) {
    final isDark = colorScheme.brightness == Brightness.dark;
    final scaffoldBg = isDark
        ? (amoledDark ? Colors.black : const Color(0xFF0B1120))
        : mithCanvas;
    final cardColor = isDark
        ? (amoledDark ? const Color(0xFF0D1424) : const Color(0xFF111827))
        : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF1E293B)
        : mithBorder;

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      visualDensity:
          compactDensity ? VisualDensity.compact : VisualDensity.standard,
      scaffoldBackgroundColor: scaffoldBg,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: 58,
        backgroundColor: isDark ? scaffoldBg : Colors.white,
        foregroundColor: colorScheme.onSurface,
        shape: Border(
          bottom: BorderSide(color: borderColor, width: 1),
        ),
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
        ),
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: colorScheme.onSurface,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: borderColor, width: 1.0),
        ),
        margin: EdgeInsets.zero,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colorScheme.primary,
          side: BorderSide(color: borderColor),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        height: 68,
        backgroundColor: isDark ? cardColor : Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: isDark
            ? colorScheme.primary.withValues(alpha: 0.22)
            : mithIceBlue,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? colorScheme.primary : colorScheme.onSurfaceVariant,
            size: 22,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? colorScheme.primary : colorScheme.onSurfaceVariant,
          );
        }),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: borderColor),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.6),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 2,
        backgroundColor: colorScheme.primary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        selectedColor: isDark
            ? colorScheme.primary.withValues(alpha: 0.25)
            : mithIceBlue,
        side: BorderSide(color: borderColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFF1E293B) : mithInk,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: borderColor),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        showDragHandle: true,
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
    );
  }

  static const List<int> seedPalette = [
    0xFF2563EB, // MithOS Royal Blue (Default)
    0xFF1D4ED8, // Deep Cobalt Blue
    0xFF0284C7, // Crisp Sky Blue
    0xFF0EA5E9, // Cerulean Blue
    0xFF1E40AF, // Navy Blue
    0xFF0F766E, // Slate Teal
    0xFF4338CA, // Indigo Blue
    0xFF334155, // Slate Graphite
  ];
}

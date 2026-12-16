import 'package:flutter/material.dart';

class MithPointTheme {
  static ThemeData buildTheme({
    required ColorScheme colorScheme,
    bool amoledDark = false,
    double cardRadius = 22.0,
    bool compactDensity = false,
  }) {
    final isDark = colorScheme.brightness == Brightness.dark;
    final scaffoldBg = isDark
        ? (amoledDark ? Colors.black : colorScheme.surface)
        : const Color(0xFFF5F8FD);
    final cardColor = isDark
        ? (amoledDark ? const Color(0xFF0B0F17) : colorScheme.surfaceContainerLow)
        : Colors.white;

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      visualDensity:
          compactDensity ? VisualDensity.compact : VisualDensity.standard,
      scaffoldBackgroundColor: scaffoldBg,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: scaffoldBg,
        foregroundColor: colorScheme.onSurface,
        titleTextStyle: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: colorScheme.onSurface,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(
            color: isDark
                ? colorScheme.outlineVariant.withValues(alpha: amoledDark ? 0.3 : 0.2)
                : const Color(0xFFE3ECF8),
            width: 1,
          ),
        ),
        margin: EdgeInsets.zero,
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        height: 72,
        backgroundColor: isDark
            ? colorScheme.surfaceContainer
            : colorScheme.surfaceContainerLowest,
        indicatorColor: colorScheme.secondaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
    );
  }

  static const List<int> seedPalette = [
    0xFF0866FF, // MithPoint Dodger Blue (Default)
    0xFF1565C0, // Royal Blue
    0xFF0277BD, // Sky Blue
    0xFF00897B, // Ocean Teal
    0xFF283593, // Indigo
    0xFF2E7D32, // Forest
    0xFF6A1B9A, // Plum
    0xFFE65100, // Warm Amber
  ];
}

import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'onda_colors.dart';

abstract final class OndaTheme {
  static const List<FontFeature> tabularFeatures = [
    FontFeature.tabularFigures(),
  ];

  static ThemeData dark({bool useGoogleFonts = true}) {
    const c = OndaColors.dark;

    final colorScheme = const ColorScheme.dark().copyWith(
      primary: c.accent,
      onPrimary: const Color(0xFF471805),
      primaryContainer: c.accentContainer,
      onPrimaryContainer: c.onAccentContainer,
      secondary: c.live,
      onSecondary: const Color(0xFF043020),
      secondaryContainer: c.liveContainer,
      onSecondaryContainer: const Color(0xFFB7F6DA),
      tertiary: c.funTint,
      onTertiary: const Color(0xFF2D0A47),
      tertiaryContainer: c.funContainer,
      onTertiaryContainer: const Color(0xFFF3DBFF),
      error: c.destructive,
      onError: const Color(0xFF4A0A0A),
      surface: c.canvas,
      onSurface: c.inkPrimary,
      onSurfaceVariant: c.inkSecondary,
      surfaceContainerLowest: const Color(0xFF0B090E),
      surfaceContainerLow: c.surface,
      surfaceContainer: c.surfaceSubtle,
      surfaceContainerHigh: c.surfaceHighlight,
      surfaceContainerHighest: const Color(0xFF363040),
      outline: c.border,
      outlineVariant: c.border.withValues(alpha: 0.45),
    );

    final baseTextTheme = ThemeData.dark().textTheme;
    final bodyTheme = useGoogleFonts
        ? GoogleFonts.plusJakartaSansTextTheme(baseTextTheme)
        : baseTextTheme;

    TextStyle displayStyle(
      double size,
      FontWeight weight,
      double letterSpacing,
    ) {
      final style = TextStyle(
        fontSize: size,
        fontWeight: weight,
        letterSpacing: letterSpacing,
        color: c.inkPrimary,
        height: 1.08,
      );
      return useGoogleFonts
          ? GoogleFonts.bricolageGrotesque(textStyle: style)
          : style;
    }

    TextStyle bodyStyle(
      double size,
      FontWeight weight,
      Color color, {
      double? height,
      double? letterSpacing,
      bool tabular = false,
    }) {
      final style = TextStyle(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
        fontFeatures: tabular ? tabularFeatures : null,
      );
      return useGoogleFonts
          ? GoogleFonts.plusJakartaSans(textStyle: style)
          : style;
    }

    final textTheme = bodyTheme.copyWith(
      displaySmall: displayStyle(34, FontWeight.w700, -1.0),
      headlineMedium: displayStyle(28, FontWeight.w700, -0.8),
      headlineSmall: displayStyle(22, FontWeight.w700, -0.5),
      titleLarge: displayStyle(19, FontWeight.w700, -0.35),
      titleMedium: bodyStyle(15, FontWeight.w700, c.inkPrimary, height: 1.24),
      titleSmall: bodyStyle(13.5, FontWeight.w600, c.inkPrimary, height: 1.24),
      bodyLarge: bodyStyle(15, FontWeight.w500, c.inkPrimary, height: 1.4),
      bodyMedium: bodyStyle(13.5, FontWeight.w500, c.inkSecondary, height: 1.38),
      bodySmall: bodyStyle(12, FontWeight.w500, c.inkSecondary, height: 1.3),
      labelLarge:
          bodyStyle(13.5, FontWeight.w700, c.inkPrimary, letterSpacing: 0.05),
      labelMedium: bodyStyle(
        12,
        FontWeight.w600,
        c.inkSecondary,
        tabular: true,
      ),
      labelSmall: bodyStyle(
        11,
        FontWeight.w700,
        c.inkMuted,
        letterSpacing: 0.5,
        tabular: true,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: c.canvas,
      canvasColor: c.canvas,
      textTheme: textTheme,
      extensions: const [OndaColors.dark],
      // Material 3 Expressive Button Variants across the entire app
      filledButtonTheme: FilledButtonThemeData(
        variant: StyleVariant.material3Expressive,
        style: FilledButton.styleFrom(
          textStyle: textTheme.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        variant: StyleVariant.material3Expressive,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        variant: StyleVariant.material3Expressive,
      ),
      textButtonTheme: TextButtonThemeData(
        variant: StyleVariant.material3Expressive,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        variant: StyleVariant.material3Expressive,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        variant: StyleVariant.material3Expressive,
        backgroundColor: colorScheme.primaryContainer,
        foregroundColor: colorScheme.onPrimaryContainer,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colorScheme.primary,
        linearTrackColor: colorScheme.surfaceContainerHighest,
        circularTrackColor: colorScheme.surfaceContainerHighest,
        linearMinHeight: 6,
        trackGap: 4,
        stopIndicatorColor: colorScheme.primary,
        stopIndicatorRadius: 2.5,
        strokeCap: StrokeCap.round,
        borderRadius: BorderRadius.circular(999),
      ),
      loadingIndicatorTheme: LoadingIndicatorThemeData(
        color: colorScheme.primary,
        containerColor: colorScheme.primaryContainer,
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide.none,
        backgroundColor: colorScheme.surfaceContainer,
        selectedColor: colorScheme.primaryContainer,
        labelStyle: textTheme.labelMedium?.copyWith(color: c.inkSecondary),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(
          color: colorScheme.onPrimaryContainer,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      ),
      searchBarTheme: SearchBarThemeData(
        backgroundColor: WidgetStatePropertyAll(colorScheme.surfaceContainer),
        elevation: const WidgetStatePropertyAll(0),
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        hintStyle: WidgetStatePropertyAll(
          bodyStyle(15, FontWeight.w500, c.inkMuted),
        ),
        textStyle: WidgetStatePropertyAll(
          bodyStyle(15, FontWeight.w600, c.inkPrimary),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: colorScheme.primaryContainer,
          selectedForegroundColor: colorScheme.onPrimaryContainer,
          backgroundColor: colorScheme.surfaceContainer,
          foregroundColor: c.inkSecondary,
          side: BorderSide.none,
          textStyle: textTheme.labelMedium,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colorScheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colorScheme.primaryContainer,
        indicatorShape: const StadiumBorder(),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        height: 64,
        elevation: 0,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(
              color: colorScheme.onPrimaryContainer,
              size: 21,
            );
          }
          return IconThemeData(color: c.inkSecondary, size: 21);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return textTheme.labelSmall?.copyWith(
              color: c.inkPrimary,
              letterSpacing: 0.1,
              fontSize: 11,
            );
          }
          return textTheme.labelSmall?.copyWith(
            color: c.inkMuted,
            letterSpacing: 0.1,
            fontSize: 11,
          );
        }),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: c.canvas,
        foregroundColor: c.inkPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: c.canvas,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorScheme.surfaceContainerLow,
        modalBackgroundColor: colorScheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: c.border,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colorScheme.surfaceContainerHighest,
        contentTextStyle: bodyStyle(13.5, FontWeight.w600, c.inkPrimary),
        behavior: SnackBarBehavior.floating,
        shape: const StadiumBorder(),
      ),
      splashFactory: InkSparkle.splashFactory,
    );
  }
}

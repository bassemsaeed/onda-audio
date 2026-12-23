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

    final baseTextTheme = ThemeData.dark().textTheme;
    final bodyTheme = useGoogleFonts
        ? GoogleFonts.interTextTheme(baseTextTheme)
        : baseTextTheme;

    TextStyle displayStyle(double size, FontWeight weight, double letterSpacing) {
      final style = TextStyle(
        fontSize: size,
        fontWeight: weight,
        letterSpacing: letterSpacing,
        color: c.inkPrimary,
        height: 1.12,
      );
      return useGoogleFonts ? GoogleFonts.spaceGrotesk(textStyle: style) : style;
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
      return useGoogleFonts ? GoogleFonts.inter(textStyle: style) : style;
    }

    final textTheme = bodyTheme.copyWith(
      displaySmall: displayStyle(30, FontWeight.w700, -0.8),
      headlineMedium: displayStyle(24, FontWeight.w700, -0.6),
      headlineSmall: displayStyle(20, FontWeight.w600, -0.4),
      titleLarge: displayStyle(18, FontWeight.w600, -0.3),
      titleMedium: bodyStyle(15, FontWeight.w600, c.inkPrimary, height: 1.25),
      titleSmall: bodyStyle(13, FontWeight.w600, c.inkPrimary, height: 1.25),
      bodyLarge: bodyStyle(15, FontWeight.w400, c.inkPrimary, height: 1.4),
      bodyMedium: bodyStyle(14, FontWeight.w400, c.inkSecondary, height: 1.4),
      bodySmall: bodyStyle(12, FontWeight.w400, c.inkSecondary, height: 1.3),
      labelLarge: bodyStyle(13, FontWeight.w600, c.inkPrimary, letterSpacing: 0.1),
      labelMedium: bodyStyle(
        12,
        FontWeight.w500,
        c.inkSecondary,
        tabular: true,
      ),
      labelSmall: bodyStyle(
        11,
        FontWeight.w600,
        c.inkMuted,
        letterSpacing: 0.4,
        tabular: true,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: c.canvas,
      canvasColor: c.canvas,
      colorScheme: ColorScheme.dark(
        surface: c.surface,
        primary: c.accent,
        onPrimary: c.canvas,
        secondary: c.live,
        onSecondary: c.canvas,
        error: c.destructive,
        onError: c.inkPrimary,
        onSurface: c.inkPrimary,
        outline: c.border,
      ),
      textTheme: textTheme,
      extensions: const [OndaColors.dark],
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
        color: c.border,
        thickness: 1,
        space: 1,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface,
        modalBackgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.surfaceHighlight,
        contentTextStyle: bodyStyle(13, FontWeight.w500, c.inkPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: c.border),
        ),
      ),
      splashFactory: InkSparkle.splashFactory,
    );
  }
}

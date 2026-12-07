// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Every colour of the app. Widgets read them through `Theme.of(context)`.
abstract final class AppColors {
  static const Color cream = Color(0xFFFBF6EC);
  static const Color creamDeep = Color(0xFFF4EDDF);
  static const Color paper = Color(0xFFFFFFFF);
  static const Color sand = Color(0xFFE4DAC6);

  static const Color ink = Color(0xFF1F2933);
  static const Color inkSoft = Color(0xFF4F5B66);

  static const Color teal = Color(0xFF00695F);
  static const Color tealPale = Color(0xFFCDEBE6);
  static const Color coral = Color(0xFFFF7A66);
  static const Color coralPale = Color(0xFFFFDCD5);
  static const Color sun = Color(0xFFFFC93C);
  static const Color sunPale = Color(0xFFFFEDBB);
  static const Color deepBlue = Color(0xFF1E3A6E);

  static const Color red = Color(0xFFB3261E);
  static const Color redPale = Color(0xFFF9DEDC);

  static const Color transparent = Color(0x00000000);
}

/// Text sizes in logical pixels. The font is always the system font.
abstract final class AppTextSizes {
  static const double headline = 24;
  static const double title = 20;
  static const double subtitle = 17;
  static const double body = 16;
  static const double bodySmall = 14;
  static const double caption = 12;
}

/// Gaps and paddings.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 16;
  static const double l = 24;
  static const double xl = 32;
}

/// Corner radii.
abstract final class AppRadii {
  static const double s = 8;
  static const double m = 16;
  static const double l = 24;
}

/// The flat theme: solid fills, rounded corners, no shadows. Light only.
abstract final class AppTheme {
  static final ThemeData light = _build();

  static const double _flat = 0;
  static const WidgetStatePropertyAll<double> _flatButton =
      WidgetStatePropertyAll<double>(_flat);

  static const ColorScheme _colors = ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.teal,
    onPrimary: AppColors.paper,
    primaryContainer: AppColors.tealPale,
    onPrimaryContainer: AppColors.ink,
    secondary: AppColors.coral,
    onSecondary: AppColors.ink,
    secondaryContainer: AppColors.coralPale,
    onSecondaryContainer: AppColors.ink,
    tertiary: AppColors.sun,
    onTertiary: AppColors.ink,
    tertiaryContainer: AppColors.sunPale,
    onTertiaryContainer: AppColors.ink,
    error: AppColors.red,
    onError: AppColors.paper,
    errorContainer: AppColors.redPale,
    onErrorContainer: AppColors.ink,
    surface: AppColors.cream,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.inkSoft,
    surfaceContainerLowest: AppColors.paper,
    surfaceContainerLow: AppColors.paper,
    surfaceContainer: AppColors.creamDeep,
    surfaceContainerHigh: AppColors.creamDeep,
    surfaceContainerHighest: AppColors.creamDeep,
    outline: AppColors.inkSoft,
    outlineVariant: AppColors.sand,
    inverseSurface: AppColors.deepBlue,
    onInverseSurface: AppColors.paper,
    inversePrimary: AppColors.sun,
    shadow: AppColors.transparent,
    surfaceTint: AppColors.transparent,
  );

  static const TextTheme _text = TextTheme(
    headlineSmall: TextStyle(
      fontSize: AppTextSizes.headline,
      fontWeight: FontWeight.w700,
      color: AppColors.deepBlue,
    ),
    titleLarge: TextStyle(
      fontSize: AppTextSizes.title,
      fontWeight: FontWeight.w700,
      color: AppColors.deepBlue,
    ),
    titleMedium: TextStyle(
      fontSize: AppTextSizes.subtitle,
      fontWeight: FontWeight.w600,
      color: AppColors.ink,
    ),
    bodyLarge: TextStyle(fontSize: AppTextSizes.body, color: AppColors.ink),
    bodyMedium: TextStyle(
      fontSize: AppTextSizes.bodySmall,
      color: AppColors.ink,
    ),
    bodySmall: TextStyle(
      fontSize: AppTextSizes.caption,
      color: AppColors.inkSoft,
    ),
    labelLarge: TextStyle(
      fontSize: AppTextSizes.bodySmall,
      fontWeight: FontWeight.w600,
      color: AppColors.ink,
    ),
  );

  static const RoundedRectangleBorder _rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(AppRadii.m)),
  );

  static const ButtonStyle _button = ButtonStyle(
    elevation: _flatButton,
    shape: WidgetStatePropertyAll<OutlinedBorder>(_rounded),
    padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(
      EdgeInsets.symmetric(horizontal: AppSpacing.l, vertical: AppSpacing.m),
    ),
  );

  static ThemeData _build() {
    return ThemeData(
      colorScheme: _colors,
      textTheme: _text,
      scaffoldBackgroundColor: AppColors.cream,
      shadowColor: AppColors.transparent,
      // A plain ripple: the Material 3 default on Android is a sparkle shader.
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarThemeData(
        // Light bar: text buttons and tabs keep their default teal and ink.
        backgroundColor: AppColors.cream,
        foregroundColor: AppColors.deepBlue,
        elevation: _flat,
        scrolledUnderElevation: _flat,
        shadowColor: AppColors.transparent,
        surfaceTintColor: AppColors.transparent,
        titleTextStyle: _text.titleLarge,
      ),
      cardTheme: const CardThemeData(
        color: AppColors.paper,
        elevation: _flat,
        shadowColor: AppColors.transparent,
        surfaceTintColor: AppColors.transparent,
        margin: EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.s,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.m)),
          side: BorderSide(color: AppColors.sand),
        ),
      ),
      elevatedButtonTheme: const ElevatedButtonThemeData(style: _button),
      filledButtonTheme: const FilledButtonThemeData(style: _button),
      outlinedButtonTheme: const OutlinedButtonThemeData(style: _button),
      textButtonTheme: const TextButtonThemeData(style: _button),
      iconButtonTheme: const IconButtonThemeData(
        style: ButtonStyle(elevation: _flatButton),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.coral,
        foregroundColor: AppColors.ink,
        elevation: _flat,
        focusElevation: _flat,
        hoverElevation: _flat,
        highlightElevation: _flat,
        disabledElevation: _flat,
        shape: _rounded,
      ),
      chipTheme: const ChipThemeData(
        elevation: _flat,
        pressElevation: _flat,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.s)),
        ),
      ),
      dialogTheme: const DialogThemeData(
        elevation: _flat,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.l)),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        elevation: _flat,
        modalElevation: _flat,
      ),
      snackBarTheme: const SnackBarThemeData(elevation: _flat),
      popupMenuTheme: const PopupMenuThemeData(
        elevation: _flat,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.s)),
          side: BorderSide(color: AppColors.sand),
        ),
      ),
    );
  }
}

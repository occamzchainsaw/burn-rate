import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

/// The colours of the design that Material has no name for.
class BurnRateColors extends ThemeExtension<BurnRateColors> {
  const BurnRateColors({
    required this.accent,
    required this.onAccent,
    required this.mark,
    required this.bar,
    required this.track,
    required this.income,
    required this.key,
    required this.warning,
    required this.onWarning,
  });

  /// Main buttons and chosen chips
  final Color accent;
  final Color onAccent;

  /// Thin lines and coloured text, where [accent] would be hard to see
  final Color mark;

  /// The part of the income that is spent, on [track]
  final Color bar;
  final Color track;

  /// Amounts of income
  final Color income;

  /// Keys of the number pad
  final Color key;

  final Color warning;
  final Color onWarning;

  static BurnRateColors of(BuildContext context) =>
      Theme.of(context).extension<BurnRateColors>()!;

  @override
  BurnRateColors copyWith() => this;

  @override
  BurnRateColors lerp(BurnRateColors? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

/// Android's bars above and below the app
SystemUiOverlayStyle systemBars(BuildContext context, {Brightness? icons}) {
  final theme = Theme.of(context);
  final onSurface = theme.brightness == Brightness.light
      ? Brightness.dark
      : Brightness.light;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons ?? onSurface,
    systemNavigationBarColor: theme.colorScheme.surface,
    systemNavigationBarIconBrightness: onSurface,
    systemNavigationBarContrastEnforced: false,
  );
}

/// For columns of amounts: all digits have the same width.
const amountFeatures = [FontFeature.tabularFigures()];

const _fontFamily = 'Google Sans Flex';

const _lightColors = BurnRateColors(
  accent: Color(0xFFC8F169),
  onAccent: Color(0xFF161C05),
  mark: Color(0xFF55740F),
  bar: Color(0xFF8DB52C),
  track: Color(0xFFDCE1D0),
  income: Color(0xFF47660C),
  key: Color(0xFFE9EEDB),
  warning: Color(0xFFFDECC8),
  onWarning: Color(0xFF4A3100),
);

const _darkColors = BurnRateColors(
  accent: Color(0xFFC8F169),
  onAccent: Color(0xFF161C05),
  mark: Color(0xFFC8F169),
  bar: Color(0xFFC8F169),
  track: Color(0xFF2B2F3A),
  income: Color(0xFFC8F169),
  key: Color(0xFF1C1F27),
  warning: Color(0xFF3D2F0F),
  onWarning: Color(0xFFFFDF9E),
);

final lightTheme = _theme(
  _lightColors,
  const ColorScheme.light(
    primary: Color(0xFF55740F),
    onPrimary: Color(0xFFFFFFFF),
    secondary: Color(0xFF55740F),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFE9EEDB),
    onSecondaryContainer: Color(0xFF161A10),
    surface: Color(0xFFF7F8F4),
    onSurface: Color(0xFF161A10),
    onSurfaceVariant: Color(0xFF5B6150),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF7F8F4),
    surfaceContainer: Color(0xFFF7F8F4),
    surfaceContainerHigh: Color(0xFFF7F8F4),
    surfaceContainerHighest: Color(0xFFE9EEDB),
    outline: Color(0xFFAEB5A0),
    outlineVariant: Color(0xFFDCE1D0),
    inverseSurface: Color(0xFF161A10),
    onInverseSurface: Color(0xFFF7F8F4),
    inversePrimary: Color(0xFFC8F169),
  ),
);

final darkTheme = _theme(
  _darkColors,
  const ColorScheme.dark(
    primary: Color(0xFFC8F169),
    onPrimary: Color(0xFF161C05),
    secondary: Color(0xFFC8F169),
    onSecondary: Color(0xFF161C05),
    secondaryContainer: Color(0xFF2B2F3A),
    onSecondaryContainer: Color(0xFFF1F3F6),
    surface: Color(0xFF111318),
    onSurface: Color(0xFFF1F3F6),
    onSurfaceVariant: Color(0xFFA3A9B5),
    surfaceContainerLowest: Color(0xFF1C1F27),
    surfaceContainerLow: Color(0xFF111318),
    surfaceContainer: Color(0xFF1C1F27),
    surfaceContainerHigh: Color(0xFF1C1F27),
    surfaceContainerHighest: Color(0xFF2B2F3A),
    outline: Color(0xFF5B6272),
    outlineVariant: Color(0xFF2B2F3A),
    inverseSurface: Color(0xFFF1F3F6),
    onInverseSurface: Color(0xFF111318),
    inversePrimary: Color(0xFF55740F),
  ),
);

ThemeData _theme(BurnRateColors colors, ColorScheme scheme) {
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(12)),
  );
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: color, width: width),
        gapPadding: 0,
      );
  const buttonText = TextStyle(
    fontFamily: _fontFamily,
    fontSize: 17,
    fontWeight: FontWeight.w600,
  );

  return ThemeData(
    colorScheme: scheme,
    fontFamily: _fontFamily,
    scaffoldBackgroundColor: scheme.surface,
    // The same sizes on a computer as on the phone
    visualDensity: VisualDensity.standard,
    extensions: [colors],
    textTheme: const TextTheme(
      displayMedium: TextStyle(
        fontFamily: 'Google Sans Flex Display',
        fontSize: 46,
        height: 1.1,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.9,
        fontFeatures: amountFeatures,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        height: 1.3,
        fontWeight: FontWeight.w600,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        height: 1.3,
        letterSpacing: 0,
        fontWeight: FontWeight.w500,
      ),
      bodyLarge: TextStyle(fontSize: 16, height: 1.3, letterSpacing: 0),
      bodyMedium: TextStyle(fontSize: 16, height: 1.3, letterSpacing: 0),
      bodySmall: TextStyle(fontSize: 14, height: 1.3, letterSpacing: 0),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: colors.accent,
        foregroundColor: colors.onAccent,
        disabledBackgroundColor: colors.track,
        disabledForegroundColor: scheme.onSurfaceVariant,
        shape: shape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.mark,
        side: BorderSide(color: colors.mark),
        minimumSize: const Size.fromHeight(48),
        shape: shape,
        textStyle: buttonText.copyWith(fontSize: 16),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: colors.mark,
        shape: shape,
        textStyle: buttonText.copyWith(fontSize: 16),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: scheme.onSurface),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: border(scheme.outline),
      enabledBorder: border(scheme.outline),
      focusedBorder: border(colors.mark, 2),
    ),
    dialogTheme: DialogThemeData(
      titleTextStyle: TextStyle(
        fontFamily: _fontFamily,
        fontSize: 20,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: _fontFamily,
          fontSize: 16,
          color: scheme.onSurface,
        ),
      ),
    ),
  );
}

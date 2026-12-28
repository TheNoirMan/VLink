import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'vlink_theme.dart';

/// Exact color tokens from `stitch-screens/vlink_design_system.md`.
///
/// Primary (`#85CED1`) is always paired with `onPrimary` (`#0F2A2E`) for text
/// and icons — never white on aqua.
@immutable
class StitchColors {
  const StitchColors._();

  static const Color aquaSplash = Color(0xFF85CED1);
  static const Color deepTealInk = Color(0xFF0F2A2E);

  static const Color primary = Color(0xFF85CED1);
  static const Color onPrimary = Color(0xFF0F2A2E);
  static const Color primaryContainer = Color(0xFFD9F6FB);
  static const Color onPrimaryContainer = Color(0xFF0F2A2E);

  static const Color surface = Color(0xFFF6FAFA);
  static const Color onSurface = Color(0xFF0F2A2E);
  static const Color onSurfaceMuted = Color(0xFF314B4F);

  static const Color card = Color(0xFFFFFFFF);
  static const Color onCard = Color(0xFF0F2A2E);

  static const Color surfaceSubtle = Color(0xFFE8F3F3);
  static const Color onSurfaceSubtle = Color(0xFF1A3438);

  static const Color outline = Color(0xFFBEC8C8);
  static const Color outlineVariant = Color(0xFFDAE4E4);

  static const Color success = Color(0xFF1E7F4F);
  static const Color onSuccess = Color(0xFFFFFFFF);
  static const Color successContainer = Color(0xFFE6F4EC);
  static const Color onSuccessContainer = Color(0xFF002110);

  static const Color warning = Color(0xFFB7791F);
  static const Color onWarning = Color(0xFF0C2226);
  static const Color warningContainer = Color(0xFFFFEEDE);
  static const Color onWarningContainer = Color(0xFF472A00);

  static const Color danger = Color(0xFFC0392B);
  static const Color onDanger = Color(0xFFFFFFFF);
  static const Color dangerContainer = Color(0xFFFFEDEA);
  static const Color onDangerContainer = Color(0xFF690001);

  static const Color brandGreenLight = Color(0xFF22C55E);
  static const Color brandGreenDark = Color(0xFF0F4D2E);

  static const Color shadow = Color(0x0D0F2A2E);
}

/// Exact spacing tokens from `stitch-screens/vlink_design_system.md`.
class StitchSpacing {
  const StitchSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double pageMargin = 16;
}

/// Exact corner radius tokens from `stitch-screens/vlink_design_system.md`.
///
/// 12px (`md`) is used for cards, buttons, inputs, and standard chips.
/// `pill` is reserved for map filter chips and status badges.
class StitchRadii {
  const StitchRadii._();

  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 9999;
}

/// Component sizing constants derived from `vlink_design_system.md` & Stitch HTML.
class StitchSizes {
  const StitchSizes._();

  static const double minButtonHeight = 48;
  static const double primaryButtonHeight = 56;
  static const double inputHeight = 48;
  static const double iconButton = 48;
  static const double headerIconButton = 44;
  static const double chipHeight = 40;
  static const double navItemMinHeight = 48;
  static const double emptyIconBox = 80;
  static const double badgeIconBox = 36;
  static const double dotIndicator = 10;
  static const double locationDotOuter = 44;
  static const double locationDotInner = 20;
  static const double borderWidth = 1;
  static const double focusBorderWidth = 2;
}

/// Motion timing from `stitch-screens/vlink_design_system.md`.
class StitchDurations {
  const StitchDurations._();

  static const Duration stateChange = Duration(milliseconds: 100);
}

/// Dark-mode color tokens derived from the Stitch palette.
/// Primary (`#85CED1`) still pairs with `onPrimary` (`#0F2A2E`) — never white.
@immutable
class StitchDarkColors {
  const StitchDarkColors._();

  static const Color primary = Color(0xFF85CED1);
  static const Color onPrimary = Color(0xFF0F2A2E);
  static const Color primaryContainer = Color(0xFF174449);
  static const Color onPrimaryContainer = Color(0xFFD9F6FB);

  static const Color surface = Color(0xFF0B1A1D);
  static const Color onSurface = Color(0xFFE6F2F2);
  static const Color onSurfaceMuted = Color(0xFF9CB8BC);

  static const Color card = Color(0xFF112529);
  static const Color onCard = Color(0xFFE6F2F2);

  static const Color surfaceSubtle = Color(0xFF173136);
  static const Color onSurfaceSubtle = Color(0xFFD9ECEE);

  static const Color outline = Color(0xFF2B4B52);
  static const Color outlineVariant = Color(0xFF1E383D);

  static const Color danger = Color(0xFFE05A4D);
  static const Color onDanger = Color(0xFFFFFFFF);
  static const Color dangerContainer = Color(0xFF3D1714);
  static const Color onDangerContainer = Color(0xFFFFDAD6);
}

/// Smooth, blink-free 160ms fade+slide transition for all Stitch routes.
class _StitchPageTransitionsBuilder extends PageTransitionsBuilder {
  const _StitchPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.02, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// Material 3 light & dark themes built from `vlink_design_system.md`.
class VLinkStitchTheme {
  const VLinkStitchTheme._();

  static ThemeData? _cachedLight;
  static ThemeData? _cachedDark;

  static ThemeData light() {
    if (_cachedLight != null) return _cachedLight!;
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: StitchColors.primary,
      onPrimary: StitchColors.onPrimary,
      primaryContainer: StitchColors.primaryContainer,
      onPrimaryContainer: StitchColors.onPrimaryContainer,
      secondary: StitchColors.surfaceSubtle,
      onSecondary: StitchColors.onSurfaceSubtle,
      secondaryContainer: StitchColors.surfaceSubtle,
      onSecondaryContainer: StitchColors.onSurfaceSubtle,
      error: StitchColors.danger,
      onError: StitchColors.onDanger,
      errorContainer: StitchColors.dangerContainer,
      onErrorContainer: StitchColors.onDangerContainer,
      surface: StitchColors.surface,
      onSurface: StitchColors.onSurface,
      onSurfaceVariant: StitchColors.onSurfaceMuted,
      outline: StitchColors.outline,
      outlineVariant: StitchColors.outlineVariant,
      surfaceContainerLowest: StitchColors.card,
      surfaceContainerLow: StitchColors.surface,
      surfaceContainer: StitchColors.surfaceSubtle,
      surfaceContainerHigh: StitchColors.surfaceSubtle,
      surfaceContainerHighest: StitchColors.primaryContainer,
    );

    final baseText = GoogleFonts.instrumentSansTextTheme();
    final textTheme = baseText.copyWith(
      headlineLarge: GoogleFonts.instrumentSans(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        height: 34 / 28,
        letterSpacing: -0.4,
        color: StitchColors.onSurface,
      ),
      headlineMedium: GoogleFonts.instrumentSans(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        height: 28 / 22,
        letterSpacing: -0.2,
        color: StitchColors.onSurface,
      ),
      titleLarge: GoogleFonts.instrumentSans(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 26 / 20,
        letterSpacing: -0.1,
        color: StitchColors.onSurface,
      ),
      titleMedium: GoogleFonts.instrumentSans(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 24 / 18,
        letterSpacing: 0,
        color: StitchColors.onSurface,
      ),
      bodyLarge: GoogleFonts.instrumentSans(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        height: 24 / 16,
        letterSpacing: 0,
        color: StitchColors.onSurface,
      ),
      bodyMedium: GoogleFonts.instrumentSans(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 24 / 16,
        letterSpacing: 0,
        color: StitchColors.onSurfaceMuted,
      ),
      labelLarge: GoogleFonts.instrumentSans(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 20 / 16,
        letterSpacing: 0,
        color: StitchColors.onSurface,
      ),
      labelMedium: GoogleFonts.instrumentSans(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 18 / 14,
        letterSpacing: 0,
        color: StitchColors.onSurface,
      ),
      labelSmall: GoogleFonts.instrumentSans(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 16 / 12,
        letterSpacing: 0.2,
        color: StitchColors.onSurfaceMuted,
      ),
    );

    final compatColors = VLinkColors(
      brand: StitchColors.primary,
      brandInk: StitchColors.onPrimary,
      brandDeep: StitchColors.onSurface,
      brandDeeper: StitchColors.onSurfaceSubtle,
      brandTint: StitchColors.primaryContainer,
      success: StitchColors.success,
      warning: StitchColors.warning,
      error: StitchColors.danger,
    );

    _cachedLight = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: StitchColors.surface,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _StitchPageTransitionsBuilder(),
          TargetPlatform.iOS: _StitchPageTransitionsBuilder(),
          TargetPlatform.windows: _StitchPageTransitionsBuilder(),
          TargetPlatform.linux: _StitchPageTransitionsBuilder(),
          TargetPlatform.macOS: _StitchPageTransitionsBuilder(),
        },
      ),
      textTheme: textTheme,
      extensions: [compatColors],
      appBarTheme: AppBarTheme(
        backgroundColor: StitchColors.surface,
        foregroundColor: StitchColors.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: StitchColors.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(StitchRadii.md),
          side: const BorderSide(
            color: StitchColors.outlineVariant,
            width: StitchSizes.borderWidth,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: StitchColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: StitchSpacing.md,
          vertical: StitchSpacing.md,
        ),
        constraints: const BoxConstraints(minHeight: StitchSizes.inputHeight),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(StitchRadii.md),
          borderSide: const BorderSide(
            color: StitchColors.outline,
            width: StitchSizes.borderWidth,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(StitchRadii.md),
          borderSide: const BorderSide(
            color: StitchColors.outline,
            width: StitchSizes.borderWidth,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(StitchRadii.md),
          borderSide: const BorderSide(
            color: StitchColors.onSurface,
            width: StitchSizes.focusBorderWidth,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(StitchRadii.md),
          borderSide: const BorderSide(
            color: StitchColors.danger,
            width: StitchSizes.borderWidth,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: StitchColors.primary,
          foregroundColor: StitchColors.onPrimary,
          minimumSize: const Size(double.infinity, StitchSizes.primaryButtonHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(StitchRadii.md),
            side: const BorderSide(
              color: StitchColors.onPrimary,
              width: StitchSizes.borderWidth,
            ),
          ),
          elevation: 0,
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: StitchColors.card,
          foregroundColor: StitchColors.onCard,
          minimumSize: const Size(double.infinity, StitchSizes.minButtonHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(StitchRadii.md),
          ),
          side: const BorderSide(
            color: StitchColors.outline,
            width: StitchSizes.borderWidth,
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: StitchColors.onSurface,
          textStyle: textTheme.labelLarge,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: StitchColors.outlineVariant,
        thickness: StitchSizes.borderWidth,
        space: 1,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? StitchColors.onPrimary
              : StitchColors.onSurfaceMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? StitchColors.primary
              : StitchColors.surfaceSubtle,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? StitchColors.onPrimary
              : StitchColors.outline,
        ),
      ),
    );
    return _cachedLight!;
  }

  static ThemeData dark() {
    if (_cachedDark != null) return _cachedDark!;

    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: StitchDarkColors.primary,
      onPrimary: StitchDarkColors.onPrimary,
      primaryContainer: StitchDarkColors.primaryContainer,
      onPrimaryContainer: StitchDarkColors.onPrimaryContainer,
      secondary: StitchDarkColors.surfaceSubtle,
      onSecondary: StitchDarkColors.onSurfaceSubtle,
      secondaryContainer: StitchDarkColors.surfaceSubtle,
      onSecondaryContainer: StitchDarkColors.onSurfaceSubtle,
      error: StitchDarkColors.danger,
      onError: StitchDarkColors.onDanger,
      errorContainer: StitchDarkColors.dangerContainer,
      onErrorContainer: StitchDarkColors.onDangerContainer,
      surface: StitchDarkColors.surface,
      onSurface: StitchDarkColors.onSurface,
      onSurfaceVariant: StitchDarkColors.onSurfaceMuted,
      outline: StitchDarkColors.outline,
      outlineVariant: StitchDarkColors.outlineVariant,
      surfaceContainerLowest: StitchDarkColors.card,
      surfaceContainerLow: StitchDarkColors.surface,
      surfaceContainer: StitchDarkColors.surfaceSubtle,
      surfaceContainerHigh: StitchDarkColors.surfaceSubtle,
      surfaceContainerHighest: StitchDarkColors.primaryContainer,
    );

    final baseText = GoogleFonts.instrumentSansTextTheme(
      ThemeData.dark().textTheme,
    );
    final textTheme = baseText.copyWith(
      headlineLarge: GoogleFonts.instrumentSans(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        height: 34 / 28,
        letterSpacing: -0.4,
        color: StitchDarkColors.onSurface,
      ),
      headlineMedium: GoogleFonts.instrumentSans(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        height: 28 / 22,
        letterSpacing: -0.2,
        color: StitchDarkColors.onSurface,
      ),
      titleLarge: GoogleFonts.instrumentSans(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 26 / 20,
        letterSpacing: -0.1,
        color: StitchDarkColors.onSurface,
      ),
      titleMedium: GoogleFonts.instrumentSans(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 24 / 18,
        letterSpacing: 0,
        color: StitchDarkColors.onSurface,
      ),
      bodyLarge: GoogleFonts.instrumentSans(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        height: 24 / 16,
        letterSpacing: 0,
        color: StitchDarkColors.onSurface,
      ),
      bodyMedium: GoogleFonts.instrumentSans(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 24 / 16,
        letterSpacing: 0,
        color: StitchDarkColors.onSurfaceMuted,
      ),
      labelLarge: GoogleFonts.instrumentSans(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 20 / 16,
        letterSpacing: 0,
        color: StitchDarkColors.onSurface,
      ),
      labelMedium: GoogleFonts.instrumentSans(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 18 / 14,
        letterSpacing: 0,
        color: StitchDarkColors.onSurface,
      ),
      labelSmall: GoogleFonts.instrumentSans(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 16 / 12,
        letterSpacing: 0.2,
        color: StitchDarkColors.onSurfaceMuted,
      ),
    );

    final compatColors = VLinkColors(
      brand: StitchDarkColors.primary,
      brandInk: StitchDarkColors.onPrimary,
      brandDeep: StitchDarkColors.onSurface,
      brandDeeper: StitchDarkColors.onSurfaceSubtle,
      brandTint: StitchDarkColors.primaryContainer,
      success: StitchColors.success,
      warning: StitchColors.warning,
      error: StitchDarkColors.danger,
    );

    _cachedDark = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: StitchDarkColors.surface,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _StitchPageTransitionsBuilder(),
          TargetPlatform.iOS: _StitchPageTransitionsBuilder(),
          TargetPlatform.windows: _StitchPageTransitionsBuilder(),
          TargetPlatform.linux: _StitchPageTransitionsBuilder(),
          TargetPlatform.macOS: _StitchPageTransitionsBuilder(),
        },
      ),
      textTheme: textTheme,
      extensions: [compatColors],
      appBarTheme: AppBarTheme(
        backgroundColor: StitchDarkColors.surface,
        foregroundColor: StitchDarkColors.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: StitchDarkColors.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(StitchRadii.md),
          side: const BorderSide(
            color: StitchDarkColors.outlineVariant,
            width: StitchSizes.borderWidth,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: StitchDarkColors.surfaceSubtle,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: StitchSpacing.md,
          vertical: StitchSpacing.md,
        ),
        constraints: const BoxConstraints(minHeight: StitchSizes.inputHeight),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(StitchRadii.md),
          borderSide: const BorderSide(
            color: StitchDarkColors.outline,
            width: StitchSizes.borderWidth,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(StitchRadii.md),
          borderSide: const BorderSide(
            color: StitchDarkColors.outline,
            width: StitchSizes.borderWidth,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(StitchRadii.md),
          borderSide: const BorderSide(
            color: StitchDarkColors.primary,
            width: StitchSizes.focusBorderWidth,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(StitchRadii.md),
          borderSide: const BorderSide(
            color: StitchDarkColors.danger,
            width: StitchSizes.borderWidth,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: StitchDarkColors.primary,
          foregroundColor: StitchDarkColors.onPrimary,
          minimumSize: const Size(double.infinity, StitchSizes.primaryButtonHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(StitchRadii.md),
            side: const BorderSide(
              color: StitchDarkColors.primary,
              width: StitchSizes.borderWidth,
            ),
          ),
          elevation: 0,
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: StitchDarkColors.card,
          foregroundColor: StitchDarkColors.onCard,
          minimumSize: const Size(double.infinity, StitchSizes.minButtonHeight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(StitchRadii.md),
          ),
          side: const BorderSide(
            color: StitchDarkColors.outline,
            width: StitchSizes.borderWidth,
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: StitchDarkColors.onSurface,
          textStyle: textTheme.labelLarge,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: StitchDarkColors.outlineVariant,
        thickness: StitchSizes.borderWidth,
        space: 1,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? StitchDarkColors.onPrimary
              : StitchDarkColors.onSurfaceMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? StitchDarkColors.primary
              : StitchDarkColors.surfaceSubtle,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? StitchDarkColors.primary
              : StitchDarkColors.outline,
        ),
      ),
    );
    return _cachedDark!;
  }
}

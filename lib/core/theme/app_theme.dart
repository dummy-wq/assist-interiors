import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_sizes.dart';
import 'app_typography.dart';
export 'app_sizes.dart';

class AppTheme {
  static const SystemUiOverlayStyle darkOverlay = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarBrightness: Brightness.dark,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  );

  static const SystemUiOverlayStyle lightOverlay = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarBrightness: Brightness.light,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );

  // Dark Theme (Default brand experience matching assistinteriors.in)
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: AppTypography.fontFamily,
      scaffoldBackgroundColor: AppColors.darkBackground,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.brandPeach,
        onPrimary: AppColors.darkBackground,
        primaryContainer: AppColors.brandPeachDark,
        onPrimaryContainer: Colors.white,
        secondary: AppColors.brandOrange,
        onSecondary: Colors.white,
        surface: AppColors.darkCard,
        onSurface: AppColors.textLightPrimary,
        error: AppColors.error,
        onError: Colors.white,
      ),
      textTheme: AppTypography.textTheme(true),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.darkBackground,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: AppColors.textLightPrimary),
        titleTextStyle: AppTypography.displaySmall(true),
        systemOverlayStyle: darkOverlay,
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6.0),
          side: BorderSide(
            color: AppColors.darkBorder.withValues(alpha: 0.7),
            width: 0.8,
          ),
        ),
        margin: EdgeInsets.zero,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.brandPeach,
          foregroundColor: AppColors.darkBackground,
          elevation: 0,
          minimumSize: const Size(64, AppSizes.buttonHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: AppSizes.buttonPadding,
          shape: const RoundedRectangleBorder(
            borderRadius: AppSizes.borderRadiusMd,
          ),
          textStyle: AppTypography.labelLarge(true).copyWith(
            fontSize: AppSizes.buttonFontSize,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.25,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.brandPeach,
          foregroundColor: AppColors.darkBackground,
          elevation: 0,
          minimumSize: const Size(64, AppSizes.buttonHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: AppSizes.buttonPadding,
          shape: const RoundedRectangleBorder(
            borderRadius: AppSizes.borderRadiusMd,
          ),
          textStyle: AppTypography.labelLarge(true).copyWith(
            fontSize: AppSizes.buttonFontSize,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.25,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.brandPeach,
          side: BorderSide(
            color: AppColors.brandPeach.withValues(alpha: 0.8),
            width: 1.0,
          ),
          minimumSize: const Size(64, AppSizes.buttonHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: AppSizes.buttonPadding,
          shape: const RoundedRectangleBorder(
            borderRadius: AppSizes.borderRadiusMd,
          ),
          textStyle: AppTypography.labelLarge(true).copyWith(
            fontSize: AppSizes.buttonFontSize,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.brandPeach,
          minimumSize: const Size(52, AppSizes.compactButtonHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: const RoundedRectangleBorder(
            borderRadius: AppSizes.borderRadiusMd,
          ),
          textStyle: AppTypography.labelLarge(true).copyWith(
            fontSize: AppSizes.buttonFontSize,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.darkCardElevated,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 18,
        ),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 40,
          minHeight: 42,
        ),
        suffixIconConstraints: const BoxConstraints(
          minWidth: 38,
          minHeight: 42,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6.0),
          borderSide: BorderSide(
            color: AppColors.darkBorder.withValues(alpha: 0.7),
            width: 0.8,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6.0),
          borderSide: BorderSide(
            color: AppColors.darkBorder.withValues(alpha: 0.7),
            width: 0.8,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6.0),
          borderSide: const BorderSide(color: AppColors.brandPeach, width: 1.2),
        ),
        errorBorder: const OutlineInputBorder(
          borderRadius: AppSizes.borderRadiusMd,
          borderSide: BorderSide(color: AppColors.error, width: 1),
        ),
        focusedErrorBorder: const OutlineInputBorder(
          borderRadius: AppSizes.borderRadiusMd,
          borderSide: BorderSide(color: AppColors.error, width: 1.2),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: AppSizes.borderRadiusMd,
          borderSide: BorderSide(
            color: AppColors.darkBorder.withValues(alpha: 0.45),
            width: 0.8,
          ),
        ),
        hintStyle: AppTypography.bodyMedium(true).copyWith(
          color: AppColors.textLightMuted,
          fontSize: AppSizes.fontBase,
          fontWeight: FontWeight.w600,
        ),
        labelStyle: AppTypography.bodyMedium(true).copyWith(
          color: AppColors.textLightSecondary,
          fontSize: AppSizes.fontBase,
          fontWeight: FontWeight.w600,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.darkCardElevated,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.48),
        shape: const RoundedRectangleBorder(
          borderRadius: AppSizes.menuBorderRadius,
          side: BorderSide(color: AppColors.darkBorder, width: 1.0),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(
            AppColors.darkCardElevated,
          ),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shadowColor: WidgetStatePropertyAll(
            Colors.black.withValues(alpha: 0.48),
          ),
          elevation: const WidgetStatePropertyAll(8),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 5, horizontal: 5),
          ),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: AppSizes.menuBorderRadius,
              side: BorderSide(color: AppColors.darkBorder, width: 1.0),
            ),
          ),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(
            AppColors.darkCardElevated,
          ),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shadowColor: WidgetStatePropertyAll(
            Colors.black.withValues(alpha: 0.48),
          ),
          elevation: const WidgetStatePropertyAll(8),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 5, horizontal: 5),
          ),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: AppSizes.menuBorderRadius,
              side: BorderSide(color: AppColors.darkBorder, width: 1.0),
            ),
          ),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.darkCard,
        selectedItemColor: AppColors.brandPeach,
        unselectedItemColor: AppColors.textLightMuted,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      dividerTheme: DividerThemeData(
        color: AppColors.darkDivider.withValues(alpha: 0.6),
        thickness: 0.8,
        space: 1,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: const Color(0xFF1F2430),
          borderRadius: AppSizes.borderRadiusMd,
          border: Border.all(
            color: AppColors.darkBorder.withValues(alpha: 0.8),
            width: AppSizes.borderWidth,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        textStyle: AppTypography.bodySmall(true).copyWith(
          color: AppColors.textLightPrimary,
          fontSize: AppSizes.fontSm,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        waitDuration: const Duration(milliseconds: 400),
      ),
    );
  }

  // Light Theme
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: AppTypography.fontFamily,
      scaffoldBackgroundColor: AppColors.lightBackground,
      colorScheme: const ColorScheme.light(
        primary: AppColors.brandPeachDark,
        onPrimary: Colors.white,
        secondary: AppColors.brandOrange,
        onSecondary: Colors.white,
        surface: AppColors.lightCard,
        onSurface: AppColors.textDarkPrimary,
        error: AppColors.error,
        onError: Colors.white,
      ),
      textTheme: AppTypography.textTheme(false),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.lightBackground,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: AppColors.textDarkPrimary),
        titleTextStyle: AppTypography.displaySmall(false),
        systemOverlayStyle: lightOverlay,
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6.0),
          side: BorderSide(
            color: AppColors.lightBorder.withValues(alpha: 0.8),
            width: 0.8,
          ),
        ),
        margin: EdgeInsets.zero,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.brandPeachDark,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(64, AppSizes.buttonHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: AppSizes.buttonPadding,
          shape: const RoundedRectangleBorder(
            borderRadius: AppSizes.borderRadiusMd,
          ),
          textStyle: AppTypography.labelLarge(false).copyWith(
            fontSize: AppSizes.buttonFontSize,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.25,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.brandPeachDark,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(64, AppSizes.buttonHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: AppSizes.buttonPadding,
          shape: const RoundedRectangleBorder(
            borderRadius: AppSizes.borderRadiusMd,
          ),
          textStyle: AppTypography.labelLarge(false).copyWith(
            fontSize: AppSizes.buttonFontSize,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.25,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.brandPeachDark,
          side: const BorderSide(color: AppColors.brandPeachDark, width: 1.0),
          minimumSize: const Size(64, AppSizes.buttonHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: AppSizes.buttonPadding,
          shape: const RoundedRectangleBorder(
            borderRadius: AppSizes.borderRadiusMd,
          ),
          textStyle: AppTypography.labelLarge(false).copyWith(
            fontSize: AppSizes.buttonFontSize,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.brandPeachDark,
          minimumSize: const Size(52, AppSizes.compactButtonHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: const RoundedRectangleBorder(
            borderRadius: AppSizes.borderRadiusMd,
          ),
          textStyle: AppTypography.labelLarge(false).copyWith(
            fontSize: AppSizes.buttonFontSize,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 18,
        ),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 40,
          minHeight: 42,
        ),
        suffixIconConstraints: const BoxConstraints(
          minWidth: 38,
          minHeight: 42,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6.0),
          borderSide: BorderSide(
            color: AppColors.lightBorder.withValues(alpha: 0.8),
            width: 0.8,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6.0),
          borderSide: BorderSide(
            color: AppColors.lightBorder.withValues(alpha: 0.8),
            width: 0.8,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6.0),
          borderSide: const BorderSide(
            color: AppColors.brandPeachDark,
            width: 1.2,
          ),
        ),
        errorBorder: const OutlineInputBorder(
          borderRadius: AppSizes.borderRadiusMd,
          borderSide: BorderSide(color: AppColors.error, width: 1),
        ),
        focusedErrorBorder: const OutlineInputBorder(
          borderRadius: AppSizes.borderRadiusMd,
          borderSide: BorderSide(color: AppColors.error, width: 1.2),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: AppSizes.borderRadiusMd,
          borderSide: BorderSide(
            color: AppColors.lightBorder.withValues(alpha: 0.55),
            width: 0.8,
          ),
        ),
        hintStyle: AppTypography.bodyMedium(false).copyWith(
          color: AppColors.textDarkMuted,
          fontSize: AppSizes.fontBase,
          fontWeight: FontWeight.w600,
        ),
        labelStyle: AppTypography.bodyMedium(false).copyWith(
          color: AppColors.textDarkSecondary,
          fontSize: AppSizes.fontBase,
          fontWeight: FontWeight.w600,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.lightCard,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: 0.14),
        shape: const RoundedRectangleBorder(
          borderRadius: AppSizes.menuBorderRadius,
          side: BorderSide(color: AppColors.lightBorder, width: 1.0),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(AppColors.lightCard),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shadowColor: WidgetStatePropertyAll(
            Colors.black.withValues(alpha: 0.14),
          ),
          elevation: const WidgetStatePropertyAll(8),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 5, horizontal: 5),
          ),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: AppSizes.menuBorderRadius,
              side: BorderSide(color: AppColors.lightBorder, width: 1.0),
            ),
          ),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(AppColors.lightCard),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shadowColor: WidgetStatePropertyAll(
            Colors.black.withValues(alpha: 0.14),
          ),
          elevation: const WidgetStatePropertyAll(8),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 5, horizontal: 5),
          ),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: AppSizes.menuBorderRadius,
              side: BorderSide(color: AppColors.lightBorder, width: 1.0),
            ),
          ),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.lightCard,
        selectedItemColor: AppColors.brandPeachDark,
        unselectedItemColor: AppColors.textDarkMuted,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      dividerTheme: DividerThemeData(
        color: AppColors.lightDivider.withValues(alpha: 0.8),
        thickness: 0.8,
        space: 1,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: AppSizes.borderRadiusMd,
          border: Border.all(
            color: AppColors.lightBorder.withValues(alpha: 0.8),
            width: AppSizes.borderWidth,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        textStyle: AppTypography.bodySmall(false).copyWith(
          color: AppColors.textDarkPrimary,
          fontSize: AppSizes.fontSm,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        waitDuration: const Duration(milliseconds: 400),
      ),
    );
  }
}

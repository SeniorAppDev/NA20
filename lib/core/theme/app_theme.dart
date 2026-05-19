import 'package:flutter/material.dart';
import 'app_colors.dart';

enum AppThemeType {
  navy,
  dark;

  String get displayName {
    switch (this) {
      case AppThemeType.navy:
        return 'Navy (Default)';
      case AppThemeType.dark:
        return 'Dark';
    }
  }

  Color get gradientTop {
    switch (this) {
      case AppThemeType.navy:
        return AppColors.deepNavy;
      case AppThemeType.dark:
        return AppColors.darkGradientTop;
    }
  }

  Color get gradientBottom {
    switch (this) {
      case AppThemeType.navy:
        return AppColors.darkNavy;
      case AppThemeType.dark:
        return AppColors.darkGradientBottom;
    }
  }

  Color get surface {
    switch (this) {
      case AppThemeType.navy:
        return AppColors.navySurface;
      case AppThemeType.dark:
        return AppColors.darkSurface;
    }
  }

  Color get surfaceLight {
    switch (this) {
      case AppThemeType.navy:
        return AppColors.navySurfaceLight;
      case AppThemeType.dark:
        return AppColors.darkSurfaceLight;
    }
  }

  Color get divider {
    switch (this) {
      case AppThemeType.navy:
        return AppColors.navyDivider;
      case AppThemeType.dark:
        return AppColors.darkDivider;
    }
  }

  Color get chipBackground {
    switch (this) {
      case AppThemeType.navy:
        return AppColors.navyChipBackground;
      case AppThemeType.dark:
        return AppColors.darkChipBackground;
    }
  }

  LinearGradient get pageGradient {
    return LinearGradient(
      colors: [gradientTop, gradientBottom],
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
    );
  }
}

enum AppThemeModeType {
  manual,
  automatic;

  String get displayName {
    switch (this) {
      case AppThemeModeType.manual:
        return 'Manual';
      case AppThemeModeType.automatic:
        return 'Automatic';
    }
  }

  String get description {
    switch (this) {
      case AppThemeModeType.manual:
        return 'Choose your preferred theme';
      case AppThemeModeType.automatic:
        return 'Follows system appearance';
    }
  }
}

class AppTheme {
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: Colors.transparent,
      primaryColor: AppColors.primary,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.primary,
        secondary: AppColors.primaryDark,
        surface: AppColors.navySurface,
        error: AppColors.error,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        iconTheme: IconThemeData(color: AppColors.textPrimary),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.black,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textSecondary,
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.bold,
          color: AppColors.textPrimary,
        ),
        headlineMedium: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: AppColors.textPrimary,
        ),
        titleLarge: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: AppColors.textPrimary,
        ),
        bodyLarge: TextStyle(
          fontSize: 17,
          color: AppColors.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 15,
          color: AppColors.textPrimary,
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          color: AppColors.textSecondary,
        ),
        labelSmall: TextStyle(
          fontSize: 11,
          color: AppColors.textSecondary,
        ),
      ),
      dividerColor: AppColors.navyDivider,
      splashColor: AppColors.primary.withValues(alpha: 0.1),
      highlightColor: AppColors.primary.withValues(alpha: 0.05),
    );
  }
}

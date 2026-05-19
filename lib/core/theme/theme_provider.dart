import 'package:flutter/material.dart';
import 'app_theme.dart';

class ThemeProvider extends ChangeNotifier {
  AppThemeType _currentTheme = AppThemeType.navy;

  AppThemeType get currentTheme => _currentTheme;

  Color get gradientTop => _currentTheme.gradientTop;
  Color get gradientBottom => _currentTheme.gradientBottom;
  Color get surface => _currentTheme.surface;
  Color get surfaceLight => _currentTheme.surfaceLight;
  Color get divider => _currentTheme.divider;
  Color get chipBackground => _currentTheme.chipBackground;
  LinearGradient get pageGradient => _currentTheme.pageGradient;

  void setTheme(AppThemeType theme) {
    if (_currentTheme != theme) {
      _currentTheme = theme;
      notifyListeners();
    }
  }

  void loadTheme(String? themeName) {
    if (themeName == 'dark') {
      _currentTheme = AppThemeType.dark;
    } else {
      _currentTheme = AppThemeType.navy;
    }
    notifyListeners();
  }
}

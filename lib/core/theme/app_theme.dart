import 'package:flutter/material.dart';

class AppTheme {
  static const Color _background = Color(0xFF0F0F0F);
  static const Color _surface = Color(0xFF1A1A1A);
  static const Color _surfaceVariant = Color(0xFF242424);
  static const Color _border = Color(0xFF2E2E2E);
  static const Color _accent = Color(0xFF00C896);
  static const Color _accentDim = Color(0x2000C896);
  static const Color _textPrimary = Color(0xFFF1F1F1);
  static const Color _textSecondary = Color(0xFF888888);
  static const Color _userBubble = Color(0xFF1E2A24);
  static const Color _errorColor = Color(0xFFE05252);

  static ThemeData get dark => ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: _background,
        colorScheme: const ColorScheme.dark(
          surface: _surface,
          primary: _accent,
          error: _errorColor,
        ),
        fontFamily: 'monospace',
        appBarTheme: const AppBarTheme(
          backgroundColor: _background,
          elevation: 0,
          titleTextStyle: TextStyle(
            color: _textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.02,
          ),
          iconTheme: IconThemeData(color: _textSecondary),
        ),
        dividerColor: _border,
        extensions: const [AppColors()],
      );

  static const Color background = _background;
  static const Color surface = _surface;
  static const Color surfaceVariant = _surfaceVariant;
  static const Color border = _border;
  static const Color accent = _accent;
  static const Color accentDim = _accentDim;
  static const Color textPrimary = _textPrimary;
  static const Color textSecondary = _textSecondary;
  static const Color userBubble = _userBubble;
  static const Color errorColor = _errorColor;
}

class AppColors extends ThemeExtension<AppColors> {
  const AppColors();

  @override
  AppColors copyWith() => const AppColors();

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) =>
      const AppColors();
}

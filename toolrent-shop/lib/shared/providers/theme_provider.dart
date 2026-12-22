import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ThemeNotifier manages the application theme mode
/// (light, dark, or system preference)
class ThemeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    // _loadThemeMode() assigns state only after its await, so this
    // does not set state during build.
    _loadThemeMode();
    return ThemeMode.system;
  }

  static const String _themeKey = 'tr-theme';

  /// Load saved theme mode from local storage
  Future<void> _loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getString(_themeKey);

    if (savedTheme != null) {
      state = ThemeMode.values.firstWhere(
        (mode) => mode.name == savedTheme,
        orElse: () => ThemeMode.system,
      );
    }
  }

  /// Set theme mode and persist to storage
  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, mode.name);
  }

  /// Cycle through theme modes: Light → Dark → System
  Future<void> toggleTheme() async {
    final nextMode = switch (state) {
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
      ThemeMode.system => ThemeMode.light,
    };
    await setThemeMode(nextMode);
  }
}

/// Provider for theme mode management
final themeNotifierProvider = NotifierProvider<ThemeNotifier, ThemeMode>(
  ThemeNotifier.new,
);

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mind_bloom/constants/app_theme.dart';

class ThemeProvider extends ChangeNotifier {
  static const String _themeKey = 'theme_mode';
  static const String _colorPackKey = 'color_pack';
  static const String _unlockedPacksKey = 'unlocked_color_packs';

  ThemeMode _themeMode = ThemeMode.system;
  String _colorPack = 'default';
  final Set<String> _unlockedColorPacks = {'default'};

  ThemeMode get themeMode => _themeMode;
  String get colorPack => _colorPack;
  Set<String> get unlockedColorPacks => Set.unmodifiable(_unlockedColorPacks);

  ThemeData get lightTheme => AppTheme.lightThemeForPack(_colorPack);
  ThemeData get darkTheme => AppTheme.darkThemeForPack(_colorPack);

  bool get isDarkMode {
    if (_themeMode == ThemeMode.system) {
      return WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark;
    }
    return _themeMode == ThemeMode.dark;
  }

  ThemeProvider() {
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final themeIndex = prefs.getInt(_themeKey) ?? 0;
    _themeMode = ThemeMode.values[themeIndex];
    _colorPack = prefs.getString(_colorPackKey) ?? 'default';
    final unlocked = prefs.getStringList(_unlockedPacksKey);
    if (unlocked != null) {
      _unlockedColorPacks
        ..clear()
        ..addAll(unlocked);
    }
    if (!_unlockedColorPacks.contains('default')) {
      _unlockedColorPacks.add('default');
    }
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_themeKey, mode.index);
  }

  Future<void> unlockColorPack(String packId) async {
    _unlockedColorPacks.add(packId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        _unlockedPacksKey, _unlockedColorPacks.toList());
    notifyListeners();
  }

  Future<void> setColorPack(String packId) async {
    if (!_unlockedColorPacks.contains(packId)) {
      await unlockColorPack(packId);
    }
    _colorPack = packId;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_colorPackKey, packId);
    notifyListeners();
  }

  void toggleTheme() {
    if (_themeMode == ThemeMode.light) {
      setThemeMode(ThemeMode.dark);
    } else if (_themeMode == ThemeMode.dark) {
      setThemeMode(ThemeMode.system);
    } else {
      setThemeMode(ThemeMode.light);
    }
  }

  String get themeName {
    switch (_themeMode) {
      case ThemeMode.light:
        return 'Light';
      case ThemeMode.dark:
        return 'Dark';
      case ThemeMode.system:
        return 'System';
    }
  }
}

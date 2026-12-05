import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../core/services/locale_preferences.dart';

final class LocaleController extends ChangeNotifier {
  LocaleController({
    LocalePreferences? preferences,
  }) : _preferences = preferences ?? LocalePreferences();

  static const Locale defaultLocale = Locale('fa');

  final LocalePreferences _preferences;

  Locale _locale = defaultLocale;
  bool _isInitialized = false;
  bool _hasCompletedLanguageSelection = false;
  bool _isSaving = false;

  Locale get locale => _locale;

  bool get isInitialized => _isInitialized;

  bool get hasCompletedLanguageSelection =>
      _hasCompletedLanguageSelection;

  bool get isSaving => _isSaving;

  Future<void> initialize() async {
    if (_isInitialized) return;

    Locale? savedLocale;

    try {
      savedLocale = await _preferences.loadSavedLocale();
    } catch (error) {
      debugPrint('MobIDE: Could not load saved language: $error');
    }

    _locale = savedLocale ?? defaultLocale;
    _hasCompletedLanguageSelection = savedLocale != null;
    _isInitialized = true;

    notifyListeners();
  }

  Future<void> selectLocale(Locale locale) async {
    if (!_isInitialized) {
      throw StateError(
        'LocaleController must be initialized first.',
      );
    }

    if (_isSaving) return;

    _isSaving = true;
    notifyListeners();

    try {
      await _preferences.saveLocale(locale);

      _locale = locale;
      _hasCompletedLanguageSelection = true;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }
}

import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';

final class LocalePreferences {
  LocalePreferences({
    SharedPreferencesAsync? preferences,
  }) : _preferences = preferences ?? SharedPreferencesAsync();

  static const String _localeKey = 'preferred_locale';

  static const Set<String> _supportedLanguageCodes = {
    'fa',
    'en',
  };

  final SharedPreferencesAsync _preferences;

  Future<Locale?> loadSavedLocale() async {
    final String? languageCode = await _preferences.getString(
      _localeKey,
    );

    if (languageCode == null ||
        !_supportedLanguageCodes.contains(languageCode)) {
      return null;
    }

    return Locale(languageCode);
  }

  Future<void> saveLocale(Locale locale) async {
    final String languageCode = locale.languageCode;

    if (!_supportedLanguageCodes.contains(languageCode)) {
      throw ArgumentError.value(
        languageCode,
        'locale',
        'Unsupported language code.',
      );
    }

    await _preferences.setString(
      _localeKey,
      languageCode,
    );
  }
}

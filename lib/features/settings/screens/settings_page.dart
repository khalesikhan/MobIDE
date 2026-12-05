import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../../../app/locale_controller.dart';
import '../../../core/constants/app_colors.dart';
import '../../../l10n/generated/app_localizations.dart';

class SettingsPage extends StatefulWidget {
  final LocaleController controller;

  const SettingsPage({
    super.key,
    required this.controller,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late Locale _selectedLocale;

  @override
  void initState() {
    super.initState();
    _selectedLocale = widget.controller.locale;
  }

  Future<void> _saveChanges() async {
    final l10n = AppLocalizations.of(context)!;

    try {
      await widget.controller.selectLocale(_selectedLocale);

      if (!mounted) return;

      Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.languageSaveFailed),
        ),
      );
    }
  }

  Widget _languageOption({
    required String title,
    required String subtitle,
    required Locale locale,
  }) {
    final bool isSelected =
        _selectedLocale.languageCode == locale.languageCode;

    return InkWell(
      onTap: widget.controller.isSaving
          ? null
          : () {
              setState(() {
                _selectedLocale = locale;
              });
            },
      borderRadius: BorderRadius.circular(15),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.panel,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: isSelected
                ? AppColors.orange
                : Colors.white.withValues(alpha: 0.08),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_off,
              color: isSelected
                  ? AppColors.orange
                  : AppColors.muted,
              size: 23,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: Text(l10n.settingsTitle),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              l10n.languageSetting,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.selectLanguage,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 22),
            _languageOption(
              title: l10n.persianLanguage,
              subtitle: 'فارسی',
              locale: const Locale('fa'),
            ),
            const SizedBox(height: 13),
            _languageOption(
              title: l10n.englishLanguage,
              subtitle: 'English',
              locale: const Locale('en'),
            ),
            const SizedBox(height: 28),
            ListenableBuilder(
              listenable: widget.controller,
              builder: (context, child) {
                return SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: widget.controller.isSaving
                        ? null
                        : _saveChanges,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.orange,
                      foregroundColor: const Color(0xFF20232A),
                      disabledBackgroundColor:
                          AppColors.orange.withValues(alpha: 0.5),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    child: widget.controller.isSaving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF20232A),
                            ),
                          )
                        : Text(
                            l10n.saveChanges,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

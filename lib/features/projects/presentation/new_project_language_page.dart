import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/project_language.dart';

class NewProjectLanguagePage extends StatelessWidget {
  const NewProjectLanguagePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final languages = ProjectLanguageRegistry.languages;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.programmingLanguages),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: languages.length,
        separatorBuilder: (_, __) => const SizedBox(height: 9),
        itemBuilder: (context, index) {
          final language = languages[index];
          final enabled = language.isEnabled;

          return Opacity(
            opacity: enabled ? 1 : 0.42,
            child: Material(
              color: AppColors.panel,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: enabled
                    ? () => Navigator.of(context).pop(language.id)
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 15,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.orange.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Text(
                          _languageMark(language),
                          style: const TextStyle(
                            color: AppColors.orange,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              language.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '.${language.extension}',
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (enabled)
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 16,
                          color: AppColors.orange,
                        )
                      else
                        const Text(
                          l10n.comingSoon,
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  String _languageMark(ProjectLanguage language) {
    switch (language.id) {
      case 'dart':
        return 'D';
      case 'html':
        return 'HTML';
      case 'css':
        return 'CSS';
      case 'csharp':
        return 'C#';
      case 'kotlin':
        return 'Kt';
      case 'javascript':
        return 'JS';
      case 'python':
        return 'Py';
      case 'cpp':
        return 'C++';
      case 'swift':
        return 'Sw';
      case 'java':
        return 'J';
      default:
        return language.name.substring(0, 1);
    }
  }
}

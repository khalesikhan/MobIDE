import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/generated/app_localizations.dart';

enum DevelopmentPlatform {
  flutter,
  androidNative,
  reactNative,
  kotlinMultiplatform,
  ionic,
  dotNetMaui,
  python,
  swift,
  webDevelopment,
  cpp,
}

class PlatformSelectionPage extends StatefulWidget {
  const PlatformSelectionPage({super.key});

  @override
  State<PlatformSelectionPage> createState() =>
      _PlatformSelectionPageState();
}

class _PlatformSelectionPageState extends State<PlatformSelectionPage> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedCategory = 'all';
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _categoryLabel(AppLocalizations l10n, String category) {
    return switch (category) {
      'mobile' => l10n.platformCategoryMobile,
      'web' => l10n.platformCategoryWeb,
      'cross' => l10n.platformCategoryCrossPlatform,
      'systems' => l10n.platformCategorySystems,
      _ => l10n.platformCategoryAll,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isPersian =
        Localizations.localeOf(context).languageCode == 'fa';

    final options = <_PlatformOption>[
      _PlatformOption(DevelopmentPlatform.flutter, l10n.platformFlutter,
          'cross', Icons.code_rounded, true),
      _PlatformOption(DevelopmentPlatform.androidNative,
          l10n.platformAndroidNative, 'mobile', Icons.android_rounded, false),
      _PlatformOption(DevelopmentPlatform.reactNative,
          l10n.platformReactNative, 'cross', Icons.widgets_rounded, false),
      _PlatformOption(DevelopmentPlatform.kotlinMultiplatform,
          l10n.platformKotlinMultiplatform, 'cross',
          Icons.devices_rounded, false),
      _PlatformOption(DevelopmentPlatform.ionic, l10n.platformIonic,
          'cross', Icons.web_rounded, false),
      _PlatformOption(DevelopmentPlatform.dotNetMaui, l10n.platformDotNetMaui,
          'cross', Icons.desktop_windows_rounded, false),
      _PlatformOption(DevelopmentPlatform.python, l10n.platformPython,
          'systems', Icons.terminal_rounded, false),
      _PlatformOption(DevelopmentPlatform.swift, l10n.platformSwift,
          'mobile', Icons.phone_iphone_rounded, false),
      _PlatformOption(DevelopmentPlatform.webDevelopment,
          l10n.platformWebDevelopment, 'web', Icons.language_rounded, false),
      _PlatformOption(DevelopmentPlatform.cpp, l10n.platformCpp,
          'systems', Icons.memory_rounded, false),
    ];

    final categories = <String>['all', 'mobile', 'web', 'cross', 'systems'];
    final normalizedQuery = _query.trim().toLowerCase();
    final filtered = options.where((option) {
      final matchesCategory = _selectedCategory == 'all' ||
          option.category == _selectedCategory;
      final matchesQuery =
          normalizedQuery.isEmpty ||
          option.title.toLowerCase().contains(normalizedQuery);
      return matchesCategory && matchesQuery;
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(l10n.platformSelectionTitle),
      ),
      body: SafeArea(
        child: Directionality(
          textDirection: isPersian ? TextDirection.rtl : TextDirection.ltr,
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
            children: [
              Text(
                l10n.platformSelectionDescription,
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: l10n.platformSearchHint,
                  hintStyle: const TextStyle(color: AppColors.muted),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppColors.muted,
                  ),
                  filled: true,
                  fillColor: AppColors.panel,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: categories.map((category) {
                    final selected = _selectedCategory == category;
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(_categoryLabel(l10n, category)),
                        selected: selected,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = category),
                        selectedColor: AppColors.orange,
                        backgroundColor: AppColors.panel,
                        labelStyle: TextStyle(
                          color: selected
                              ? const Color(0xFF20232A)
                              : Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                        side: BorderSide.none,
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 560 ? 3 : 2;
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filtered.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      mainAxisExtent: 142,
                    ),
                    itemBuilder: (context, index) {
                      final option = filtered[index];
                      final enabled = option.available;
                      return Opacity(
                        opacity: enabled ? 1 : 0.48,
                        child: Material(
                          color: AppColors.panel,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: enabled
                                ? () => Navigator.of(context)
                                    .pop(option.platform)
                                : null,
                            child: Container(
                              padding: const EdgeInsets.all(13),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: enabled
                                      ? AppColors.orange
                                      : Colors.white.withValues(alpha: 0.06),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    option.icon,
                                    color: enabled
                                        ? AppColors.orange
                                        : AppColors.muted,
                                    size: 29,
                                  ),
                                  const Spacer(),
                                  Text(
                                    option.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    enabled
                                        ? l10n.platformAvailable
                                        : l10n.comingSoon,
                                    style: TextStyle(
                                      color: enabled
                                          ? AppColors.orange
                                          : AppColors.muted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
              if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Center(
                    child: Text(
                      l10n.platformNoResults,
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlatformOption {
  const _PlatformOption(
    this.platform,
    this.title,
    this.category,
    this.icon,
    this.available,
  );

  final DevelopmentPlatform platform;
  final String title;
  final String category;
  final IconData icon;
  final bool available;
}

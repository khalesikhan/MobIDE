import 'package:material_ui/material_ui.dart';

import '../core/constants/app_colors.dart';

abstract final class AppTheme {
  static ThemeData get dark {
    return ThemeData(
      brightness: Brightness.dark,
      fontFamily: 'Vazirmatn',
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.orange,
        surface: AppColors.panel,
      ),
      useMaterial3: true,
    );
  }
}

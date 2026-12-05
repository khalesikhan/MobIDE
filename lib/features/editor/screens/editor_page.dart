import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

class EditorPage extends StatelessWidget {
  const EditorPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: const Text(
          'محیط برنامه‌نویسی',
          textDirection: TextDirection.rtl,
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(25),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.code_rounded,
                color: AppColors.orange,
                size: 65,
              ),
              const SizedBox(height: 20),
              const Text(
                'ویرایشگر MobIDE',
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'هسته ویرایشگر کد در مرحله بعد ساخته می‌شود.',
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  color: AppColors.muted,
                  height: 1.8,
                ),
              ),
              const SizedBox(height: 25),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back),
                label: const Text('بازگشت به صفحه اصلی'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

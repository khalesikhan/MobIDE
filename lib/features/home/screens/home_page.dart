import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../shared/widgets/language_card.dart';
import '../../editor/screens/editor_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        title: Row(
          children: [
            Image.asset(
              'assets/images/mobide_logo.png',
              width: 34,
              height: 34,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 10),
            const Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Mob',
                    style: TextStyle(color: Colors.white),
                  ),
                  TextSpan(
                    text: 'IDE',
                    style: TextStyle(color: AppColors.orange),
                  ),
                ],
              ),
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.06),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: AppColors.orange.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: const Icon(
                          Icons.terminal_rounded,
                          color: AppColors.orange,
                          size: 29,
                        ),
                      ),
                      const Spacer(),
                      const Text(
                        'محیط برنامه‌نویسی',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'پروژه بساز، کدنویسی کن و فایل‌هایت را مدیریت کن.',
                    textAlign: TextAlign.right,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 14,
                      height: 1.8,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const EditorPage(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.arrow_back_rounded),
                      label: const Text(
                        'ورود به محیط \u2066IDE\u2069',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.orange,
                        foregroundColor: const Color(0xFF20232A),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'ساخت پروژه در مرحله بعد فعال می‌شود.',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.add, color: AppColors.orange),
                  label: const Text(
                    'پروژه جدید',
                    style: TextStyle(color: AppColors.orange),
                  ),
                ),
                const Text(
                  'پروژه‌های اخیر',
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(17),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.folder_open_rounded,
                    size: 43,
                    color: AppColors.muted,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'هنوز پروژه‌ای ندارید',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'اولین پروژه را در \u2066MobIDE\u2069 ایجاد کنید.',
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            const Text(
              'زبان‌های برنامه‌نویسی',
              textAlign: TextAlign.right,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 14),
            const Row(
              children: [
                Expanded(
                  child: LanguageCard(
                    name: 'Python',
                    extension: '.py',
                    icon: Icons.code,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: LanguageCard(
                    name: 'Dart',
                    extension: '.dart',
                    icon: Icons.flutter_dash,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Row(
              children: [
                Expanded(
                  child: LanguageCard(
                    name: 'C#',
                    extension: '.cs',
                    icon: Icons.tag,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: LanguageCard(
                    name: 'Swift',
                    extension: '.swift',
                    icon: Icons.bolt,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

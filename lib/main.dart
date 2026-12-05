import 'package:flutter/material.dart';

const Color bg = Color(0xFF111A27);
const Color panel = Color(0xFF263445);
const Color orange = Color(0xFFFF7547);
const Color muted = Color(0xFF9BA9B9);

void main() {
  runApp(const MobIDE());
}

class MobIDE extends StatelessWidget {
  const MobIDE({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'MobIDE',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(
          primary: orange,
          surface: panel,
        ),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: bg,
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
                    style: TextStyle(color: orange),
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
                color: panel,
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
                          color: orange.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: const Icon(
                          Icons.terminal_rounded,
                          color: orange,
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
                      color: muted,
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
                        backgroundColor: orange,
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
                  icon: const Icon(Icons.add, color: orange),
                  label: const Text(
                    'پروژه جدید',
                    style: TextStyle(color: orange),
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
                color: panel,
                borderRadius: BorderRadius.circular(17),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.folder_open_rounded,
                    size: 43,
                    color: muted,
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
                      color: muted,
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

class LanguageCard extends StatelessWidget {
  final String name;
  final String extension;
  final IconData icon;

  const LanguageCard({
    super.key,
    required this.name,
    required this.extension,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 15,
      ),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: orange, size: 25),
          const Spacer(),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                name,
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                extension,
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  color: muted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class EditorPage extends StatelessWidget {
  const EditorPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: bg,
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
                color: orange,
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
                style: TextStyle(color: muted, height: 1.8),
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

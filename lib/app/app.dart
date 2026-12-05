import 'package:flutter/material.dart';

import '../features/home/screens/home_page.dart';
import 'app_theme.dart';

class MobIDEApp extends StatelessWidget {
  const MobIDEApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'MobIDE',
      theme: AppTheme.dark,
      home: const HomePage(),
    );
  }
}

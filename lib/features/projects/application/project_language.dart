class ProjectLanguage {
  const ProjectLanguage({
    required this.id,
    required this.name,
    required this.extension,
    required this.initialFileName,
    required this.initialContent,
    required this.isEnabled,
  });

  final String id;
  final String name;
  final String extension;
  final String initialFileName;
  final String initialContent;
  final bool isEnabled;
}

class ProjectLanguageRegistry {
  ProjectLanguageRegistry._();

  static const dart = ProjectLanguage(
    id: 'dart',
    name: 'Dart',
    extension: 'dart',
    initialFileName: 'main.dart',
    initialContent: "void main() {\n  print('Hello, MobIDE!');\n}\n",
    isEnabled: true,
  );

  static const languages = <ProjectLanguage>[
    dart,
    ProjectLanguage(
      id: 'html',
      name: 'HTML',
      extension: 'html',
      initialFileName: 'index.html',
      initialContent: '',
      isEnabled: false,
    ),
    ProjectLanguage(
      id: 'css',
      name: 'CSS',
      extension: 'css',
      initialFileName: 'style.css',
      initialContent: '',
      isEnabled: false,
    ),
    ProjectLanguage(
      id: 'csharp',
      name: 'C#',
      extension: 'cs',
      initialFileName: 'Program.cs',
      initialContent: '',
      isEnabled: false,
    ),
    ProjectLanguage(
      id: 'kotlin',
      name: 'Kotlin',
      extension: 'kt',
      initialFileName: 'Main.kt',
      initialContent: '',
      isEnabled: false,
    ),
    ProjectLanguage(
      id: 'javascript',
      name: 'JavaScript',
      extension: 'js',
      initialFileName: 'main.js',
      initialContent: '',
      isEnabled: false,
    ),
    ProjectLanguage(
      id: 'python',
      name: 'Python',
      extension: 'py',
      initialFileName: 'main.py',
      initialContent: '',
      isEnabled: false,
    ),
    ProjectLanguage(
      id: 'cpp',
      name: 'C++',
      extension: 'cpp',
      initialFileName: 'main.cpp',
      initialContent: '',
      isEnabled: false,
    ),
    ProjectLanguage(
      id: 'swift',
      name: 'Swift',
      extension: 'swift',
      initialFileName: 'main.swift',
      initialContent: '',
      isEnabled: false,
    ),
    ProjectLanguage(
      id: 'java',
      name: 'Java',
      extension: 'java',
      initialFileName: 'Main.java',
      initialContent: '',
      isEnabled: false,
    ),
  ];

  static ProjectLanguage? find(String id) {
    for (final language in languages) {
      if (language.id == id) return language;
    }
    return null;
  }
}

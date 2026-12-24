class ProjectFileSupport {
  ProjectFileSupport._();

  static const Set<String> supportedExtensions = {
    'dart', 'py', 'cs', 'swift', 'html', 'htm', 'css', 'js',
    'ts', 'tsx', 'jsx', 'json', 'jsonc', 'yaml', 'yml', 'xml',
    'sql', 'sh', 'bash', 'zsh', 'md', 'txt', 'csv', 'toml',
    'ini', 'cfg', 'conf', 'properties', 'gradle', 'kts',
    'kt', 'java', 'groovy', 'plist', 'pbxproj', 'xcconfig',
    'entitlements', 'storyboard', 'xcscheme', 'strings',
    'h', 'hpp', 'c', 'cc', 'cpp', 'm', 'mm', 'cmake',
    'make', 'html', 'css', 'scss', 'sass', 'less',
    'svg', 'graphql', 'gql', 'lock', 'gitignore',
  };

  static const Set<String> supportedExtensionlessFiles = {
    'dockerfile',
    'makefile',
    'podfile',
    'gemfile',
    'gradlew',
    'license',
    'notice',
    'readme',
    'changelog',
    'procfile',
    'justfile',
  };

  static const Set<String> supportedDotFiles = {
    '.gitignore',
    '.gitattributes',
    '.gitmodules',
    '.editorconfig',
    '.metadata',
    '.flutter-plugins',
    '.flutter-plugins-dependencies',
    '.watchmanconfig',
    '.ruby-version',
    '.swift-version',
  };

  static bool isEditable(String path) {
    final fileName = path.split('/').last;
    if (fileName.isEmpty) return false;

    final lowerName = fileName.toLowerCase();

    if (supportedDotFiles.contains(lowerName)) return true;

    if (supportedExtensionlessFiles.contains(lowerName)) return true;

    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex <= 0 || dotIndex == fileName.length - 1) {
      return false;
    }

    final extension = fileName.substring(dotIndex + 1).toLowerCase();
    return supportedExtensions.contains(extension);
  }
}

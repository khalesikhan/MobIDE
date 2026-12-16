class ProjectFileSupport {
  ProjectFileSupport._();

  static const Set<String> supportedExtensions = {
    'dart',
    'py',
    'cs',
    'swift',
    'html',
    'htm',
    'css',
    'js',
    'txt',
    'md',
    'json',
    'yaml',
    'yml',
    'xml',
    'sql',
    'sh',
  };

  static bool isEditable(String path) {
    final fileName = path.split('/').last;
    final dotIndex = fileName.lastIndexOf('.');

    if (dotIndex <= 0 || dotIndex == fileName.length - 1) {
      return false;
    }

    final extension = fileName.substring(dotIndex + 1).toLowerCase();
    return supportedExtensions.contains(extension);
  }
}

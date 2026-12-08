extension StringExtensions on String {
  String get trimmedOrEmpty => trim().isEmpty ? '' : trim();
}

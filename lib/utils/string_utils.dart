// Utility functions for string manipulation.

/// Formats a metric or field name to be user-friendly.
/// Removes trailing parentheticals (e.g. `(seconds)`, `(slider)`) and
/// converts snake_case or kebab-case to Title Case.
String formatMetricName(String name) {
  // Remove parentheticals and anything inside them
  String cleaned = name.replaceAll(RegExp(r'\s*\(.*?\)\s*'), '').trim();
  
  // Replace underscores and hyphens with spaces
  cleaned = cleaned.replaceAll(RegExp(r'[_|-]+'), ' ');
  
  // Convert to Title Case
  if (cleaned.isEmpty) return '';
  return cleaned.split(RegExp(r'\s+')).map((word) {
    if (word.isEmpty) return '';
    return word[0].toUpperCase() + word.substring(1).toLowerCase();
  }).join(' ');
}

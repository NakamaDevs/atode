import 'dart:convert';

/// The JSON text of the attribute filter: [path] split at each `.` into
/// nested keys, with [value] at the end (GH97-AC19, GH99-AC14). A [value] that is
/// valid JSON but not an object or a list is that value, so `1200` is a
/// number and `"1200"` is a string. Any other value is a string. An empty
/// [path] gives null.
///
/// Throws [FormatException] when a key of [path] is empty.
String? attributesJson(String path, String value) {
  final trimmed = path.trim();
  if (trimmed.isEmpty) return null;
  final keys = trimmed.split('.');
  if (keys.any((key) => key.trim().isEmpty)) {
    throw FormatException('The attribute path "$trimmed" has an empty key.');
  }
  Object? leaf = value;
  try {
    final decoded = jsonDecode(value.trim());
    if (decoded is! Map && decoded is! List) leaf = decoded;
  } on FormatException {
    // A plain string.
  }
  for (final key in keys.reversed) {
    leaf = {key.trim(): leaf};
  }
  return jsonEncode(leaf);
}

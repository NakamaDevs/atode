import 'dart:convert';

/// The rules of the `customAttributes` field of a link (GH-41).
///
/// It is a JSON object. Each top-level key is a namespace: the name of
/// one source or one feature, such as `goodlinks`. The value of each
/// namespace is a JSON object.

/// The most bytes of the canonical UTF-8 encoding (GH41-AC2).
const maxCustomAttributesBytes = 65536;

/// The most namespaces on one link (GH41-AC2).
const maxCustomAttributesNamespaces = 32;

/// The deepest nesting, with the top object at depth 1 (GH41-AC2).
const maxCustomAttributesDepth = 16;

/// The form of a namespace name.
final customAttributesNamespace = RegExp(r'^[a-z][a-z0-9_-]{0,63}$');

/// The largest integer that every client keeps exactly: a JavaScript
/// number has 53 bits.
const _maxSafeInt = 9007199254740991;

/// Checks [value] and returns a deep, unmodifiable copy in canonical key
/// order.
///
/// Throws [ArgumentError] when [value] breaks a rule of GH41-AC2.
Map<String, Object?> checkCustomAttributes(Map<Object?, Object?> value) {
  if (value.length > maxCustomAttributesNamespaces) {
    throw ArgumentError.value(
      value.length,
      'customAttributes',
      'has more than $maxCustomAttributesNamespaces namespaces',
    );
  }
  for (final entry in value.entries) {
    final name = entry.key;
    if (name is! String || !customAttributesNamespace.hasMatch(name)) {
      throw ArgumentError.value(
        name,
        'customAttributes',
        'has a namespace name that is not valid',
      );
    }
    if (entry.value is! Map) {
      throw ArgumentError.value(
        name,
        'customAttributes',
        'has a namespace whose value is not an object',
      );
    }
  }
  final copy = _copy(value, 1) as Map<String, Object?>;
  final bytes = utf8.encode(_encode(copy)).length;
  if (bytes > maxCustomAttributesBytes) {
    throw ArgumentError.value(
      bytes,
      'customAttributes',
      'is more than $maxCustomAttributesBytes bytes',
    );
  }
  return copy;
}

/// The canonical JSON text of [value]: keys sorted by code unit at every
/// level, no spaces, and an integral double written as an integer.
///
/// Throws [ArgumentError] when [value] breaks a rule of GH41-AC2.
String encodeCustomAttributes(Map<Object?, Object?> value) =>
    _encode(checkCustomAttributes(value));

/// Reads JSON text, canonical or not (Postgres writes `jsonb` with
/// spaces and in its own key order), and checks it.
///
/// Throws [FormatException] when [text] is not JSON or breaks a rule.
Map<String, Object?> decodeCustomAttributes(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw const FormatException('customAttributes is not JSON.');
  }
  if (json is! Map) {
    throw const FormatException('customAttributes is not a JSON object.');
  }
  try {
    return checkCustomAttributes(json);
  } on ArgumentError catch (error) {
    throw FormatException('customAttributes ${error.message}.');
  }
}

/// A fixed order of two attribute maps: the shorter canonical text first,
/// then by code unit. The merge uses it on equal clocks (GH41-AC6), so an
/// empty map never wins over a full one.
int compareCustomAttributes(Map<String, Object?> a, Map<String, Object?> b) {
  final left = _sortedText(a);
  final right = _sortedText(b);
  if (left.length != right.length) return left.length - right.length;
  return left.compareTo(right);
}

/// Whether two attribute maps have the same content.
///
/// It sorts the keys of both first, so the key order does not matter. It
/// does not check the namespace rules, so it also compares the values of
/// one namespace. Throws [ArgumentError] for a value that is not JSON.
bool sameCustomAttributes(Map<String, Object?> a, Map<String, Object?> b) =>
    identical(a, b) || _sortedText(a) == _sortedText(b);

String _sortedText(Map<String, Object?> value) => jsonEncode(_copy(value, 1));

/// The canonical text of a map that [checkCustomAttributes] returned.
String canonicalCustomAttributes(Map<String, Object?> checked) =>
    _encode(checked);

Object? _copy(Object? value, int depth) {
  switch (value) {
    case null || bool():
      return value;
    case int():
      if (value.abs() > _maxSafeInt) {
        throw ArgumentError.value(
          value,
          'customAttributes',
          'has an integer outside the 53-bit range',
        );
      }
      return value;
    case double():
      if (!value.isFinite) {
        throw ArgumentError.value(
          value,
          'customAttributes',
          'has a number that is not finite',
        );
      }
      // A web client cannot tell 1.0 from 1, so both write 1.
      if (value == value.truncateToDouble() && value.abs() <= _maxSafeInt) {
        return value.toInt();
      }
      return value;
    case String():
      _checkText(value);
      return value;
    case List():
      _checkDepth(depth);
      return List<Object?>.unmodifiable([
        for (final item in value) _copy(item, depth + 1),
      ]);
    case Map():
      _checkDepth(depth);
      final keys = <String>[];
      for (final key in value.keys) {
        if (key is! String) {
          throw ArgumentError.value(
            key,
            'customAttributes',
            'has a key that is not a string',
          );
        }
        _checkText(key);
        keys.add(key);
      }
      keys.sort();
      return Map<String, Object?>.unmodifiable({
        for (final key in keys) key: _copy(value[key], depth + 1),
      });
    default:
      throw ArgumentError.value(
        value.runtimeType,
        'customAttributes',
        'has a value that is not JSON',
      );
  }
}

void _checkDepth(int depth) {
  if (depth > maxCustomAttributesDepth) {
    throw ArgumentError.value(
      depth,
      'customAttributes',
      'is nested deeper than $maxCustomAttributesDepth levels',
    );
  }
}

/// Postgres `jsonb` refuses `\u0000`, and a lone surrogate is not valid
/// UTF-8.
void _checkText(String text) {
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit == 0) {
      throw ArgumentError.value(
        'U+0000',
        'customAttributes',
        'has a NUL character',
      );
    }
    if (unit >= 0xd800 && unit <= 0xdbff) {
      final next = i + 1 < text.length ? text.codeUnitAt(i + 1) : 0;
      if (next < 0xdc00 || next > 0xdfff) _loneSurrogate();
      i++;
    } else if (unit >= 0xdc00 && unit <= 0xdfff) {
      _loneSurrogate();
    }
  }
}

Never _loneSurrogate() => throw ArgumentError.value(
  'surrogate',
  'customAttributes',
  'has a lone surrogate',
);

/// [jsonEncode] keeps the key order of a map, and the copy is sorted.
String _encode(Map<String, Object?> checked) => jsonEncode(checked);

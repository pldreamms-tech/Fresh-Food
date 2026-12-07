import 'dart:convert';

/// Fixes text that was UTF-8 Chinese decoded as ISO-8859-1.
///
/// Real Chinese is left untouched: those characters cannot be encoded as Latin-1.
/// Returns null when [value] is already fine or cannot be repaired safely.
String? repairUtf8Mojibake(String value) {
  if (value.isEmpty || containsCjk(value)) return null;
  if (!RegExp(r'[\u0080-\u00FF]').hasMatch(value)) return null;
  try {
    final decoded = utf8.decode(latin1.encode(value));
    if (decoded == value || !containsCjk(decoded) || decoded.contains('\uFFFD')) {
      return null;
    }
    return decoded;
  } catch (_) {
    return null;
  }
}

bool containsCjk(String value) => RegExp(r'[\u3400-\u9FFF]').hasMatch(value);

/// Keeps a clean Chinese field when the newer copy is broken Latin-1 text.
String preferReadableText(String preferred, String other) {
  final fixedPreferred = repairUtf8Mojibake(preferred) ?? preferred;
  final fixedOther = repairUtf8Mojibake(other) ?? other;
  if (fixedPreferred != preferred && containsCjk(fixedPreferred)) return fixedPreferred;
  if (containsCjk(fixedPreferred)) return fixedPreferred;
  final preferredLooksBroken = RegExp(r'[\u0080-\u00FF]').hasMatch(preferred) && !containsCjk(preferred);
  if (preferredLooksBroken && containsCjk(fixedOther)) return fixedOther;
  return fixedPreferred;
}

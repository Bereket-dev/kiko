// Pure Dart — last-digit phone matching helpers shared by call log ↔ leads.

/// Utilities for matching phone numbers across call-log and lead storage
/// formats (E.164, local, etc.).
class PhoneMatch {
  const PhoneMatch._();

  /// Digits only.
  static String digitsOnly(String raw) =>
      raw.replaceAll(RegExp(r'\D'), '');

  /// Last [n] digits (default 9 — Ethiopian subscriber length).
  /// Returns null when there are no digits.
  static String? lastDigits(String raw, [int n = 9]) {
    final d = digitsOnly(raw);
    if (d.isEmpty) return null;
    if (d.length <= n) return d;
    return d.substring(d.length - n);
  }

  /// True when both numbers share the same last-[n] digits.
  static bool sameSubscriber(String a, String b, [int n = 9]) {
    final la = lastDigits(a, n);
    final lb = lastDigits(b, n);
    if (la == null || lb == null) return false;
    return la == lb;
  }
}

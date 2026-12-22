// Pure shop contact logic: Indian mobile normalization and
// form validation. Mirrors the Shop app's customer phone rules
// (toolrent-shop customer_logic.dart) so numbers behave the
// same in both apps. Unit-tested without Firebase.

/// Normalizes an Indian mobile number to its 10 digits.
/// Accepts "+91 98765 43210", "919876543210", "09876543210",
/// "98765 43210". Returns null when not a valid Indian mobile
/// (10 digits starting 6-9).
String? normalizeIndianPhone(String? value) {
  if (value == null) return null;
  var digits = value.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 12 && digits.startsWith('91')) {
    digits = digits.substring(2);
  } else if (digits.length == 11 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  if (digits.length != 10) return null;
  if (!RegExp(r'^[6-9]').hasMatch(digits)) return null;
  return digits;
}

/// "+91 98765 43210" display form; falls back to the raw value.
String formatIndianPhone(String phone) {
  final normalized = normalizeIndianPhone(phone);
  if (normalized == null) return phone.trim();
  return '+91 ${normalized.substring(0, 5)} ${normalized.substring(5)}';
}

/// Shop mobile is required (shown on customer invoices).
String? validateShopPhone(String? value) {
  if ((value ?? '').trim().isEmpty) {
    return 'Mobile number is required';
  }
  if (normalizeIndianPhone(value) == null) {
    return 'Enter a valid 10-digit mobile number';
  }
  return null;
}

/// Shop email is optional; validated only when present.
String? validateShopEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return null;
  final valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
  return valid ? null : 'Enter a valid email address';
}

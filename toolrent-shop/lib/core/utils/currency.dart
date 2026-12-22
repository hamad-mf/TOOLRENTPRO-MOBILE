/// Indian Rupee formatting with Indian digit grouping
/// (₹1,00,000 style). Amounts are in rupees; paise shown only
/// when non-zero.
String formatRupees(num amount) {
  final negative = amount < 0;
  final absolute = amount.abs();
  final rupees = absolute.floor();
  final paise = ((absolute - rupees) * 100).round();

  final grouped = _indianGrouping(rupees.toString());
  final paisePart = paise == 0 ? '' : '.${paise.toString().padLeft(2, '0')}';
  return '${negative ? '-' : ''}₹$grouped$paisePart';
}

String _indianGrouping(String digits) {
  if (digits.length <= 3) return digits;
  final lastThree = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '${parts.join(',')},$lastThree';
}

String formatMoney(int paise, {bool showSign = false}) {
  final negative = paise < 0;
  final absolute = paise.abs();
  final rupees = (absolute ~/ 100).toString();
  final grouped = _indianGrouping(rupees);
  final fraction = (absolute % 100).toString().padLeft(2, '0');
  final sign = negative ? '−' : (showSign && paise > 0 ? '+' : '');
  return '$sign₹$grouped.$fraction';
}

String _indianGrouping(String value) {
  if (value.length <= 3) return value;
  final lastThree = value.substring(value.length - 3);
  final leading = value.substring(0, value.length - 3);
  final groups = <String>[];
  for (var end = leading.length; end > 0; end -= 2) {
    final start = (end - 2).clamp(0, leading.length);
    groups.insert(0, leading.substring(start, end));
  }
  return '${groups.join(',')},$lastThree';
}

int? parseMoney(String input) {
  final normalized = input.trim().replaceAll(',', '');
  final match = RegExp(r'^\d+(\.\d{1,2})?$').firstMatch(normalized);
  if (match == null) return null;
  final parts = normalized.split('.');
  final rupees = int.tryParse(parts[0]);
  if (rupees == null) return null;
  final paise = parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0'));
  return rupees * 100 + paise;
}

String formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')} ${_month(date.month)} ${date.year}';

String _month(int month) => const [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
][month - 1];

// A day without a time, as the files write it: `yyyy-mm-dd`.

/// [date] as `yyyy-mm-dd`.
String formatDay(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Reads `yyyy-mm-dd` (a longer ISO text is cut to its date), else null.
DateTime? parseDay(String text) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(text);
  if (match == null) return null;
  final y = int.parse(match[1]!);
  final m = int.parse(match[2]!);
  final d = int.parse(match[3]!);
  final date = DateTime(y, m, d);
  // DateTime rolls 2026-02-31 over to March: that is a bad date.
  return date.year == y && date.month == m && date.day == d ? date : null;
}

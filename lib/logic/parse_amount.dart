/// The number in a typed or pasted amount of money, or null when [text] makes
/// no number.
///
/// Rule: a mark (a point or a comma) followed by exactly three digits is a
/// thousands mark, with one or two digits after it is a decimal mark; with
/// both kinds of mark the last one is the decimal mark. A space, also a
/// no-break one, is a thousands mark. A mark at the end, with no digit after
/// it yet, adds nothing. Thousands marks are all alike and stand between
/// groups of three digits. There is no minus sign.
double? parseAmount(String text) {
  final s = text.trim().replaceAll(RegExp('[\u00a0\u202f]'), ' ');
  var whole = s;
  var fraction = '';
  final at = s.lastIndexOf(RegExp('[.,]'));
  if (at >= 0) {
    final mark = s[at];
    final both = s.contains(mark == '.' ? ',' : '.');
    final after = s.length - at - 1;
    if (both || (s.indexOf(mark) == at && after != 3)) {
      if (!both && after > 3) return null;
      whole = s.substring(0, at);
      fraction = s.substring(at + 1);
      if (whole.contains(mark)) return null;
    }
  }
  if (!_whole.hasMatch(whole) || !_digits.hasMatch(fraction)) return null;
  if (whole.isEmpty && fraction.isEmpty) return null;
  final number = double.parse(
    '0${whole.replaceAll(RegExp('[ .,]'), '')}.${fraction}0',
  );
  return number.isFinite ? number : null;
}

/// Digits with no thousands mark, or in groups of three with one kind of mark.
final _whole = RegExp(r'^(\d*|\d{1,3}([ .,])\d{3}(\2\d{3})*)$');
final _digits = RegExp(r'^\d*$');

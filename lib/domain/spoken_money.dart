/// Normalize only number phrases followed by money units, leaving dates intact.
String normalizeSpokenMoney(String text) {
  const number = r'[零〇一二两三四五六七八九十百千万\d]+';
  const digit = r'[零〇一二两三四五六七八九\d]';
  const unitStop =
      r'[\d零〇一二两三四五六七八九十百千万个人杯份次天年月日号点斤克升米楼室折块元瓶盒包袋件双套本张台只条把辆间%％]'
      r'|小时|分钟|公里|km|kg';
  final pattern = RegExp(
    // Match the whole decimal, including zero-prefixed cents. Never restart
    // inside a number when a decimal has more than two places.
    r'(?<![零〇一二两三四五六七八九十百千万\d.．点])'
    '($number(?:[.．点]$digit+)?)'
    r'(?:块钱|块|元)'
    '('
    '$digit(?:毛|角)(?:$digit分?)?'
    '|$digit(?:$digit)?分'
    '|$digit$digit(?!$unitStop)'
    '|$digit(?!$unitStop)'
    ')?',
    caseSensitive: false,
  );
  return text.replaceAllMapped(pattern, (match) {
    final main = match.group(1)!;
    final parts = main.split(RegExp('[.．点]'));
    final yuan = _integer(parts.first);
    if (yuan == null) return match.group(0)!;
    var fraction = '';
    if (parts.length == 2) {
      fraction = parts.last.split('').map(_digit).join();
      // Preserve invalid precision for the parser to reject; do not round it.
      if (fraction.length > 2 || match.group(2) != null) {
        return match.group(0)!;
      }
    } else {
      final suffix = match.group(2) ?? '';
      fraction = suffix
          .replaceAll(RegExp('[毛角分]'), '')
          .split('')
          .map(_digit)
          .join();
      // A lone 分 is the hundredths place; a lone 毛/角 or an unmarked
      // colloquial digit (三块六) is the tenths place.
      if (suffix.endsWith('分') && !RegExp('[毛角]').hasMatch(suffix)) {
        fraction = fraction.padLeft(2, '0');
      }
    }
    return '$yuan${fraction.isEmpty ? '' : '.$fraction'}元';
  });
}

String _digit(String char) {
  const digits = {
    '零': '0',
    '〇': '0',
    '一': '1',
    '二': '2',
    '两': '2',
    '三': '3',
    '四': '4',
    '五': '5',
    '六': '6',
    '七': '7',
    '八': '8',
    '九': '9',
  };
  return digits[char] ?? char;
}

int? _integer(String text) {
  if (RegExp(r'^\d+$').hasMatch(text)) return int.tryParse(text);
  const units = {'十': 10, '百': 100, '千': 1000, '万': 10000};
  var total = 0;
  var section = 0;
  var number = 0;
  for (final char in text.split('')) {
    final unit = units[char];
    if (unit == null) {
      final digit = int.tryParse(_digit(char));
      if (digit == null) return null;
      number = number * 10 + digit;
    } else if (unit == 10000) {
      total += (section + number) * unit;
      section = 0;
      number = 0;
    } else {
      section += (number == 0 ? 1 : number) * unit;
      number = 0;
    }
  }
  return total + section + number;
}

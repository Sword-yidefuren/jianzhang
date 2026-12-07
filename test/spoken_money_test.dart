import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/domain/categories.dart';
import 'package:jianzhang/domain/quick_parser.dart';
import 'package:jianzhang/domain/spoken_money.dart';

void main() {
  const amounts = <String, (String, int)>{
    '3.05元': ('3.05元', 305),
    '10.01元': ('10.01元', 1001),
    '0.01元': ('0.01元', 1),
    '18.50块': ('18.50元', 1850),
    '三元六分': ('3.06元', 306),
    '三块六毛五分': ('3.65元', 365),
    '三块六': ('3.6元', 360),
    '三块六角': ('3.6元', 360),
    '三块零六分': ('3.06元', 306),
    '三点零五元': ('3.05元', 305),
    '3．05元': ('3.05元', 305),
    '二十五块五': ('25.5元', 2550),
    '一百零八元': ('108元', 10800),
  };

  for (final entry in amounts.entries) {
    test('金额保持分位：${entry.key}', () {
      final input = '午饭${entry.key}微信';
      expect(normalizeSpokenMoney(input), '午饭${entry.value.$1}微信');
      expect(QuickParser.parse(input)?.amountCents, entry.value.$2);
    });
  }

  test('金额归一化保留正负号，方向交给解析器判断', () {
    expect(normalizeSpokenMoney('午饭-3.05元'), '午饭-3.05元');
    expect(normalizeSpokenMoney('退款+三元六分'), '退款+3.06元');
    final expense = QuickParser.parse('午饭-3.05元');
    final income = QuickParser.parse('退款+三元六分');
    expect(expense?.amountCents, 305);
    expect(expense?.direction, EntryDirection.expense);
    expect(income?.amountCents, 306);
    expect(income?.direction, EntryDirection.income);
  });

  for (final amount in [
    '3.005元',
    '10.019元',
    '0.001元',
    '18.500块',
    '三点零零五元',
    '3．005元',
    '3.005',
  ]) {
    test('超过两位小数不被截断入账：$amount', () {
      final input = '午饭$amount微信';
      expect(normalizeSpokenMoney(input), input);
      expect(QuickParser.parse(input), isNull);
    });
  }

  test('日期数字不改写为金额', () {
    expect(
      normalizeSpokenMoney('昨天12月7日午饭三块六毛五分'),
      '昨天12月7日午饭3.65元',
    );
  });
}

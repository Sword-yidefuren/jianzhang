import 'package:flutter_test/flutter_test.dart';
import 'package:jianzhang/core/dates.dart';
import 'package:jianzhang/core/money.dart';

void main() {
  group('Money', () {
    test('常见金额写法', () {
      expect(Money.tryParseToCents('25'), 2500);
      expect(Money.tryParseToCents('25.5'), 2550);
      expect(Money.tryParseToCents('25.50'), 2550);
      expect(Money.tryParseToCents('1,234.56'), 123456);
      expect(Money.tryParseToCents('￥1,234.56元'), 123456);
      expect(Money.tryParseToCents('18.5块'), 1850);
    });

    test('拒绝非法金额', () {
      expect(Money.tryParseToCents(''), isNull);
      expect(Money.tryParseToCents('abc'), isNull);
      expect(Money.tryParseToCents('1.234'), isNull);
      expect(Money.tryParseToCents('-12'), isNull);
      expect(Money.tryParseToCents('0'), 0);
    });

    test('格式化和输入值', () {
      expect(Money.format(0), '¥0');
      expect(Money.format(1200), '¥12');
      expect(Money.format(1205), '¥12.05');
      expect(Money.format(123456789), '¥1,234,567.89');
      expect(Money.format(-1200), '-¥12');
      expect(Money.inputValue(1205), '12.05');
      expect(Money.inputValue(1200), '12');
    });
  });

  group('Dates', () {
    test('月份加减跨年', () {
      expect(addMonths(DateTime(2026, 12), 1), DateTime(2027, 1));
      expect(addMonths(DateTime(2026, 1), -1), DateTime(2025, 12));
      expect(monthLabel(DateTime(2026, 11)), '2026年11月');
      expect(daysInMonth(DateTime(2024, 2)), 29);
      expect(daysInMonth(DateTime(2025, 2)), 28);
    });

    test('账单日期支持斜杠、中文和闰年', () {
      expect(parseBillDate('2026/12/01'), DateTime(2026, 12, 1));
      expect(parseBillDate('2026年12月1日'), DateTime(2026, 12, 1));
      expect(parseBillDate('2024-02-29'), DateTime(2024, 2, 29));
      expect(parseBillDate('2025-02-29'), isNull);
      expect(parseBillDate(''), isNull);
    });

    test('搜索日期和剩余关键词', () {
      final now = DateTime(2026, 12, 1);
      final today = parseSearchQuery('今天 午饭', now: now);
      expect(today.date, DateTime(2026, 12, 1));
      expect(today.text, '午饭');

      final birth = parseSearchQuery('11月3日 房租', now: now);
      expect(birth.date, DateTime(2026, 11, 3));
      expect(birth.text, '房租');

      final full = parseSearchQuery('2026-11-03 打车', now: now);
      expect(full.date, DateTime(2026, 11, 3));
      expect(full.text, '打车');

      final invalid = parseSearchQuery('2月30日 测试', now: now);
      expect(invalid.date, isNull);
      expect(invalid.text, contains('2月30日'));
    });

    test('日标签', () {
      final now = DateTime(2026, 12, 1);
      expect(dayLabel(DateTime(2026, 12, 1), now: now), '今天');
      expect(dayLabel(DateTime(2026, 11, 30), now: now), '昨天');
      expect(dayLabel(DateTime(2026, 11, 29), now: now), '前天');
      expect(dayLabel(DateTime(2026, 11, 20), now: now), contains('11月20日'));
    });
  });
}

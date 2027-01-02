import '../core/dates.dart';
import '../core/money.dart';
import '../data/ledger_entry.dart';
import '../data/recurring_bill.dart';
import '../state/ledger_controller.dart';
import 'categories.dart';
import 'quick_parser.dart';
import 'recurring_schedule.dart';
import 'spoken_money.dart';

enum AssistantScope { all, month, day }

extension AssistantScopeLabel on AssistantScope {
  String get shortLabel => switch (this) {
    AssistantScope.all => '全部',
    AssistantScope.month => '本月',
    AssistantScope.day => '这天',
  };
}

class AssistantRange {
  const AssistantRange({
    required this.from,
    required this.to,
    required this.label,
    required this.kind,
  });

  final DateTime from;
  final DateTime to;
  final String label;
  final String kind; // 'day' | 'week' | 'month' | 'all'
}

class ClarifyOption {
  const ClarifyOption({required this.label, required this.range});

  final String label;
  final AssistantRange range;
}

class AssistantFollowup {
  const AssistantFollowup({required this.label, required this.query});

  final String label;
  final String query;
}

class AssistantReply {
  const AssistantReply({
    required this.text,
    this.items = const [],
    this.plannedItems = const [],
    this.followups = const [],
    this.clarifyOptions,
    this.recordDraft,
    this.lockedBlocked = false,
    this.scopeLabel = '',
    this.resolvedRange,
  });

  final String text;
  final List<LedgerEntry> items;
  final List<PlannedBillInstance> plannedItems;
  final List<AssistantFollowup> followups;
  final List<ClarifyOption>? clarifyOptions;
  final ParsedEntry? recordDraft;
  final bool lockedBlocked;
  final String scopeLabel;
  final AssistantRange? resolvedRange;
}

/// 纯本机规则查账助手：不联网、不擅自写账、隐藏金额时逻辑层直接阻断输出。
class LedgerAssistant {
  const LedgerAssistant._();

  static const _dowMap = {
    '一': 1,
    '二': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '日': 7,
    '天': 7,
  };

  static const _cnDigit = {
    '零': 0,
    '一': 1,
    '二': 2,
    '两': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
  };

  static const _cnUnit = {'十': 10, '百': 100, '千': 1000};

  static const _catAliases = [
    ('早餐', '餐饮'),
    ('午餐', '餐饮'),
    ('晚餐', '餐饮'),
    ('早饭', '餐饮'),
    ('午饭', '餐饮'),
    ('晚饭', '餐饮'),
    ('咖啡', '餐饮'),
    ('拿铁', '餐饮'),
    ('餐饮', '餐饮'),
    ('吃', '餐饮'),
    ('饭', '餐饮'),
    ('餐', '餐饮'),
    ('地铁', '交通'),
    ('公交', '交通'),
    ('车票', '交通'),
    ('打车', '交通'),
    ('交通', '交通'),
    ('车', '交通'),
    ('房租', '居住'),
    ('居住', '居住'),
    ('租', '居住'),
    ('课程', '学习'),
    ('学习', '学习'),
    ('书', '学习'),
    ('课', '学习'),
    ('电影', '娱乐'),
    ('会员', '娱乐'),
    ('视频', '娱乐'),
    ('音乐', '娱乐'),
    ('娱乐', '娱乐'),
    ('超市', '购物'),
    ('购物', '购物'),
    ('买', '购物'),
    ('话费', '通讯'),
    ('通讯', '通讯'),
    ('人情', '人情'),
    ('ai', 'AI使用'),
    ('AI', 'AI使用'),
    ('工资', '工资'),
    ('收入', '收入'),
  ];

  static int _parseCnInt(String s) {
    var total = 0;
    var cur = 0;
    var lastUnit = 0;
    var sawZero = false;
    for (final rune in s.runes) {
      final ch = String.fromCharCode(rune);
      if (ch == '零') {
        sawZero = true;
        cur = 0;
      } else if (_cnDigit.containsKey(ch)) {
        cur = _cnDigit[ch]!;
      } else if (_cnUnit.containsKey(ch)) {
        final u = _cnUnit[ch]!;
        total += (cur == 0 && u == 10 ? 1 : cur) * u;
        lastUnit = u;
        sawZero = false;
        cur = 0;
      }
    }
    if (cur > 0 && lastUnit >= 100 && !sawZero) {
      return total + cur * (lastUnit ~/ 10);
    }
    return total + cur;
  }

  /// 将口语中文金额与阈值数字归一化，避免改写日期（如 11月、12月7日）。
  static String normalizeQueryNumbers(String raw) {
    var s = normalizeSpokenMoney(raw);
    s = s.replaceAllMapped(
      RegExp(r'(超过|大于|以上|满|达)?([零一二两三四五六七八九十百千]+)(?![月日号周年点个笔次])'),
      (match) {
        final prefix = match.group(1) ?? '';
        final numStr = match.group(2)!;
        if (prefix.isEmpty && !RegExp(r'[十百千]').hasMatch(numStr)) {
          return match.group(0)!;
        }
        if (prefix.isNotEmpty ||
            RegExp(r'[百千]').hasMatch(numStr) ||
            (numStr.contains('十') && numStr.length >= 2)) {
          return '$prefix${_parseCnInt(numStr)}';
        }
        return match.group(0)!;
      },
    );
    return s;
  }

  static AssistantRange _monthRange(DateTime month) {
    final start = monthStart(month);
    final end = DateTime(start.year, start.month + 1, 0);
    return AssistantRange(
      from: start,
      to: end,
      label: '${start.month}月',
      kind: 'month',
    );
  }

  static AssistantRange _dayRange(DateTime day, {String? customLabel}) {
    final d = dateOnly(day);
    return AssistantRange(
      from: d,
      to: d,
      label: customLabel ?? '${d.month}月${d.day}日',
      kind: 'day',
    );
  }

  static AssistantRange _weekRange(DateTime day, int weekOffset) {
    final mon = startOfWeek(day).add(Duration(days: weekOffset * 7));
    return AssistantRange(
      from: mon,
      to: mon.add(const Duration(days: 6)),
      label: weekOffset == -1 ? '上周' : '本周',
      kind: 'week',
    );
  }

  static int _inferYearForMonth(int month, DateTime today) {
    final diff = month - today.month;
    if (diff > 6) return today.year - 1;
    if (diff < -6) return today.year + 1;
    return today.year;
  }

  static AssistantReply answer({
    required LedgerController controller,
    required String rawQuery,
    AssistantScope scope = AssistantScope.all,
    AssistantRange? prevRange,
    AssistantRange? overrideRange,
    DateTime? now,
  }) {
    // 隐私锁最高优先级：彻底阻断任何用户信息输出
    if (controller.amountsHidden) {
      return const AssistantReply(
        text: '金额已隐藏，验证通过后小助手才能查询并输出账目信息。',
        lockedBlocked: true,
        scopeLabel: '已锁定',
      );
    }

    final q = rawQuery.trim();
    final today = dateOnly(now ?? DateTime.now());
    final selectedDay = dateOnly(controller.selectedDay);
    if (q.isEmpty) {
      return const AssistantReply(
        text: '想找哪一笔？可以问昨天花了多少、本月餐饮，或买某样东西超非刚需了吗。',
        scopeLabel: '提示',
      );
    }

    // 单日后追问「那上个月呢」主动澄清
    if (overrideRange == null &&
        prevRange != null &&
        prevRange.kind == 'day' &&
        RegExp(r'^那?上个?月呢?[？?]?$').hasMatch(q)) {
      final prevDay = prevRange.from;
      final targetMonth = addMonths(prevDay, -1);
      final maxD = daysInMonth(targetMonth);
      final sameDay = DateTime(
        targetMonth.year,
        targetMonth.month,
        prevDay.day > maxD ? maxD : prevDay.day,
      );
      return AssistantReply(
        text: '上一轮你看的是 ${prevDay.month}月${prevDay.day}日。查上个月是想看哪一个范围？',
        scopeLabel: '待确认范围',
        clarifyOptions: [
          ClarifyOption(
            label: '${sameDay.month}月${sameDay.day}日',
            range: _dayRange(sameDay),
          ),
          ClarifyOption(
            label: '整个${targetMonth.month}月',
            range: _monthRange(targetMonth),
          ),
        ],
      );
    }

    var work = normalizeQueryNumbers(q);
    String? specialOp;
    var trialCents = 0;

    if (RegExp(
      r'非刚[需性]|超[了没]?非刚|买.*(?:超[了没]?$|超[了没]?(?:吗|嘛|啊|非刚|预算|上限|额|标)|会超|超不超|行不行|能不能买)|(?:消费|自由)额度',
    ).hasMatch(work)) {
      specialOp = 'nonEssential';
      final tm = RegExp(r'(\d+(?:\.\d{1,2})?)\s*(?:元|块)').firstMatch(work);
      if (tm != null) {
        final parsed = Money.tryParseToCents(tm.group(1)!);
        if (parsed == null) {
          return const AssistantReply(
            text: '金额超出支持范围，请核对后再试。',
            scopeLabel: '提示',
          );
        }
        trialCents = parsed;
      } else {
        final cleaned = work.replaceAll(
          RegExp(r'\d{1,2}月|\d{1,2}[日号]|40%|60%|5%'),
          ' ',
        );
        final tm2 = RegExp(r'(\d+(?:\.\d{1,2})?)').firstMatch(cleaned);
        if (tm2 != null) {
          final parsed = Money.tryParseToCents(tm2.group(1)!);
          if (parsed == null) {
            return const AssistantReply(
              text: '金额超出支持范围，请核对后再试。',
              scopeLabel: '提示',
            );
          }
          trialCents = parsed;
        }
      }
    } else if (RegExp(r'比上个?月|和上个?月比|环比').hasMatch(work)) {
      specialOp = 'compare';
      work = work.replaceAll(RegExp(r'比上个?月|和上个?月比|环比'), ' ');
    } else if (RegExp(r'能存多少|最后能存|还能存|存多少钱|存钱目标|达标|结余多少').hasMatch(work)) {
      specialOp = 'save';
      work = work.replaceAll(RegExp(r'能存多少|最后能存|还能存|存多少钱|存钱目标|达标|结余多少'), ' ');
    } else if (RegExp(r'日均|每天花|平均每天').hasMatch(work)) {
      specialOp = 'avg';
      work = work.replaceAll(RegExp(r'日均|每天花|平均每天'), ' ');
    } else if (!RegExp(r'超过|大于|以上|最大|最贵|最多').hasMatch(work) &&
        RegExp(r'消费怎么样|消费情况|消费总结|(?:这个月|本月|上个?月|\d+月)的?消费|钱(?:主要)?花哪了|花哪了')
            .hasMatch(work)) {
      specialOp = 'summary';
    } else if (RegExp(r'待扣|要扣|续费|订阅|扣款计划|未来账单').hasMatch(work)) {
      specialOp = 'planned';
    }

    AssistantRange? range = overrideRange;
    var hasExplicitRange = range != null;
    if (range == null) {
      RegExpMatch? m;
      if ((m = RegExp(r'(\d{1,2})月(\d{1,2})[日号]').firstMatch(work)) != null) {
        final mm = int.parse(m!.group(1)!);
        final dd = int.parse(m.group(2)!);
        if (mm < 1 || mm > 12) {
          return const AssistantReply(
            text: '这个日期不存在，请检查后再试。',
            scopeLabel: '提示',
          );
        }
        final year = _inferYearForMonth(mm, today);
        final maxDay = daysInMonth(DateTime(year, mm));
        if (dd < 1 || dd > maxDay) {
          return const AssistantReply(
            text: '这个日期不存在，请检查后再试。',
            scopeLabel: '提示',
          );
        }
        final target = DateTime(year, mm, dd);
        range = _dayRange(target);
        hasExplicitRange = true;
        work = work.replaceFirst(m.group(0)!, ' ');
      } else if ((m = RegExp(r'(?<![\d月])(\d{1,2})[日号]').firstMatch(work)) !=
          null) {
        final dd = int.parse(m!.group(1)!);
        if (dd < 1 || dd > daysInMonth(selectedDay)) {
          return const AssistantReply(
            text: '这个日期不存在，请检查后再试。',
            scopeLabel: '提示',
          );
        }
        final target = DateTime(selectedDay.year, selectedDay.month, dd);
        range = _dayRange(target);
        hasExplicitRange = true;
        work = work.replaceFirst(m.group(0)!, ' ');
      } else if (work.contains('今天')) {
        range = _dayRange(today, customLabel: '今天');
        hasExplicitRange = true;
        work = work.replaceAll('今天', ' ');
      } else if (work.contains('昨天')) {
        range = _dayRange(
          today.subtract(const Duration(days: 1)),
          customLabel: '昨天',
        );
        hasExplicitRange = true;
        work = work.replaceAll('昨天', ' ');
      } else if (work.contains('前天')) {
        range = _dayRange(
          today.subtract(const Duration(days: 2)),
          customLabel: '前天',
        );
        hasExplicitRange = true;
        work = work.replaceAll('前天', ' ');
      } else if ((m = RegExp(r'上周([一二三四五六日天])').firstMatch(work)) != null) {
        final mon = _weekRange(today, -1).from;
        final target = mon.add(Duration(days: _dowMap[m!.group(1)!]! - 1));
        range = _dayRange(
          target,
          customLabel: '上周${m.group(1)}（${target.month}月${target.day}日）',
        );
        hasExplicitRange = true;
        work = work.replaceFirst(m.group(0)!, ' ');
      } else if ((m = RegExp(r'(?:这|本)?周([一二三四五六日天])').firstMatch(work)) !=
          null) {
        final mon = _weekRange(today, 0).from;
        final target = mon.add(Duration(days: _dowMap[m!.group(1)!]! - 1));
        range = _dayRange(
          target,
          customLabel: '周${m.group(1)}（${target.month}月${target.day}日）',
        );
        hasExplicitRange = true;
        work = work.replaceFirst(m.group(0)!, ' ');
      } else if (work.contains('上周')) {
        range = _weekRange(today, -1);
        hasExplicitRange = true;
        work = work.replaceAll('上周', ' ');
      } else if (RegExp(r'(?:这|本)周').hasMatch(work)) {
        range = _weekRange(today, 0);
        hasExplicitRange = true;
        work = work.replaceAll(RegExp(r'(?:这|本)周'), ' ');
      } else if (RegExp(r'本月|这个月').hasMatch(work)) {
        range = _monthRange(today);
        hasExplicitRange = true;
        work = work.replaceAll(RegExp(r'本月|这个月'), ' ');
      } else if (RegExp(r'上个?月').hasMatch(work)) {
        range = _monthRange(addMonths(today, -1));
        hasExplicitRange = true;
        work = work.replaceAll(RegExp(r'上个?月'), ' ');
      } else if (RegExp(r'下个?月').hasMatch(work)) {
        range = _monthRange(addMonths(today, 1));
        hasExplicitRange = true;
        work = work.replaceAll(RegExp(r'下个?月'), ' ');
      } else if ((m = RegExp(r'(\d{1,2})月(?!\d)').firstMatch(work)) != null) {
        final mm = int.parse(m!.group(1)!);
        if (mm < 1 || mm > 12) {
          return const AssistantReply(
            text: '这个日期不存在，请检查后再试。',
            scopeLabel: '提示',
          );
        }
        range = _monthRange(DateTime(_inferYearForMonth(mm, today), mm));
        hasExplicitRange = true;
        work = work.replaceFirst(m.group(0)!, ' ');
      } else if (RegExp(r'这天|当天|那天').hasMatch(work)) {
        range = _dayRange(selectedDay);
        hasExplicitRange = true;
        work = work.replaceAll(RegExp(r'这天|当天|那天'), ' ');
      }
    }

    range ??= specialOp != null
        ? _monthRange(today)
        : switch (scope) {
            AssistantScope.day => _dayRange(selectedDay),
            AssistantScope.month => _monthRange(selectedDay),
            AssistantScope.all => AssistantRange(
              from: DateTime(2000, 1, 1),
              to: DateTime(2100, 12, 31),
              label: '全部账目',
              kind: 'all',
            ),
          };

    if (specialOp == 'planned') {
      DateTime fromDate;
      DateTime toDate;
      String rangeLabel;
      if (hasExplicitRange) {
        fromDate = range.from;
        toDate = range.to;
        rangeLabel = range.label;
      } else {
        fromDate = today;
        toDate = dateOnly(endOfMonth(today));
        rangeLabel = '${today.month}月${today.day}日–${toDate.day}日';
      }
      var pending = RecurringSchedule.instancesInRange(
        rules: controller.recurringRules,
        records: controller.recurringRecords,
        from: fromDate,
        to: toDate,
        today: today,
      ).where((item) => item.isUnresolved).toList();
      if (!hasExplicitRange && pending.isEmpty) {
        toDate = today.add(const Duration(days: 30));
        rangeLabel = '未来30天';
        pending = RecurringSchedule.instancesInRange(
          rules: controller.recurringRules,
          records: controller.recurringRecords,
          from: fromDate,
          to: toDate,
          today: today,
        ).where((item) => item.isUnresolved).toList();
      }
      if (pending.isEmpty) {
        return AssistantReply(
          text: '$rangeLabel没有待扣计划。',
          scopeLabel: '$rangeLabel · 待扣计划',
          resolvedRange: AssistantRange(
            from: fromDate,
            to: toDate,
            label: rangeLabel,
            kind: 'planned',
          ),
          followups: const [
            AssistantFollowup(label: '本月花了多少', query: '本月花了多少'),
            AssistantFollowup(label: '最后能存多少钱', query: '我这个月最后能存多少钱'),
          ],
        );
      }
      final total = pending.fold<int>(0, (s, p) => s + p.rule.amountCents);
      final first = pending.first;
      return AssistantReply(
        text:
            '$rangeLabel有待扣计划 ${pending.length} 笔，合计 ${Money.format(total)}（不计入实际支出）。最近一笔是 ${first.dueDate.month}月${first.dueDate.day}日「${first.rule.title}」${Money.format(first.rule.amountCents)}。',
        plannedItems: pending,
        scopeLabel: '$rangeLabel · 待扣计划',
        resolvedRange: AssistantRange(
          from: fromDate,
          to: toDate,
          label: rangeLabel,
          kind: 'planned',
        ),
        followups: const [
          AssistantFollowup(label: '最后能存多少钱', query: '我这个月最后能存多少钱'),
        ],
      );
    }

    // 处理常见场景
    if (specialOp == 'nonEssential') {
      final month = monthStart(range.from);
      if (!controller.hasTotalAssets) {
        return AssistantReply(
          text: '还没有设置总资产。去「资产」页填好总资产后，我就能按 ${controller.lockedAssetPercent}% 不可动、${100 - controller.lockedAssetPercent}% 可动资产的 ${controller.nonEssentialPercent}% 帮你算有没有超。',
          scopeLabel: '${month.month}月 · 非刚需试算',
          resolvedRange: _monthRange(month),
          followups: const [
            AssistantFollowup(label: '这个月消费怎么样', query: '这个月消费怎么样'),
          ],
        );
      }
      final baselineAssets = controller.monthlyBaselineAssetsCents;
      final baselineMovable = controller.monthlyBaselineMovableAssetsCents;
      final cap = controller.monthlyNonEssentialCapCents;
      final categories = controller.nonEssentialCategories;
      final usedItems = controller.store
          .entriesInRange(
            monthStart(month),
            endOfMonth(month),
            direction: EntryDirection.expense,
          )
          .where((e) => categories.contains(e.category))
          .toList();
      final used = usedItems.fold<int>(0, (s, e) => s + e.amountCents);
      final left = cap - used;
      final nePending = controller.nonEssentialPendingCentsForMonth(
        month,
        today: today,
      );
      var text =
          '按本月月初基准（总资产 ${Money.format(baselineAssets)}，${controller.lockedAssetPercent}% 不可动固定 ${Money.format(controller.lockedAssetsCents)}，月初可动 ${Money.format(baselineMovable)} × ${controller.nonEssentialPercent}%），${month.month}月非刚需上限 ${Money.format(cap)}，已记非刚需 ${Money.format(used)}。';
      if (trialCents > 0) {
        final after = left - trialCents;
        text += after < 0
            ? ' 买这笔 ${Money.format(trialCents)} 会超出本月上限 ${Money.format(-after)}。'
            : ' 买完这笔 ${Money.format(trialCents)} 后还剩 ${Money.format(after)}，没有超。';
        if (nePending > 0) {
          final afterWithPending = after - nePending;
          text += afterWithPending < 0
              ? ' 另有本月非刚需待扣 ${Money.format(nePending)}，算上后预计超 ${Money.format(-afterWithPending)}。'
              : ' 另有本月非刚需待扣 ${Money.format(nePending)}，留出待扣后还剩 ${Money.format(afterWithPending)}。';
        }
      } else {
        text += left < 0
            ? ' 目前已超 ${Money.format(-left)}。'
            : ' 目前还剩 ${Money.format(left)}。';
        if (nePending > 0) {
          final leftWithPending = left - nePending;
          text += leftWithPending < 0
              ? ' 另有本月非刚需待扣 ${Money.format(nePending)}，留出待扣后预计超 ${Money.format(-leftWithPending)}。'
              : ' 另有本月非刚需待扣 ${Money.format(nePending)}，留出待扣后剩 ${Money.format(leftWithPending)}。';
        }
      }
      if (controller.isLockedAssetsBreached) {
        text +=
            '（提示：当前总资产 ${Money.format(controller.totalAssetsCents)} 已低于不可动底线 ${Money.format(controller.lockedAssetsBreachCents)}。）';
      }
      return AssistantReply(
        text: text,
        items: usedItems,
        scopeLabel: '${month.month}月 · 非刚需',
        resolvedRange: _monthRange(month),
        followups: const [
          AssistantFollowup(label: '最后能存多少钱', query: '我这个月最后能存多少钱'),
        ],
      );
    }

    if (specialOp == 'save') {
      final month = monthStart(range.from);
      final summary = controller.store.summaryForMonth(month);
      final goal = controller.monthGoalCents;
      final isCurr = isSameMonth(month, today);
      final daysPassed = isCurr ? today.day : daysInMonth(month);
      final avg = daysPassed > 0 ? (summary.expenseCents / daysPassed).round() : 0;
      final monthPending = controller.pendingPlannedCentsForMonth(
        month,
        today: today,
      );
      var text = '${month.month}月当前结余 ${Money.format(summary.netCents)}';
      if (isCurr && goal > 0) {
        final gap = goal - summary.netCents;
        text += gap > 0
            ? '（离目标 ${Money.format(goal)} 还差 ${Money.format(gap)}）'
            : '（已超出目标 ${Money.format(-gap)}）';
      }
      text += '。';
      if (monthPending > 0) {
        text +=
            ' 扣掉本月剩余待扣 ${Money.format(monthPending)} 后预计结余 ${Money.format(summary.netCents - monthPending)}。';
      }
      if (isCurr && avg > 0) {
        final daysLeft = daysInMonth(month) - today.day;
        if (daysLeft > 0) {
          text +=
              ' 若按日均 ${Money.format(avg)} 推算剩余 $daysLeft 天，月底可能剩 ${Money.format(summary.netCents - avg * daysLeft)}。';
        }
      }
      return AssistantReply(
        text: text,
        scopeLabel: '${month.month}月 · 存钱预测',
        resolvedRange: _monthRange(month),
        followups: const [
          AssistantFollowup(label: '这个月消费怎么样', query: '这个月消费怎么样'),
          AssistantFollowup(label: '比上个月呢', query: '比上个月多花了多少'),
        ],
      );
    }

    if (specialOp == 'summary') {
      final month = monthStart(range.from);
      final summary = controller.store.summaryForMonth(month);
      final entries = controller.store.entriesForMonth(month);
      final outCount = entries
          .where((e) => e.direction == EntryDirection.expense)
          .length;
      final daysPassed = isSameMonth(month, today) ? today.day : daysInMonth(month);
      final avg = daysPassed > 0 ? (summary.expenseCents / daysPassed).round() : 0;
      final tops = controller.store.categoryTotals(month, EntryDirection.expense);
      final topTxt = (tops.isNotEmpty && summary.expenseCents > 0)
          ? '，最大分类是${tops.first.category}（${(tops.first.amountCents * 100 / summary.expenseCents).round()}%）'
          : '';
      return AssistantReply(
        text:
            '${month.month}月共支出 $outCount 笔，合计 ${Money.format(summary.expenseCents)}（日均 ${Money.format(avg)}）$topTxt。收入 ${Money.format(summary.incomeCents)}，当前结余 ${Money.format(summary.netCents)}。',
        items: entries,
        scopeLabel: '${month.month}月 · 消费总结',
        resolvedRange: _monthRange(month),
        followups: const [
          AssistantFollowup(label: '最后能存多少钱', query: '我这个月最后能存多少钱'),
          AssistantFollowup(label: '比上个月呢', query: '比上个月多花了多少'),
        ],
      );
    }

    if (specialOp == 'avg') {
      final month = monthStart(range.from);
      final summary = controller.store.summaryForMonth(month);
      final daysPassed = isSameMonth(month, today) ? today.day : daysInMonth(month);
      final avg = daysPassed > 0 ? (summary.expenseCents / daysPassed).round() : 0;
      return AssistantReply(
        text:
            '${month.month}月已统计 $daysPassed 天，合计支出 ${Money.format(summary.expenseCents)}，日均支出 ${Money.format(avg)}。',
        scopeLabel: '${month.month}月 · 日均',
        resolvedRange: _monthRange(month),
        followups: const [
          AssistantFollowup(label: '这个月消费怎么样', query: '这个月消费怎么样'),
          AssistantFollowup(label: '本月最贵的一笔', query: '本月最贵的一笔'),
        ],
      );
    }

    if (specialOp == 'compare') {
      final month = monthStart(range.from);
      final prevMonth = addMonths(month, -1);
      final curSum = controller.store.summaryForMonth(month);
      final prevSum = controller.store.summaryForMonth(prevMonth);
      final diff = curSum.expenseCents - prevSum.expenseCents;
      final cmp = diff == 0
          ? '与上月持平'
          : diff > 0
          ? '多花了 ${Money.format(diff)}'
          : '少花了 ${Money.format(-diff)}';
      return AssistantReply(
        text:
            '${month.month}月支出 ${Money.format(curSum.expenseCents)}，比${prevMonth.month}月（${Money.format(prevSum.expenseCents)}）$cmp。结余：${month.month}月 ${Money.format(curSum.netCents)}，${prevMonth.month}月 ${Money.format(prevSum.netCents)}。',
        scopeLabel: '${month.month}月 vs ${prevMonth.month}月',
        resolvedRange: _monthRange(month),
        followups: [
          const AssistantFollowup(label: '最后能存多少钱', query: '我这个月最后能存多少钱'),
          AssistantFollowup(
            label: '${prevMonth.month}月花了多少',
            query: '${prevMonth.month}月花了多少',
          ),
        ],
      );
    }

    // 解析操作类型
    var op = 'list';
    var gtCents = 0;
    RegExpMatch? opMatch;
    if (RegExp(r'最大|最贵|最多').hasMatch(work)) {
      op = 'max';
      work = work.replaceAll(RegExp(r'最大|最贵|最多'), ' ');
    } else if ((opMatch =
            RegExp(r'(?:超过|大于|以上)\s*(\d+(?:\.\d+)?)').firstMatch(work)) !=
        null) {
      final parsed = Money.tryParseToCents(opMatch!.group(1)!);
      if (parsed == null) {
        return const AssistantReply(
          text: '金额超出支持范围，请核对后再试。',
          scopeLabel: '提示',
        );
      }
      op = 'gt';
      gtCents = parsed;
      work = work.replaceFirst(opMatch.group(0)!, ' ');
    } else if ((opMatch =
            RegExp(r'(\d+(?:\.\d+)?)\s*元?以上').firstMatch(work)) !=
        null) {
      final parsed = Money.tryParseToCents(opMatch!.group(1)!);
      if (parsed == null) {
        return const AssistantReply(
          text: '金额超出支持范围，请核对后再试。',
          scopeLabel: '提示',
        );
      }
      op = 'gt';
      gtCents = parsed;
      work = work.replaceFirst(opMatch.group(0)!, ' ');
    } else if (RegExp(r'多少|花了|共|合计|总').hasMatch(work)) {
      op = 'sum';
      work = work.replaceAll(RegExp(r'多少|合计|共|总|钱'), ' ');
    }

    // 记账句识别（绝不自动写账，仅返回确认草稿）
    final isQuestion = RegExp(
      r'多少|超过|大于|以上|最大|最贵|最多|能存|结余|消费|日均|比上|环比|哪|啥|什么|收入|赚|怎么|？|\?',
    ).hasMatch(q);
    if (op == 'list' &&
        !isQuestion &&
        !RegExp(r'(\d{1,2})月|\d{1,2}[日号]|本月|这个月|上个?月|下个?月|本周|这周|上周')
            .hasMatch(q)) {
      final draft = QuickParser.parse(q, now: selectedDay);
      if (draft != null) {
        return AssistantReply(
          text:
              '识别到一笔记账：${draft.merchant.isNotEmpty ? draft.merchant : draft.category} · ${Money.format(draft.amountCents)}（${draft.category} · ${draft.occurredAt.month}月${draft.occurredAt.day}日）。确认后才会写入账本。',
          recordDraft: draft,
          scopeLabel: '待确认记账',
        );
      }
    }

    // 类型过滤
    EntryDirection? dir;
    if (RegExp(r'收入|赚').hasMatch(work)) {
      dir = EntryDirection.income;
      work = work.replaceAll(RegExp(r'收入|赚'), ' ');
    } else if (RegExp(r'支出|花了|花|吃|买').hasMatch(work)) {
      dir = EntryDirection.expense;
    }
    if ((op == 'max' || op == 'gt' || op == 'sum') && dir == null) {
      dir = EntryDirection.expense;
    }

    // 分类别名
    String? cat;
    for (final pair in _catAliases) {
      if (work.contains(pair.$1)) {
        cat = pair.$2;
        work = work.replaceAll(pair.$1, ' ');
        break;
      }
    }
    if (cat == '收入') dir = EntryDirection.income;

    final keyword = work
        .replaceAll(
          RegExp(r'花销|开销|消费|花了|花|元|块|我|的|了|吗|呢|啥|什么|还有|哪|哪些|在|一笔|找|看看|账|是|有|那|都|多|[？?，,。.\s]'),
          '',
        )
        .trim();

    final rangeEntries = range.kind == 'all'
        ? controller.store.allEntries()
        : controller.store.entriesInRange(range.from, range.to);

    var pool = rangeEntries.toList();
    if (dir != null) pool = pool.where((e) => e.direction == dir).toList();
    if (cat != null && cat != '收入') {
      pool = pool.where((e) => e.category == cat).toList();
    }
    if (keyword.isNotEmpty) {
      final kw = keyword.toLowerCase();
      pool = pool
          .where(
            (e) =>
                e.merchant.toLowerCase().contains(kw) ||
                e.note.toLowerCase().contains(kw) ||
                e.category.toLowerCase().contains(kw) ||
                e.account.toLowerCase().contains(kw),
          )
          .toList();
    }
    if (op == 'gt') {
      pool = pool.where((e) => e.amountCents > gtCents).toList();
    }

    pool.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

    final scopeLabel = cat != null ? '${range.label} · $cat' : range.label;
    if (pool.isEmpty) {
      return AssistantReply(
        text: '在${range.label}里没有找到匹配的记录。',
        scopeLabel: scopeLabel,
        resolvedRange: range,
        followups: const [
          AssistantFollowup(label: '本月支出', query: '本月花了多少'),
          AssistantFollowup(label: '本月收入', query: '本月收入多少'),
          AssistantFollowup(label: '消费总结', query: '这个月消费怎么样'),
        ],
      );
    }

    final total = pool.fold<int>(0, (s, e) => s + e.amountCents);
    final best = pool.reduce((a, b) => a.amountCents >= b.amountCents ? a : b);
    final noun = dir == EntryDirection.income ? '收入' : (cat ?? '支出');
    String text;
    if (op == 'max') {
      text =
          '${range.label}$noun最大一笔是「${best.title}」（${best.occurredAt.month}月${best.occurredAt.day}日），${Money.format(best.amountCents)}。';
    } else if (op == 'gt') {
      text =
          '${range.label}超过 ${Money.format(gtCents)} 的$noun共 ${pool.length} 笔，合计 ${Money.format(total)}。';
    } else if (op == 'sum' || cat != null) {
      text =
          '${range.label}$noun共 ${pool.length} 笔，合计 ${Money.format(total)}。最大一笔是「${best.title}」，${Money.format(best.amountCents)}。';
    } else {
      text =
          '在${range.label}找到 ${pool.length} 笔${keyword.isNotEmpty ? '「$keyword」相关' : noun}记录，合计 ${Money.format(total)}。';
    }

    if (range.kind == 'month' &&
        dir == EntryDirection.expense &&
        cat == null &&
        keyword.isEmpty &&
        op == 'sum') {
      final monthInc = rangeEntries
          .where((e) => e.direction == EntryDirection.income)
          .fold<int>(0, (s, e) => s + e.amountCents);
      if (monthInc > 0) text += ' 另有收入 ${Money.format(monthInc)}。';
    }

    final followups = <AssistantFollowup>[
      if (range.kind == 'day')
        const AssistantFollowup(label: '那上个月呢', query: '那上个月呢'),
      if (op != 'max' && pool.length > 1)
        AssistantFollowup(
          label: '最大一笔？',
          query: '${range.label}${cat ?? ''}最大一笔',
        ),
    ];

    return AssistantReply(
      text: text,
      items: pool,
      followups: followups,
      scopeLabel: scopeLabel,
      resolvedRange: range,
    );
  }
}

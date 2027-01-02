import 'dart:convert';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/ledger_entry.dart';
import '../data/recurring_bill.dart';
import '../state/ledger_controller.dart';
import 'assistant_actions.dart';
import 'categories.dart';
import 'quick_parser.dart';
import 'recurring_schedule.dart';

class AiToolExecutionContext {
  AiToolExecutionContext({
    required this.controller,
    required this.now,
    required this.redactDetails,
  });

  final LedgerController controller;
  final DateTime now;
  final bool redactDetails;

  final List<LedgerEntry> referencedEntries = [];
  final Set<int> _seenEntryIds = {};
  final List<PlannedBillInstance> referencedPlanned = [];
  final Set<String> _seenPlanKeys = {};
  final List<AssistantPendingAction> pendingActions = [];
  final List<String> toolSummaryTags = [];
  int _actionSeq = 0;

  String nextActionId(String prefix) {
    _actionSeq++;
    return '${prefix}_${now.millisecondsSinceEpoch}_$_actionSeq';
  }

  void addReferencedEntry(LedgerEntry entry) {
    final id = entry.id;
    if (id != null && !_seenEntryIds.add(id)) return;
    referencedEntries.add(entry);
  }

  void addReferencedPlanned(PlannedBillInstance plan) {
    final key = '${plan.rule.id}|${plan.periodKey}';
    if (!_seenPlanKeys.add(key)) return;
    referencedPlanned.add(plan);
  }

  void addTag(String tag) {
    if (!toolSummaryTags.contains(tag)) {
      toolSummaryTags.add(tag);
    }
  }
}

class AiLedgerTools {
  const AiLedgerTools._();

  static const _knownAccounts = <String>['微信', '支付宝', '银行卡', '现金', '其他'];

  static const List<Map<String, dynamic>> toolDefinitions = [
    {
      'type': 'function',
      'function': {
        'name': 'get_ledger_overview',
        'description':
            '获取账本财务全景：总资产、按本月月初基准固定的不可动资产与非刚需上限、实时可动资产（实时总资产减去不可动资产）、非刚需已花/待扣/剩余、当月与上月及今年收支结余、存钱目标、固定月收入、总笔数和近期计划概况。回答复盘、能不能买、能存多少钱时优先调用。',
        'parameters': {
          'type': 'object',
          'properties': {
            'month': {
              'type': 'string',
              'description': '可选，格式 YYYY-MM，默认当前月。',
            },
          },
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'query_entries',
        'description':
            '按日期范围、收支方向、分类、关键词、金额区间查询具体账目列表并返回每笔的 id（用于后续修改或删除）。',
        'parameters': {
          'type': 'object',
          'properties': {
            'from_date': {
              'type': 'string',
              'description': '起始日期 YYYY-MM-DD（含）。',
            },
            'to_date': {
              'type': 'string',
              'description': '结束日期 YYYY-MM-DD（含）。',
            },
            'direction': {
              'type': 'string',
              'enum': ['expense', 'income', 'all'],
              'description': '收支方向，默认 all。',
            },
            'category': {'type': 'string', 'description': '可选，分类名称，如 餐饮、交通。'},
            'keyword': {
              'type': 'string',
              'description': '可选，按商家/备注/分类/账户模糊搜索。',
            },
            'min_amount': {'type': 'number', 'description': '可选，最小金额（元）。'},
            'max_amount': {'type': 'number', 'description': '可选，最大金额（元）。'},
            'sort': {
              'type': 'string',
              'enum': ['time_desc', 'amount_desc'],
              'description': '排序方式，默认 time_desc。',
            },
            'limit': {
              'type': 'integer',
              'description': '返回条数上限，默认 20，最大 50。',
            },
          },
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'get_period_stats',
        'description': '获取按月、按年或近 N 个月的聚合统计，包括分类占比、趋势序列、活跃天数和最大单笔金额。',
        'parameters': {
          'type': 'object',
          'properties': {
            'period_type': {
              'type': 'string',
              'enum': ['month', 'year', 'recent_months'],
              'description': '统计周期类型。',
            },
            'month': {
              'type': 'string',
              'description': '当 period_type=month 或 recent_months 时的目标月 YYYY-MM。',
            },
            'year': {
              'type': 'integer',
              'description': '当 period_type=year 时的年份，如 2026。',
            },
            'months_count': {
              'type': 'integer',
              'description': '当 period_type=recent_months 时的月数，范围 2~12，默认 6。',
            },
            'direction': {
              'type': 'string',
              'enum': ['expense', 'income'],
              'description': '统计分类排行时的方向，默认 expense。',
            },
          },
          'required': ['period_type'],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'list_recurring_bills',
        'description': '查询定期扣款规则以及指定日期范围内的待扣/待确认账单计划。',
        'parameters': {
          'type': 'object',
          'properties': {
            'from_date': {
              'type': 'string',
              'description': '可选，起始日期 YYYY-MM-DD，默认今天。',
            },
            'to_date': {
              'type': 'string',
              'description': '可选，结束日期 YYYY-MM-DD，默认今天后 30 天。',
            },
          },
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'propose_add_entries',
        'description':
            '生成一笔或多笔待确认的新增账目草稿（不会直接写入数据库，必须等用户在确认卡片点击确认）。适用于口语记账、一段话拆多笔、或识别支付截图后的账目录入。',
        'parameters': {
          'type': 'object',
          'properties': {
            'entries': {
              'type': 'array',
              'minItems': 1,
              'maxItems': 20,
              'items': {
                'type': 'object',
                'properties': {
                  'direction': {
                    'type': 'string',
                    'enum': ['expense', 'income'],
                  },
                  'amount': {
                    'type': 'number',
                    'description': '金额（元），必须大于 0。',
                  },
                  'category': {'type': 'string', 'description': '分类名称。'},
                  'account': {
                    'type': 'string',
                    'description': '账户，如 微信、支付宝、银行卡、现金、其他。',
                  },
                  'merchant': {'type': 'string', 'description': '商家或简短标题。'},
                  'note': {'type': 'string', 'description': '可选备注。'},
                  'date': {
                    'type': 'string',
                    'description': '发生日期，格式 YYYY-MM-DD 或 YYYY-MM-DD HH:mm。',
                  },
                },
                'required': ['amount'],
              },
            },
          },
          'required': ['entries'],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'propose_update_entry',
        'description':
            '生成待确认的修改账目草稿（不会直接改库）。调用前应先通过 query_entries 确认准确的 entry_id。',
        'parameters': {
          'type': 'object',
          'properties': {
            'entry_id': {'type': 'integer', 'description': '要修改的账目 id。'},
            'direction': {
              'type': 'string',
              'enum': ['expense', 'income'],
            },
            'amount': {'type': 'number', 'description': '新的金额（元）。'},
            'category': {'type': 'string'},
            'account': {'type': 'string'},
            'merchant': {'type': 'string'},
            'note': {'type': 'string'},
            'date': {
              'type': 'string',
              'description': 'YYYY-MM-DD 或 YYYY-MM-DD HH:mm。',
            },
            'reason': {'type': 'string', 'description': '简短修改说明。'},
          },
          'required': ['entry_id'],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'propose_delete_entry',
        'description':
            '生成待确认的删除账目草稿（不会直接删库）。调用前应先通过 query_entries 确认准确的 entry_id。',
        'parameters': {
          'type': 'object',
          'properties': {
            'entry_id': {'type': 'integer', 'description': '要删除的账目 id。'},
            'reason': {'type': 'string', 'description': '简短删除说明。'},
          },
          'required': ['entry_id'],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'propose_add_recurring_rule',
        'description': '生成待确认的新增定期扣款/待扣计划草稿（不会直接写入数据库）。',
        'parameters': {
          'type': 'object',
          'properties': {
            'title': {'type': 'string', 'description': '账单名称，如 房租、iCloud。'},
            'amount': {'type': 'number', 'description': '金额（元），大于 0。'},
            'category': {'type': 'string'},
            'account': {'type': 'string'},
            'frequency': {
              'type': 'string',
              'enum': ['monthly', 'yearly', 'once'],
            },
            'day_of_month': {
              'type': 'integer',
              'description': '扣款日 1~31。',
            },
            'month_of_year': {
              'type': 'integer',
              'description': 'yearly 或 once 时的月份 1~12。',
            },
            'start_date': {
              'type': 'string',
              'description': '可选，开始日期 YYYY-MM-DD，默认今天。',
            },
            'note': {'type': 'string'},
          },
          'required': ['title', 'amount', 'frequency', 'day_of_month'],
        },
      },
    },
  ];

  static String execute({
    required String name,
    required String argumentsJson,
    required AiToolExecutionContext context,
  }) {
    Map<String, dynamic> args;
    try {
      final raw = argumentsJson.trim();
      final decoded = raw.isEmpty ? <String, dynamic>{} : jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return jsonEncode({'error': '工具参数必须是 JSON 对象'});
      }
      args = decoded;
    } catch (_) {
      return jsonEncode({'error': '工具参数 JSON 格式无效'});
    }

    final result = switch (name) {
      'get_ledger_overview' => _getLedgerOverview(args, context),
      'query_entries' => _queryEntries(args, context),
      'get_period_stats' => _getPeriodStats(args, context),
      'list_recurring_bills' => _listRecurringBills(args, context),
      'propose_add_entries' => _proposeAddEntries(args, context),
      'propose_update_entry' => _proposeUpdateEntry(args, context),
      'propose_delete_entry' => _proposeDeleteEntry(args, context),
      'propose_add_recurring_rule' => _proposeAddRecurringRule(args, context),
      _ => {'error': '未知工具：$name'},
    };
    return jsonEncode(result);
  }

  static Map<String, dynamic> _getLedgerOverview(
    Map<String, dynamic> args,
    AiToolExecutionContext ctx,
  ) {
    final c = ctx.controller;
    final today = dateOnly(ctx.now);
    final month = _parseYearMonth(args['month']) ?? monthStart(today);
    final prevMonth = addMonths(month, -1);
    final curSum = c.store.summaryForMonth(month);
    final prevSum = c.store.summaryForMonth(prevMonth);
    final yearSum = c.store.summaryForYear(month.year);
    final pendingMonth = c.pendingPlannedCentsForMonth(month, today: today);
    final nePending = c.nonEssentialPendingCentsForMonth(month, today: today);
    final neCategories = c.nonEssentialCategories;
    final neUsed = c.store
        .entriesInRange(
          monthStart(month),
          endOfMonth(month),
          direction: EntryDirection.expense,
        )
        .where((e) => neCategories.contains(e.category))
        .fold<int>(0, (s, e) => s + e.amountCents);
    final cap = c.monthlyNonEssentialCapCents;
    final daysPassed = isSameMonth(month, today)
        ? today.day
        : daysInMonth(month);
    final avgDailyExpense = daysPassed > 0
        ? (curSum.expenseCents / daysPassed).round()
        : 0;

    ctx.addTag('财务全景');

    return {
      'today': compactDate(today),
      'month': _ym(month),
      'days_passed': daysPassed,
      'days_in_month': daysInMonth(month),
      'total_entry_count': c.totalCount,
      'has_total_assets': c.hasTotalAssets,
      'total_assets_yuan': _yuan(c.totalAssetsCents),
      'monthly_baseline_month': c.monthlyBaselineMonth,
      'monthly_baseline_date': c.monthlyBaselineDate,
      'monthly_baseline_assets_yuan': _yuan(c.monthlyBaselineAssetsCents),
      'monthly_baseline_movable_assets_yuan': _yuan(
        c.monthlyBaselineMovableAssetsCents,
      ),
      'locked_asset_percent': c.lockedAssetPercent,
      'locked_assets_yuan': _yuan(c.lockedAssetsCents),
      'movable_assets_yuan': _yuan(c.movableAssetsCents),
      'locked_assets_breached': c.isLockedAssetsBreached,
      'locked_assets_breach_yuan': _yuan(c.lockedAssetsBreachCents),
      'non_essential_percent': c.nonEssentialPercent,
      'non_essential_categories': neCategories.toList()..sort(),
      'non_essential_cap_yuan': _yuan(cap),
      'non_essential_used_yuan': _yuan(neUsed),
      'non_essential_pending_yuan': _yuan(nePending),
      'non_essential_remaining_yuan': _yuan(cap - neUsed),
      'non_essential_remaining_after_pending_yuan': _yuan(
        cap - neUsed - nePending,
      ),
      'month_expense_yuan': _yuan(curSum.expenseCents),
      'month_income_yuan': _yuan(curSum.incomeCents),
      'month_net_yuan': _yuan(curSum.netCents),
      'month_entry_count': curSum.count,
      'month_daily_avg_expense_yuan': _yuan(avgDailyExpense),
      'month_pending_planned_yuan': _yuan(pendingMonth),
      'prev_month': _ym(prevMonth),
      'prev_month_expense_yuan': _yuan(prevSum.expenseCents),
      'prev_month_income_yuan': _yuan(prevSum.incomeCents),
      'prev_month_net_yuan': _yuan(prevSum.netCents),
      'year': month.year,
      'year_expense_yuan': _yuan(yearSum.expenseCents),
      'year_income_yuan': _yuan(yearSum.incomeCents),
      'year_net_yuan': _yuan(yearSum.netCents),
      'month_goal_yuan': _yuan(c.monthGoalCents),
      'year_goal_yuan': _yuan(c.yearGoalCents),
      'salary_enabled': c.salaryEnabled,
      'salary_yuan': _yuan(c.salaryCents),
    };
  }

  static Map<String, dynamic> _queryEntries(
    Map<String, dynamic> args,
    AiToolExecutionContext ctx,
  ) {
    final c = ctx.controller;
    final fromRaw = args['from_date'] as String?;
    final toRaw = args['to_date'] as String?;
    DateTime? fromDate;
    DateTime? toDate;

    if (fromRaw != null && fromRaw.trim().isNotEmpty) {
      fromDate = _parseStrictDate(fromRaw);
      if (fromDate == null) return {'error': '起始日期格式无效：$fromRaw'};
    }
    if (toRaw != null && toRaw.trim().isNotEmpty) {
      toDate = _parseStrictDate(toRaw);
      if (toDate == null) return {'error': '结束日期格式无效：$toRaw'};
    }
    if (fromDate != null && toDate == null) toDate = dateOnly(ctx.now);
    if (fromDate == null && toDate != null) fromDate = DateTime(2000, 1, 1);

    final dirStr = (args['direction'] as String? ?? 'all').toLowerCase();
    final direction = switch (dirStr) {
      'expense' => EntryDirection.expense,
      'income' => EntryDirection.income,
      _ => null,
    };

    final rawLimit = args['limit'];
    final limit = (rawLimit is num ? rawLimit.toInt() : 20).clamp(1, 50);

    var pool = (fromDate != null && toDate != null)
        ? c.store.entriesInRange(fromDate, toDate, direction: direction)
        : c.store.allEntries();
    if (fromDate == null && direction != null) {
      pool = pool.where((e) => e.direction == direction).toList();
    }

    final category = (args['category'] as String? ?? '').trim();
    if (category.isNotEmpty) {
      pool = pool.where((e) => e.category == category).toList();
    }

    final keyword = (args['keyword'] as String? ?? '').trim().toLowerCase();
    if (keyword.isNotEmpty) {
      pool = pool.where((e) {
        if (ctx.redactDetails) {
          return e.category.toLowerCase().contains(keyword) ||
              e.account.toLowerCase().contains(keyword);
        }
        return e.merchant.toLowerCase().contains(keyword) ||
            e.note.toLowerCase().contains(keyword) ||
            e.category.toLowerCase().contains(keyword) ||
            e.account.toLowerCase().contains(keyword);
      }).toList();
    }

    final minCents = _parseYuanField(args['min_amount']);
    if (args['min_amount'] != null && minCents == null) {
      return {'error': 'min_amount 无效或超出支持范围'};
    }
    if (minCents != null) {
      pool = pool.where((e) => e.amountCents >= minCents).toList();
    }

    final maxCents = _parseYuanField(args['max_amount']);
    if (args['max_amount'] != null && maxCents == null) {
      return {'error': 'max_amount 无效或超出支持范围'};
    }
    if (maxCents != null) {
      pool = pool.where((e) => e.amountCents <= maxCents).toList();
    }

    final sort = (args['sort'] as String? ?? 'time_desc').toLowerCase();
    if (sort == 'amount_desc') {
      pool.sort((a, b) => b.amountCents.compareTo(a.amountCents));
    } else {
      pool.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    }

    final totalCount = pool.length;
    final totalExpense = pool
        .where((e) => e.direction == EntryDirection.expense)
        .fold<int>(0, (s, e) => s + e.amountCents);
    final totalIncome = pool
        .where((e) => e.direction == EntryDirection.income)
        .fold<int>(0, (s, e) => s + e.amountCents);

    final sliced = pool.take(limit).toList();
    for (final e in sliced) {
      ctx.addReferencedEntry(e);
    }
    ctx.addTag('$totalCount条账目');

    return {
      'total_matched': totalCount,
      'returned_count': sliced.length,
      'sum_expense_yuan': _yuan(totalExpense),
      'sum_income_yuan': _yuan(totalIncome),
      'entries': [
        for (final e in sliced)
          {
            'id': e.id,
            'date': csvTimestamp(e.occurredAt),
            'direction': e.direction == EntryDirection.income
                ? 'income'
                : 'expense',
            'amount_yuan': _yuan(e.amountCents),
            'category': e.category,
            'account': e.account,
            'merchant': ctx.redactDetails ? '[已脱敏]' : e.merchant,
            'note': ctx.redactDetails ? '[已脱敏]' : e.note,
          },
      ],
    };
  }

  static Map<String, dynamic> _getPeriodStats(
    Map<String, dynamic> args,
    AiToolExecutionContext ctx,
  ) {
    final c = ctx.controller;
    final periodType = (args['period_type'] as String? ?? 'month')
        .toLowerCase();
    final dirStr = (args['direction'] as String? ?? 'expense').toLowerCase();
    final dir = dirStr == 'income'
        ? EntryDirection.income
        : EntryDirection.expense;
    final today = dateOnly(ctx.now);

    if (periodType == 'year') {
      final year = args['year'] is num
          ? (args['year'] as num).toInt()
          : today.year;
      final sum = c.store.summaryForYear(year);
      final cats = c.store.categoryTotalsForYear(year, dir);
      final months = c.store.monthlyTotalsForYear(year);
      final extremes = c.store.periodExtremesForYear(year, dir);
      final totalDir = dir == EntryDirection.income
          ? sum.incomeCents
          : sum.expenseCents;
      ctx.addTag('$year年统计');
      return {
        'period_type': 'year',
        'year': year,
        'direction': dirStr,
        'expense_yuan': _yuan(sum.expenseCents),
        'income_yuan': _yuan(sum.incomeCents),
        'net_yuan': _yuan(sum.netCents),
        'entry_count': sum.count,
        'active_days': extremes.activeDays,
        'biggest_yuan': extremes.biggestCents == null
            ? 0
            : _yuan(extremes.biggestCents!),
        'categories': [
          for (final ct in cats)
            {
              'category': ct.category,
              'amount_yuan': _yuan(ct.amountCents),
              'count': ct.count,
              'share_percent': totalDir > 0
                  ? (ct.amountCents * 100 / totalDir).round()
                  : 0,
            },
        ],
        'monthly_trend': [
          for (final mt in months)
            {
              'month': _ym(mt.month),
              'expense_yuan': _yuan(mt.expenseCents),
              'income_yuan': _yuan(mt.incomeCents),
            },
        ],
      };
    }

    if (periodType == 'recent_months') {
      final endMonth = _parseYearMonth(args['month']) ?? monthStart(today);
      final countRaw = args['months_count'];
      final count = (countRaw is num ? countRaw.toInt() : 6).clamp(2, 12);
      final months = c.store.monthlyTotals(endMonth, count: count);
      ctx.addTag('近$count月趋势');
      return {
        'period_type': 'recent_months',
        'months_count': count,
        'monthly_trend': [
          for (final mt in months)
            {
              'month': _ym(mt.month),
              'expense_yuan': _yuan(mt.expenseCents),
              'income_yuan': _yuan(mt.incomeCents),
              'net_yuan': _yuan(mt.incomeCents - mt.expenseCents),
            },
        ],
      };
    }

    final month = _parseYearMonth(args['month']) ?? monthStart(today);
    final sum = c.store.summaryForMonth(month);
    final cats = c.store.categoryTotals(month, dir);
    final extremes = c.store.periodExtremesForMonth(month, dir);
    final totalDir = dir == EntryDirection.income
        ? sum.incomeCents
        : sum.expenseCents;
    ctx.addTag('${month.month}月统计');
    return {
      'period_type': 'month',
      'month': _ym(month),
      'direction': dirStr,
      'expense_yuan': _yuan(sum.expenseCents),
      'income_yuan': _yuan(sum.incomeCents),
      'net_yuan': _yuan(sum.netCents),
      'entry_count': sum.count,
      'active_days': extremes.activeDays,
      'biggest_yuan': extremes.biggestCents == null
          ? 0
          : _yuan(extremes.biggestCents!),
      'categories': [
        for (final ct in cats)
          {
            'category': ct.category,
            'amount_yuan': _yuan(ct.amountCents),
            'count': ct.count,
            'share_percent': totalDir > 0
                ? (ct.amountCents * 100 / totalDir).round()
                : 0,
          },
      ],
    };
  }

  static Map<String, dynamic> _listRecurringBills(
    Map<String, dynamic> args,
    AiToolExecutionContext ctx,
  ) {
    final c = ctx.controller;
    final today = dateOnly(ctx.now);
    final fromRaw = args['from_date'] as String?;
    final toRaw = args['to_date'] as String?;
    final from = (fromRaw != null && fromRaw.trim().isNotEmpty)
        ? (_parseStrictDate(fromRaw) ?? today)
        : today;
    final to = (toRaw != null && toRaw.trim().isNotEmpty)
        ? (_parseStrictDate(toRaw) ?? today.add(const Duration(days: 30)))
        : today.add(const Duration(days: 30));

    final instances = RecurringSchedule.instancesInRange(
      rules: c.recurringRules,
      records: c.recurringRecords,
      from: from,
      to: to,
      today: today,
    ).where((item) => item.isUnresolved).toList();

    for (final plan in instances) {
      ctx.addReferencedPlanned(plan);
    }
    ctx.addTag('待扣计划');

    final totalPending = instances.fold<int>(
      0,
      (s, p) => s + p.rule.amountCents,
    );
    return {
      'from_date': compactDate(from),
      'to_date': compactDate(to),
      'pending_count': instances.length,
      'pending_total_yuan': _yuan(totalPending),
      'pending_bills': [
        for (final p in instances)
          {
            'rule_id': p.rule.id,
            'title': ctx.redactDetails ? '[已脱敏]' : p.rule.title,
            'due_date': compactDate(p.dueDate),
            'amount_yuan': _yuan(p.rule.amountCents),
            'category': p.rule.category,
            'account': p.rule.account,
            'frequency': p.rule.frequency.storageValue,
            'status': p.isOverdue ? 'overdue' : 'pending',
          },
      ],
      'active_rules_count': c.recurringRules.where((r) => r.active).length,
    };
  }

  static Map<String, dynamic> _proposeAddEntries(
    Map<String, dynamic> args,
    AiToolExecutionContext ctx,
  ) {
    final rawEntries = args['entries'];
    if (rawEntries is! List || rawEntries.isEmpty) {
      return {'error': 'entries 不能为空'};
    }
    final created = <Map<String, dynamic>>[];
    final errors = <String>[];

    for (var i = 0; i < rawEntries.length && i < 20; i++) {
      final item = rawEntries[i];
      if (item is! Map<String, dynamic>) {
        errors.add('第 ${i + 1} 项格式无效');
        continue;
      }
      final cents = _parseYuanField(item['amount']);
      if (cents == null || cents <= 0) {
        errors.add('第 ${i + 1} 项金额无效或超出支持范围');
        continue;
      }
      final dir = (item['direction'] as String? ?? 'expense').toLowerCase() ==
              'income'
          ? EntryDirection.income
          : EntryDirection.expense;
      final merchant = (item['merchant'] as String? ?? '').trim();
      final note = (item['note'] as String? ?? '').trim();
      final rawCat = (item['category'] as String? ?? '').trim();
      final category = _normalizeCategory(rawCat, '$merchant $note', dir);
      final account = _normalizeAccount(item['account'] as String?);
      DateTime occurredAt = ctx.now;
      final rawDate = (item['date'] as String? ?? '').trim();
      if (rawDate.isNotEmpty) {
        final parsed = _parseStrictDateTime(rawDate);
        if (parsed == null) {
          errors.add('第 ${i + 1} 项日期无效：$rawDate');
          continue;
        }
        occurredAt = parsed;
      }

      final draft = ParsedEntry(
        raw: merchant.isNotEmpty ? merchant : category,
        amountCents: cents,
        direction: dir,
        category: category,
        account: account,
        merchant: merchant,
        note: note,
        occurredAt: occurredAt,
        categoryMatched: true,
        dateWasExplicit: rawDate.isNotEmpty,
        accountWasExplicit: (item['account'] as String? ?? '').trim().isNotEmpty,
      );
      ctx.pendingActions.add(
        AddEntryAction(id: ctx.nextActionId('add'), entry: draft),
      );
      created.add({
        'direction': dir == EntryDirection.income ? 'income' : 'expense',
        'amount_yuan': _yuan(cents),
        'category': category,
        'account': account,
        'merchant': merchant,
        'date': csvTimestamp(occurredAt),
      });
    }

    if (created.isEmpty) {
      return {'error': '未生成任何有效草稿：${errors.join('；')}'};
    }

    ctx.addTag('新增草稿');
    return {
      'status': 'draft_created',
      'count': created.length,
      'items': created,
      if (errors.isNotEmpty) 'skipped_errors': errors,
      'notice': '已生成待确认草稿，尚未写入账本。请简明提醒用户在卡片中核对并点击「确认执行所选」。',
    };
  }

  static Map<String, dynamic> _proposeUpdateEntry(
    Map<String, dynamic> args,
    AiToolExecutionContext ctx,
  ) {
    final entryIdRaw = args['entry_id'];
    final entryId = entryIdRaw is num ? entryIdRaw.toInt() : null;
    if (entryId == null) {
      return {'error': '缺少有效的 entry_id'};
    }
    final before = ctx.controller.store.byId(entryId);
    if (before == null) {
      return {'error': '未找到 id=$entryId 的账目，请先调用 query_entries 查询确认 ID'};
    }

    final newDir = args['direction'] is String
        ? ((args['direction'] as String).toLowerCase() == 'income'
              ? EntryDirection.income
              : EntryDirection.expense)
        : before.direction;

    var newCents = before.amountCents;
    if (args.containsKey('amount') && args['amount'] != null) {
      final parsed = _parseYuanField(args['amount']);
      if (parsed == null || parsed <= 0) {
        return {'error': '新金额无效或超出支持范围'};
      }
      newCents = parsed;
    }

    var newDate = before.occurredAt;
    if (args['date'] is String && (args['date'] as String).trim().isNotEmpty) {
      final parsed = _parseStrictDateTime(args['date'] as String);
      if (parsed == null) {
        return {'error': '新日期格式无效：${args['date']}'};
      }
      newDate = parsed;
    }

    final newMerchant = args['merchant'] is String
        ? (args['merchant'] as String).trim()
        : before.merchant;
    final newNote = args['note'] is String
        ? (args['note'] as String).trim()
        : before.note;
    final rawCat = args['category'] is String
        ? (args['category'] as String).trim()
        : '';
    final newCat = rawCat.isNotEmpty
        ? _normalizeCategory(rawCat, '$newMerchant $newNote', newDir)
        : _normalizeCategory(before.category, '$newMerchant $newNote', newDir);
    final newAccount = args['account'] is String
        ? _normalizeAccount(args['account'] as String)
        : before.account;

    final after = before.copyWith(
      direction: newDir,
      amountCents: newCents,
      category: newCat,
      account: newAccount,
      merchant: newMerchant,
      note: newNote,
      occurredAt: newDate,
      updatedAt: ctx.now,
    );
    final reason = (args['reason'] as String? ?? '').trim();

    ctx.pendingActions.add(
      UpdateEntryAction(
        id: ctx.nextActionId('upd'),
        before: before,
        after: after,
        reason: reason,
      ),
    );
    ctx.addTag('修改草稿');

    return {
      'status': 'draft_created',
      'entry_id': entryId,
      'notice': '已生成待确认修改草稿，尚未修改数据库。请提醒用户在卡片中核对变更并点击确认。',
    };
  }

  static Map<String, dynamic> _proposeDeleteEntry(
    Map<String, dynamic> args,
    AiToolExecutionContext ctx,
  ) {
    final entryIdRaw = args['entry_id'];
    final entryId = entryIdRaw is num ? entryIdRaw.toInt() : null;
    if (entryId == null) {
      return {'error': '缺少有效的 entry_id'};
    }
    final target = ctx.controller.store.byId(entryId);
    if (target == null) {
      return {'error': '未找到 id=$entryId 的账目，请先调用 query_entries 查询确认 ID'};
    }
    final reason = (args['reason'] as String? ?? '').trim();
    ctx.pendingActions.add(
      DeleteEntryAction(
        id: ctx.nextActionId('del'),
        target: target,
        reason: reason,
      ),
    );
    ctx.addTag('删除草稿');
    return {
      'status': 'draft_created',
      'entry_id': entryId,
      'notice': '已生成待确认删除草稿，尚未删除数据库记录。请提醒用户在卡片中核对并确认删除。',
    };
  }

  static Map<String, dynamic> _proposeAddRecurringRule(
    Map<String, dynamic> args,
    AiToolExecutionContext ctx,
  ) {
    final title = (args['title'] as String? ?? '').trim();
    if (title.isEmpty) return {'error': '计划名称不能为空'};

    final cents = _parseYuanField(args['amount']);
    if (cents == null || cents <= 0) {
      return {'error': '计划金额无效或超出支持范围'};
    }

    final freq = RecurringFrequencyX.fromStorage(
      (args['frequency'] as String? ?? 'monthly').toLowerCase(),
    );
    final dayRaw = args['day_of_month'];
    final day = (dayRaw is num ? dayRaw.toInt() : 0);
    if (day < 1 || day > 31) {
      return {'error': 'day_of_month 必须在 1~31 之间'};
    }

    int? monthOfYear;
    if (freq == RecurringFrequency.yearly || freq == RecurringFrequency.once) {
      final mRaw = args['month_of_year'];
      final m = mRaw is num ? mRaw.toInt() : ctx.now.month;
      if (m < 1 || m > 12) return {'error': 'month_of_year 必须在 1~12 之间'};
      monthOfYear = m;
    }

    DateTime startDate = dateOnly(ctx.now);
    final startRaw = (args['start_date'] as String? ?? '').trim();
    if (startRaw.isNotEmpty) {
      final parsed = _parseStrictDate(startRaw);
      if (parsed == null) return {'error': 'start_date 格式无效：$startRaw'};
      startDate = parsed;
    }

    final note = (args['note'] as String? ?? '').trim();
    final category = _normalizeCategory(
      (args['category'] as String? ?? '').trim(),
      '$title $note',
      EntryDirection.expense,
    );
    final account = _normalizeAccount(args['account'] as String?);

    final rule = RecurringRule(
      title: title,
      amountCents: cents,
      category: category,
      account: account,
      frequency: freq,
      dayOfMonth: day,
      monthOfYear: monthOfYear,
      startDate: startDate,
      note: note,
      createdAt: ctx.now,
      updatedAt: ctx.now,
    );
    ctx.pendingActions.add(
      AddRecurringAction(id: ctx.nextActionId('rec'), rule: rule),
    );
    ctx.addTag('计划草稿');
    return {
      'status': 'draft_created',
      'title': title,
      'amount_yuan': _yuan(cents),
      'frequency': freq.storageValue,
      'day_of_month': day,
      'notice': '已生成待扣计划草稿，尚未写入数据库。请提醒用户在卡片中核对并点击确认。',
    };
  }

  static String _normalizeCategory(
    String raw,
    String fallbackText,
    EntryDirection direction,
  ) {
    final pool = direction == EntryDirection.expense
        ? expenseCategories
        : incomeCategories;
    final trimmed = raw.trim();
    for (final c in pool) {
      if (c.name == trimmed) return c.name;
    }
    return classifyCategory(
      trimmed.isNotEmpty ? '$trimmed $fallbackText' : fallbackText,
      direction,
    ).name;
  }

  static String _normalizeAccount(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return '其他';
    for (final a in _knownAccounts) {
      if (a == trimmed || trimmed.contains(a)) return a;
    }
    return trimmed.length > 12 ? trimmed.substring(0, 12) : trimmed;
  }

  static int? _parseYuanField(Object? value) {
    if (value == null) return null;
    if (value is int) {
      if (value < 0 || value > Money.maxYuan) return null;
      return value * 100;
    }
    if (value is double) {
      if (!value.isFinite || value < 0 || value > Money.maxYuan) return null;
      return Money.tryParseToCents(value.toStringAsFixed(2));
    }
    if (value is String) {
      return Money.tryParseToCents(value);
    }
    return null;
  }

  static DateTime? _parseYearMonth(Object? value) {
    if (value is! String) return null;
    final m = RegExp(r'^(\d{4})-(\d{1,2})$').firstMatch(value.trim());
    if (m == null) return null;
    final year = int.parse(m.group(1)!);
    final month = int.parse(m.group(2)!);
    if (month < 1 || month > 12) return null;
    return DateTime(year, month);
  }

  static DateTime? _parseStrictDate(String raw) {
    final parsed = parseBillDate(raw.trim());
    return parsed == null ? null : dateOnly(parsed);
  }

  static DateTime? _parseStrictDateTime(String raw) {
    final trimmed = raw.trim();
    final hasTime = RegExp(r'\d{1,2}:\d{2}').hasMatch(trimmed);
    final parsed = parseBillDate(trimmed);
    if (parsed == null) return null;
    if (hasTime) return parsed;
    return DateTime(parsed.year, parsed.month, parsed.day, 12, 0);
  }

  static double _yuan(int cents) => double.parse((cents / 100).toStringAsFixed(2));

  static String _ym(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}';
}

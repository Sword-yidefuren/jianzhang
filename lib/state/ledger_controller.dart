import 'package:flutter/foundation.dart';

import '../core/dates.dart';
import '../data/ledger_entry.dart';
import '../data/ledger_store.dart';
import '../data/recurring_bill.dart';
import '../domain/bill_importer.dart';
import '../domain/categories.dart';
import '../domain/quick_parser.dart';
import '../domain/recurring_schedule.dart';

class PossibleManualDuplicate {
  const PossibleManualDuplicate({
    required this.imported,
    required this.existing,
  });

  final LedgerEntry imported;
  final LedgerEntry existing;
}

class ImportPlan {
  const ImportPlan({
    required this.results,
    required this.entries,
    required this.duplicateCount,
    this.possibleDuplicates = const [],
  });

  final List<BillParseResult> results;
  final List<LedgerEntry> entries;
  final int duplicateCount;
  final List<PossibleManualDuplicate> possibleDuplicates;

  List<LedgerEntry> entriesToImport({
    Set<int> includePossibleIndices = const {},
  }) {
    if (includePossibleIndices.isEmpty) return entries;
    return [
      ...entries,
      for (var i = 0; i < possibleDuplicates.length; i++)
        if (includePossibleIndices.contains(i)) possibleDuplicates[i].imported,
    ];
  }

  int expenseCentsWith(Set<int> includePossibleIndices) =>
      entriesToImport(includePossibleIndices: includePossibleIndices)
          .where((entry) => entry.direction == EntryDirection.expense)
          .fold(0, (sum, entry) => sum + entry.amountCents);

  int incomeCentsWith(Set<int> includePossibleIndices) =>
      entriesToImport(includePossibleIndices: includePossibleIndices)
          .where((entry) => entry.direction == EntryDirection.income)
          .fold(0, (sum, entry) => sum + entry.amountCents);

  int get expenseCents => entries
      .where((entry) => entry.direction == EntryDirection.expense)
      .fold(0, (sum, entry) => sum + entry.amountCents);

  int get incomeCents => entries
      .where((entry) => entry.direction == EntryDirection.income)
      .fold(0, (sum, entry) => sum + entry.amountCents);

  int get skippedRows =>
      results.fold(0, (sum, result) => sum + result.skippedRows);
}

class LedgerController extends ChangeNotifier {
  LedgerController(this.store, {DateTime? now})
    : _selectedMonth = monthStart(now ?? DateTime.now()),
      _selectedDay = dateOnly(now ?? DateTime.now()) {
    _loadSettings();
    _ensureAutoSalary(now ?? DateTime.now());
    refresh();
  }

  final LedgerStore store;

  DateTime _selectedMonth;
  DateTime _selectedDay;
  EntryDirection? _filter;
  String _search = '';

  List<LedgerEntry> _monthEntries = const [];
  List<LedgerEntry> _allMonthEntries = const [];
  List<LedgerEntry> _recentEntries = const [];
  List<RecurringRule> _recurringRules = const [];
  List<RecurringOccurrenceRecord> _recurringRecords = const [];
  final Map<int, Set<int>> _activeDaysCache = {};
  final Map<int, List<PlannedBillInstance>> _monthPlannedCache = {};
  LedgerSummary _summary = const LedgerSummary(
    expenseCents: 0,
    incomeCents: 0,
    count: 0,
  );
  LedgerSummary _currentSummary = const LedgerSummary(
    expenseCents: 0,
    incomeCents: 0,
    count: 0,
  );
  List<CategoryTotal> _expenseCategoryTotals = const [];
  List<CategoryTotal> _incomeCategoryTotals = const [];
  List<MonthTotal> _trend = const [];
  int _totalCount = 0;
  int _currentYearNetCents = 0;

  bool _salaryEnabled = false;
  int _salaryCents = 0;
  String? _salaryStartMonth;
  String? _salaryLastMonth;
  int _monthGoalCents = 0;
  int _yearGoalCents = 0;
  String _savingsSlogan = '';
  String _lastEntryMode = 'quick';
  String _themeMode = 'system';
  bool _amountsHidden = false;
  int _baseAssetsCents = 0;
  int _assetsAnchorEntryId = 0;
  DateTime? _assetsAnchorDate;
  int _assetsDeltaCents = 0;
  String _assetsUpdatedDate = '';
  int _lockedAssetPercent = 40;
  int _nonEssentialPercent = 5;
  Set<String> _nonEssentialCategories = {...defaultNonEssentialCategories};
  int _currentMonthNonEssentialSpentCents = 0;
  String _chatBgPreset = 'plain';
  String _chatBgImagePath = '';

  DateTime get selectedMonth => _selectedMonth;
  DateTime get selectedDay => _selectedDay;
  bool get amountsHidden => _amountsHidden;
  bool get isSelectedToday => isSameDay(_selectedDay, DateTime.now());
  bool get hasTotalAssets => _baseAssetsCents > 0;
  int get baseAssetsCents => _baseAssetsCents;
  int get assetsDeltaCents => _assetsDeltaCents;
  int get totalAssetsCents =>
      _baseAssetsCents <= 0 ? 0 : _baseAssetsCents + _assetsDeltaCents;
  String get assetsUpdatedDate => _assetsUpdatedDate;
  int get lockedAssetPercent => _lockedAssetPercent;
  int get nonEssentialPercent => _nonEssentialPercent;
  String get chatBgPreset => _chatBgPreset;
  String get chatBgImagePath => _chatBgImagePath;
  int get lockedAssetsCents => totalAssetsCents <= 0
      ? 0
      : (totalAssetsCents * _lockedAssetPercent / 100).round();
  int get movableAssetsCents =>
      totalAssetsCents <= 0 ? 0 : totalAssetsCents - lockedAssetsCents;
  int get monthlyNonEssentialCapCents => movableAssetsCents <= 0
      ? 0
      : (movableAssetsCents * _nonEssentialPercent / 100).round();
  Set<String> get nonEssentialCategories =>
      Set.unmodifiable(_nonEssentialCategories);
  int get currentMonthNonEssentialSpentCents =>
      _currentMonthNonEssentialSpentCents;
  int get currentMonthNonEssentialRemainingCents =>
      monthlyNonEssentialCapCents - _currentMonthNonEssentialSpentCents;
  EntryDirection? get filter => _filter;
  String get search => _search;
  List<LedgerEntry> get monthEntries => _monthEntries;
  List<LedgerEntry> get allMonthEntries => _allMonthEntries;
  List<LedgerEntry> get recentEntries => _recentEntries;
  LedgerSummary get summary => _summary;
  LedgerSummary get currentSummary => _currentSummary;
  List<CategoryTotal> get expenseCategoryTotals => _expenseCategoryTotals;
  List<CategoryTotal> get incomeCategoryTotals => _incomeCategoryTotals;
  List<CategoryTotal> categoryTotalsFor(EntryDirection direction) =>
      direction == EntryDirection.expense
      ? _expenseCategoryTotals
      : _incomeCategoryTotals;
  List<MonthTotal> get trend => _trend;
  int get totalCount => _totalCount;
  List<RecurringRule> get recurringRules => List.unmodifiable(_recurringRules);
  List<RecurringOccurrenceRecord> get recurringRecords =>
      List.unmodifiable(_recurringRecords);

  DateTime get currentMonth => monthStart(DateTime.now());
  int get currentMonthNetCents => _currentSummary.netCents;
  int get currentYearNetCents => _currentYearNetCents;
  int get monthGoalCents => _monthGoalCents;
  int get yearGoalCents => _yearGoalCents;
  String get savingsSlogan => _savingsSlogan;
  String get lastEntryMode => _lastEntryMode;
  String get themeMode => _themeMode;
  bool get salaryEnabled => _salaryEnabled;
  int get salaryCents => _salaryCents;

  bool get isCurrentMonth => isSameMonth(_selectedMonth, DateTime.now());

  void refresh() {
    _allMonthEntries = store.entriesForMonth(_selectedMonth);
    final parsed = parseSearchQuery(_search);
    var visible = _allMonthEntries;
    if (parsed.date != null) {
      final day = dateOnly(parsed.date!);
      visible = visible
          .where((entry) => isSameDay(entry.occurredAt, day))
          .toList();
    }
    final keyword = parsed.text.toLowerCase();
    if (keyword.isNotEmpty) {
      visible = visible.where((entry) {
        return entry.merchant.toLowerCase().contains(keyword) ||
            entry.note.toLowerCase().contains(keyword) ||
            entry.category.toLowerCase().contains(keyword) ||
            entry.account.toLowerCase().contains(keyword) ||
            entry.sourceLabel.toLowerCase().contains(keyword);
      }).toList();
    }
    if (_filter != null) {
      visible = visible.where((entry) => entry.direction == _filter).toList();
    }
    _monthEntries = visible;
    _recentEntries = store.recent(limit: 5);
    _summary = store.summaryForMonth(_selectedMonth);
    final now = DateTime.now();
    _currentSummary = isSameMonth(_selectedMonth, now)
        ? _summary
        : store.summaryForMonth(now);
    _currentYearNetCents = store.summaryForYear(now.year).netCents;
    _expenseCategoryTotals = store.categoryTotals(
      _selectedMonth,
      EntryDirection.expense,
    );
    _incomeCategoryTotals = store.categoryTotals(
      _selectedMonth,
      EntryDirection.income,
    );
    _trend = store.monthlyTotals(_selectedMonth);
    _totalCount = store.totalCount();
    _recurringRules = store.allRecurringRules();
    _recurringRecords = store.allRecurringOccurrences();
    _activeDaysCache.clear();
    _monthPlannedCache.clear();
    _recomputeAssetsAndNonEssential(now);
    notifyListeners();
  }

  void _recomputeAssetsAndNonEssential(DateTime now) {
    _assetsDeltaCents = (_baseAssetsCents > 0 && _assetsAnchorDate != null)
        ? store.netCentsSince(
            afterId: _assetsAnchorEntryId,
            fromDate: _assetsAnchorDate!,
          )
        : 0;
    final currEntries = isSameMonth(_selectedMonth, now)
        ? _allMonthEntries
        : store.entriesForMonth(monthStart(now));
    _currentMonthNonEssentialSpentCents = currEntries
        .where(
          (entry) =>
              entry.direction == EntryDirection.expense &&
              _nonEssentialCategories.contains(entry.category),
        )
        .fold(0, (sum, entry) => sum + entry.amountCents);
  }

  void setMonthGoal(int cents) {
    _monthGoalCents = cents < 0 ? 0 : cents;
    store.writeSetting('savings.monthGoalCents', '$_monthGoalCents');
    notifyListeners();
  }

  void setYearGoal(int cents) {
    _yearGoalCents = cents < 0 ? 0 : cents;
    store.writeSetting('savings.yearGoalCents', '$_yearGoalCents');
    notifyListeners();
  }

  void setSavingsSlogan(String value) {
    final slogan = value.trim();
    _savingsSlogan = slogan.length > 40 ? slogan.substring(0, 40) : slogan;
    store.writeSetting('savings.slogan', _savingsSlogan);
    notifyListeners();
  }

  void setLastEntryMode(String mode) {
    if (mode != 'quick' && mode != 'detailed') return;
    _lastEntryMode = mode;
    store.writeSetting('entry.lastMode', mode);
  }

  void setThemeMode(String mode) {
    if (mode != 'light' && mode != 'dark' && mode != 'system') return;
    _themeMode = mode;
    store.writeSetting('theme.mode', mode);
    notifyListeners();
  }

  void setAmountsHidden(bool hidden) {
    if (_amountsHidden == hidden) return;
    _amountsHidden = hidden;
    store.writeSetting('privacy.amountsHidden', hidden ? '1' : '0');
    notifyListeners();
  }

  void setTotalAssets(int cents, {DateTime? asOf}) {
    final anchor = dateOnly(asOf ?? DateTime.now());
    _baseAssetsCents = cents < 0 ? 0 : cents;
    if (_baseAssetsCents > 0) {
      _assetsAnchorDate = anchor;
      _assetsAnchorEntryId = store.maxEntryId();
      _assetsUpdatedDate = compactDate(anchor);
    } else {
      _assetsAnchorDate = null;
      _assetsAnchorEntryId = 0;
      _assetsUpdatedDate = '';
    }
    store.writeSetting('assets.baseCents', '$_baseAssetsCents');
    store.writeSetting('assets.totalCents', '$_baseAssetsCents');
    store.writeSetting('assets.anchorEntryId', '$_assetsAnchorEntryId');
    store.writeSetting('assets.anchorDate', _assetsUpdatedDate);
    store.writeSetting('assets.updatedDate', _assetsUpdatedDate);
    _recomputeAssetsAndNonEssential(DateTime.now());
    notifyListeners();
  }

  void setNonEssentialCategories(Set<String> categories) {
    _nonEssentialCategories = {...categories};
    store.writeSetting(
      'assets.nonEssentialCategories',
      _nonEssentialCategories.join(','),
    );
    _recomputeAssetsAndNonEssential(DateTime.now());
    notifyListeners();
  }

  void setChatBackground(String preset, {String? imagePath}) {
    _chatBgPreset = preset;
    if (imagePath != null) _chatBgImagePath = imagePath;
    store.writeSetting('assistant.bgPreset', _chatBgPreset);
    if (imagePath != null) {
      store.writeSetting('assistant.bgImagePath', _chatBgImagePath);
    }
    notifyListeners();
  }

  void selectDay(DateTime day) {
    final target = dateOnly(day);
    if (isSameDay(_selectedDay, target)) return;
    _selectedDay = target;
    if (!isSameMonth(_selectedDay, _selectedMonth)) {
      _selectedMonth = monthStart(_selectedDay);
      refresh();
    } else {
      notifyListeners();
    }
  }

  List<LedgerEntry> entriesForDay(DateTime day) {
    final target = dateOnly(day);
    final pool = isSameMonth(target, _selectedMonth)
        ? _allMonthEntries
        : store.entriesForMonth(monthStart(target));
    return pool.where((entry) => isSameDay(entry.occurredAt, target)).toList();
  }

  Set<int> activeDaysInMonth(DateTime month) {
    final key = month.year * 12 + month.month;
    return _activeDaysCache.putIfAbsent(key, () {
      final pool = isSameMonth(month, _selectedMonth)
          ? _allMonthEntries
          : store.entriesForMonth(monthStart(month));
      return pool.map((entry) => entry.occurredAt.day).toSet();
    });
  }

  List<PlannedBillInstance> plannedBillsForMonth(
    DateTime month, {
    DateTime? today,
  }) {
    final start = monthStart(month);
    final end = DateTime(start.year, start.month + 1, 0);
    if (today != null) {
      return RecurringSchedule.instancesInRange(
        rules: _recurringRules,
        records: _recurringRecords,
        from: start,
        to: end,
        today: today,
      );
    }
    final key = start.year * 12 + start.month;
    return _monthPlannedCache.putIfAbsent(
      key,
      () => RecurringSchedule.instancesInRange(
        rules: _recurringRules,
        records: _recurringRecords,
        from: start,
        to: end,
        today: DateTime.now(),
      ),
    );
  }

  List<PlannedBillInstance> plannedBillsForDay(
    DateTime day, {
    DateTime? today,
  }) {
    final target = dateOnly(day);
    return plannedBillsForMonth(target, today: today)
        .where((item) => isSameDay(item.dueDate, target))
        .toList();
  }

  PlannedBillInstance? nextPlannedBill({DateTime? today}) {
    return RecurringSchedule.nextUpcoming(
      rules: _recurringRules,
      records: _recurringRecords,
      today: today ?? DateTime.now(),
    );
  }

  int pendingPlannedCentsForMonth(DateTime month, {DateTime? today}) {
    return plannedBillsForMonth(month, today: today)
        .where((item) => item.isUnresolved)
        .fold(0, (sum, item) => sum + item.rule.amountCents);
  }

  int nonEssentialPendingCentsForMonth(DateTime month, {DateTime? today}) {
    return plannedBillsForMonth(month, today: today)
        .where(
          (item) =>
              item.isUnresolved &&
              _nonEssentialCategories.contains(item.rule.category),
        )
        .fold(0, (sum, item) => sum + item.rule.amountCents);
  }

  DayMarkerState dayMarkerFor(DateTime day, {DateTime? today}) {
    final target = dateOnly(day);
    final hasEntries = activeDaysInMonth(target).contains(target.day);
    final plans = plannedBillsForDay(target, today: today);
    var pendingCount = 0;
    var hasOverdue = false;
    var hasPaidPlan = false;
    for (final plan in plans) {
      if (plan.isUnresolved) {
        pendingCount++;
        if (plan.isOverdue) hasOverdue = true;
      } else if (plan.isPaid) {
        hasPaidPlan = true;
      }
    }
    return DayMarkerState(
      hasEntries: hasEntries,
      pendingCount: pendingCount,
      hasOverdue: hasOverdue,
      hasPaidPlan: hasPaidPlan,
    );
  }

  List<LedgerEntry> candidateMatchesForPlanned(PlannedBillInstance instance) {
    final due = dateOnly(instance.dueDate);
    final from = due.subtract(const Duration(days: 7));
    final to = due.add(const Duration(days: 7));
    final monthKeys = <int>{};
    final pool = <LedgerEntry>[];
    for (final d in [from, due, to]) {
      final key = d.year * 12 + d.month;
      if (monthKeys.add(key)) {
        pool.addAll(
          isSameMonth(d, _selectedMonth)
              ? _allMonthEntries
              : store.entriesForMonth(monthStart(d)),
        );
      }
    }
    final linkedIds = _recurringRecords
        .where((r) => r.status == 'paid' && r.entryId != null)
        .map((r) => r.entryId!)
        .toSet();
    return RecurringSchedule.candidateMatchesFor(
      instance: instance,
      entries: pool,
      alreadyLinkedEntryIds: linkedIds,
    );
  }

  int addRecurringRule(RecurringRule rule) {
    final id = store.insertRecurringRule(rule);
    refresh();
    return id;
  }

  void updateRecurringRule(RecurringRule rule) {
    store.updateRecurringRule(rule.copyWith(updatedAt: DateTime.now()));
    refresh();
  }

  void toggleRecurringRuleActive(int ruleId, bool active) {
    final rule = store.recurringRuleById(ruleId);
    if (rule == null) return;
    store.updateRecurringRule(
      rule.copyWith(active: active, updatedAt: DateTime.now()),
    );
    refresh();
  }

  void deleteRecurringRule(int ruleId) {
    store.deleteRecurringRule(ruleId);
    refresh();
  }

  int markPlannedBillPaid(
    PlannedBillInstance instance, {
    int? amountCents,
    DateTime? occurredAt,
    String? account,
    String? note,
  }) {
    final ruleId = instance.rule.id;
    if (ruleId == null) throw ArgumentError('计划规则必须带 id');
    final now = DateTime.now();
    final actualDate =
        occurredAt ??
        DateTime(
          instance.dueDate.year,
          instance.dueDate.month,
          instance.dueDate.day,
          9,
        );
    final entryId = store.insert(
      LedgerEntry(
        occurredAt: actualDate,
        direction: EntryDirection.expense,
        amountCents: amountCents ?? instance.rule.amountCents,
        category: instance.rule.category,
        account: account ?? instance.rule.account,
        merchant: instance.rule.title,
        note: (note ?? instance.rule.note).trim(),
        source: 'recurring',
        createdAt: now,
        updatedAt: now,
      ),
    );
    store.upsertRecurringOccurrence(
      RecurringOccurrenceRecord(
        ruleId: ruleId,
        periodKey: instance.periodKey,
        dueDate: instance.dueDate,
        status: 'paid',
        entryId: entryId,
        updatedAt: now,
      ),
    );
    refresh();
    return entryId;
  }

  void linkPlannedBillToEntry(PlannedBillInstance instance, int entryId) {
    final ruleId = instance.rule.id;
    if (ruleId == null) throw ArgumentError('计划规则必须带 id');
    store.upsertRecurringOccurrence(
      RecurringOccurrenceRecord(
        ruleId: ruleId,
        periodKey: instance.periodKey,
        dueDate: instance.dueDate,
        status: 'paid',
        entryId: entryId,
        updatedAt: DateTime.now(),
      ),
    );
    refresh();
  }

  void skipPlannedBill(PlannedBillInstance instance) {
    final ruleId = instance.rule.id;
    if (ruleId == null) throw ArgumentError('计划规则必须带 id');
    store.upsertRecurringOccurrence(
      RecurringOccurrenceRecord(
        ruleId: ruleId,
        periodKey: instance.periodKey,
        dueDate: instance.dueDate,
        status: 'skipped',
        entryId: null,
        updatedAt: DateTime.now(),
      ),
    );
    refresh();
  }

  void resetPlannedBillOccurrence(PlannedBillInstance instance) {
    final ruleId = instance.rule.id;
    if (ruleId == null) throw ArgumentError('计划规则必须带 id');
    store.deleteRecurringOccurrence(ruleId, instance.periodKey);
    refresh();
  }

  void saveSalarySettings({required bool enabled, required int cents}) {
    final now = DateTime.now();
    final currentMonth = monthStart(now);
    _salaryEnabled = enabled;
    _salaryCents = cents < 0 ? 0 : cents;
    store.writeSetting('salary.enabled', enabled ? '1' : '0');
    store.writeSetting('salary.cents', '$_salaryCents');

    if (enabled) {
      if (_salaryStartMonth == null) {
        _salaryStartMonth = _monthKey(currentMonth);
        store.writeSetting('salary.startMonth', _salaryStartMonth!);
      }
      final key = 'auto-salary:${_monthKey(currentMonth)}';
      final existing = store.entryByExternal('auto_salary', key);
      if (existing != null && cents > 0) {
        store.update(existing.copyWith(amountCents: cents, updatedAt: now));
      }
      _ensureAutoSalary(now);
    } else {
      // 关闭后不补记停用期间的月份；已生成的收入保留。
      _salaryLastMonth = _monthKey(currentMonth);
      store.writeSetting('salary.lastMonth', _salaryLastMonth!);
    }
    refresh();
  }

  void _loadSettings() {
    _salaryEnabled = store.readSetting('salary.enabled') == '1';
    _salaryCents = int.tryParse(store.readSetting('salary.cents') ?? '') ?? 0;
    _salaryStartMonth = store.readSetting('salary.startMonth');
    _salaryLastMonth = store.readSetting('salary.lastMonth');
    _monthGoalCents =
        int.tryParse(store.readSetting('savings.monthGoalCents') ?? '') ?? 0;
    _yearGoalCents =
        int.tryParse(store.readSetting('savings.yearGoalCents') ?? '') ?? 0;
    _savingsSlogan = store.readSetting('savings.slogan') ?? '';
    _lastEntryMode = store.readSetting('entry.lastMode') ?? 'quick';
    _themeMode = store.readSetting('theme.mode') ?? 'system';
    _amountsHidden = store.readSetting('privacy.amountsHidden') == '1';
    final rawBase =
        store.readSetting('assets.baseCents') ??
        store.readSetting('assets.totalCents');
    _baseAssetsCents = int.tryParse(rawBase ?? '') ?? 0;
    _assetsUpdatedDate = store.readSetting('assets.updatedDate') ?? '';
    final rawAnchorDate =
        store.readSetting('assets.anchorDate') ?? _assetsUpdatedDate;
    final parsedAnchor = DateTime.tryParse(rawAnchorDate);
    _assetsAnchorDate = parsedAnchor == null ? null : dateOnly(parsedAnchor);
    final rawAnchorId = store.readSetting('assets.anchorEntryId');
    if (rawAnchorId != null) {
      _assetsAnchorEntryId = int.tryParse(rawAnchorId) ?? 0;
    } else if (_baseAssetsCents > 0) {
      // 升级自静态总资产版本时，把锚点设为当前最大 id，避免把历史账目重复计入。
      _assetsAnchorEntryId = store.maxEntryId();
      store.writeSetting('assets.baseCents', '$_baseAssetsCents');
      store.writeSetting('assets.anchorEntryId', '$_assetsAnchorEntryId');
      if (_assetsAnchorDate != null) {
        final anchorStr = compactDate(_assetsAnchorDate!);
        store.writeSetting('assets.anchorDate', anchorStr);
      }
    }
    _lockedAssetPercent =
        int.tryParse(store.readSetting('assets.lockedPercent') ?? '') ?? 40;
    _nonEssentialPercent =
        int.tryParse(store.readSetting('assets.nonEssentialPercent') ?? '') ?? 5;
    final rawCategories = store.readSetting('assets.nonEssentialCategories');
    if (rawCategories != null) {
      _nonEssentialCategories = rawCategories
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toSet();
    } else {
      _nonEssentialCategories = {...defaultNonEssentialCategories};
    }
    _chatBgPreset = store.readSetting('assistant.bgPreset') ?? 'plain';
    _chatBgImagePath = store.readSetting('assistant.bgImagePath') ?? '';
  }

  void _ensureAutoSalary(DateTime now) {
    if (!_salaryEnabled || _salaryCents <= 0) return;
    final current = monthStart(now);
    final start = _parseMonthKey(_salaryStartMonth) ?? current;
    var cursor = _salaryLastMonth == null
        ? start
        : addMonths(_parseMonthKey(_salaryLastMonth!) ?? start, 1);
    if (cursor.isBefore(start)) cursor = start;
    var generated = 0;
    while (!cursor.isAfter(current) && generated < 36) {
      final key = 'auto-salary:${_monthKey(cursor)}';
      if (store.entryByExternal('auto_salary', key) == null) {
        store.insert(
          LedgerEntry(
            occurredAt: DateTime(cursor.year, cursor.month, 1, 9),
            direction: EntryDirection.income,
            amountCents: _salaryCents,
            category: '工资',
            account: '银行卡',
            merchant: '固定收入',
            note: '每月自动计入',
            source: 'auto_salary',
            externalId: key,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
      _salaryLastMonth = _monthKey(cursor);
      store.writeSetting('salary.lastMonth', _salaryLastMonth!);
      cursor = addMonths(cursor, 1);
      generated++;
    }
  }

  static DateTime? _parseMonthKey(String? value) {
    if (value == null) return null;
    final parts = value.split('-');
    if (parts.length != 2) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    if (year == null || month == null || month < 1 || month > 12) return null;
    return DateTime(year, month);
  }

  static String _monthKey(DateTime month) =>
      '${month.year.toString().padLeft(4, '0')}-'
      '${month.month.toString().padLeft(2, '0')}';

  void shiftMonth(int delta) {
    _selectedMonth = addMonths(_selectedMonth, delta);
    _syncSelectedDayToMonth();
    refresh();
  }

  void goToMonth(DateTime month) {
    _selectedMonth = monthStart(month);
    _syncSelectedDayToMonth();
    refresh();
  }

  void _syncSelectedDayToMonth() {
    final now = DateTime.now();
    if (isSameMonth(_selectedMonth, now)) {
      _selectedDay = dateOnly(now);
      return;
    }
    final maxDay = daysInMonth(_selectedMonth);
    final day = _selectedDay.day > maxDay ? maxDay : _selectedDay.day;
    _selectedDay = DateTime(_selectedMonth.year, _selectedMonth.month, day);
  }

  void setFilter(EntryDirection? direction) {
    if (_filter == direction) return;
    _filter = direction;
    refresh();
  }

  void setSearch(String value) {
    if (_search == value) return;
    _search = value;
    refresh();
  }

  void clearFilters() {
    _filter = null;
    _search = '';
    refresh();
  }

  int addParsed(ParsedEntry parsed) {
    final now = DateTime.now();
    final entry = LedgerEntry(
      occurredAt: parsed.occurredAt,
      direction: parsed.direction,
      amountCents: parsed.amountCents,
      category: parsed.category,
      account: parsed.account,
      merchant: parsed.merchant,
      note: parsed.note,
      source: 'manual',
      createdAt: now,
      updatedAt: now,
    );
    final id = store.insert(entry);
    if (!isSameMonth(parsed.occurredAt, _selectedMonth)) {
      _selectedMonth = monthStart(parsed.occurredAt);
    }
    refresh();
    return id;
  }

  int addManual({
    required DateTime occurredAt,
    required EntryDirection direction,
    required int amountCents,
    required String category,
    required String account,
    String merchant = '',
    String note = '',
  }) {
    final now = DateTime.now();
    final id = store.insert(
      LedgerEntry(
        occurredAt: occurredAt,
        direction: direction,
        amountCents: amountCents,
        category: category,
        account: account,
        merchant: merchant.trim(),
        note: note.trim(),
        source: 'manual',
        createdAt: now,
        updatedAt: now,
      ),
    );
    if (!isSameMonth(occurredAt, _selectedMonth)) {
      _selectedMonth = monthStart(occurredAt);
    }
    refresh();
    return id;
  }

  void updateEntry(LedgerEntry entry) {
    store.update(entry.copyWith(updatedAt: DateTime.now()));
    refresh();
  }

  void deleteEntry(int id) {
    store.delete(id);
    refresh();
  }

  ImportPlan buildImportPlan(List<BillParseResult> results) {
    final existingKeys = store.externalKeys();
    final manualCandidates = store
        .allEntries()
        .where(
          (entry) =>
              entry.id != null &&
              (entry.source == 'manual' || entry.source == 'recurring'),
        )
        .toList();
    final matchedManualIds = <int>{};
    final seen = <String>{};
    final entries = <LedgerEntry>[];
    final possibleDuplicates = <PossibleManualDuplicate>[];
    var duplicates = 0;

    for (final result in results) {
      for (final entry in result.entries) {
        final key = '${entry.source}|${entry.externalId}';
        if (existingKeys.contains(key) || !seen.add(key)) {
          duplicates++;
          continue;
        }
        LedgerEntry? bestMatch;
        var bestDayDiff = 2;
        var bestExactAccount = false;
        final entryDay = dateOnly(entry.occurredAt);
        for (final existing in manualCandidates) {
          final existingId = existing.id!;
          if (matchedManualIds.contains(existingId)) continue;
          if (existing.direction != entry.direction) continue;
          if (existing.amountCents != entry.amountCents) continue;
          final exactAccount = existing.account == entry.account;
          if (!exactAccount && existing.account != '其他') continue;
          final dayDiff =
              entryDay.difference(dateOnly(existing.occurredAt)).inDays.abs();
          if (dayDiff > 1) continue;
          final better =
              bestMatch == null ||
              dayDiff < bestDayDiff ||
              (dayDiff == bestDayDiff && exactAccount && !bestExactAccount);
          if (better) {
            bestMatch = existing;
            bestDayDiff = dayDiff;
            bestExactAccount = exactAccount;
          }
        }
        if (bestMatch != null) {
          matchedManualIds.add(bestMatch.id!);
          possibleDuplicates.add(
            PossibleManualDuplicate(imported: entry, existing: bestMatch),
          );
        } else {
          entries.add(entry);
        }
      }
    }
    return ImportPlan(
      results: results,
      entries: entries,
      duplicateCount: duplicates,
      possibleDuplicates: possibleDuplicates,
    );
  }

  ImportWriteResult importPlan(
    ImportPlan plan, {
    Set<int> includePossibleIndices = const {},
  }) {
    final grouped = <String, List<LedgerEntry>>{};
    for (final entry in plan.entriesToImport(
      includePossibleIndices: includePossibleIndices,
    )) {
      grouped.putIfAbsent(entry.source, () => []).add(entry);
    }
    var inserted = 0;
    var duplicates = 0;
    for (final item in grouped.entries) {
      final result = store.insertImported(item.value, item.key);
      inserted += result.inserted;
      duplicates += result.duplicates;
    }
    refresh();
    return ImportWriteResult(inserted: inserted, duplicates: duplicates);
  }

  void clearAll() {
    store.deleteAll();
    refresh();
  }

  void reloadAfterRestore() {
    _loadSettings();
    final now = DateTime.now();
    _selectedMonth = monthStart(now);
    _selectedDay = dateOnly(now);
    _filter = null;
    _search = '';
    _ensureAutoSalary(now);
    refresh();
  }

  @override
  void dispose() {
    store.close();
    super.dispose();
  }
}

enum RecurringFrequency { monthly, yearly, once }

extension RecurringFrequencyX on RecurringFrequency {
  String get storageValue => switch (this) {
    RecurringFrequency.monthly => 'monthly',
    RecurringFrequency.yearly => 'yearly',
    RecurringFrequency.once => 'once',
  };

  String get label => switch (this) {
    RecurringFrequency.monthly => '每月',
    RecurringFrequency.yearly => '每年',
    RecurringFrequency.once => '一次性',
  };

  static RecurringFrequency fromStorage(String raw) => switch (raw) {
    'yearly' => RecurringFrequency.yearly,
    'once' => RecurringFrequency.once,
    _ => RecurringFrequency.monthly,
  };
}

enum PlannedBillStatus { pending, overdue, paid, skipped }

class RecurringRule {
  const RecurringRule({
    this.id,
    required this.title,
    required this.amountCents,
    required this.category,
    required this.account,
    required this.frequency,
    required this.dayOfMonth,
    this.monthOfYear,
    required this.startDate,
    this.endDate,
    this.active = true,
    this.note = '',
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final String title;
  final int amountCents;
  final String category;
  final String account;
  final RecurringFrequency frequency;
  final int dayOfMonth;
  final int? monthOfYear;
  final DateTime startDate;
  final DateTime? endDate;
  final bool active;
  final String note;
  final DateTime createdAt;
  final DateTime updatedAt;

  RecurringRule copyWith({
    int? id,
    String? title,
    int? amountCents,
    String? category,
    String? account,
    RecurringFrequency? frequency,
    int? dayOfMonth,
    int? monthOfYear,
    bool clearMonthOfYear = false,
    DateTime? startDate,
    DateTime? endDate,
    bool clearEndDate = false,
    bool? active,
    String? note,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return RecurringRule(
      id: id ?? this.id,
      title: title ?? this.title,
      amountCents: amountCents ?? this.amountCents,
      category: category ?? this.category,
      account: account ?? this.account,
      frequency: frequency ?? this.frequency,
      dayOfMonth: dayOfMonth ?? this.dayOfMonth,
      monthOfYear: clearMonthOfYear ? null : (monthOfYear ?? this.monthOfYear),
      startDate: startDate ?? this.startDate,
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      active: active ?? this.active,
      note: note ?? this.note,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class RecurringOccurrenceRecord {
  const RecurringOccurrenceRecord({
    this.id,
    required this.ruleId,
    required this.periodKey,
    required this.dueDate,
    required this.status,
    this.entryId,
    required this.updatedAt,
  });

  final int? id;
  final int ruleId;
  final String periodKey;
  final DateTime dueDate;
  final String status; // 'paid' | 'skipped'
  final int? entryId;
  final DateTime updatedAt;
}

class PlannedBillInstance {
  const PlannedBillInstance({
    required this.rule,
    required this.periodKey,
    required this.dueDate,
    required this.status,
    this.linkedEntryId,
  });

  final RecurringRule rule;
  final String periodKey;
  final DateTime dueDate;
  final PlannedBillStatus status;
  final int? linkedEntryId;

  bool get isUnresolved =>
      status == PlannedBillStatus.pending ||
      status == PlannedBillStatus.overdue;
  bool get isOverdue => status == PlannedBillStatus.overdue;
  bool get isPaid => status == PlannedBillStatus.paid;
  bool get isSkipped => status == PlannedBillStatus.skipped;
}

class DayMarkerState {
  const DayMarkerState({
    this.hasEntries = false,
    this.pendingCount = 0,
    this.hasOverdue = false,
    this.hasPaidPlan = false,
  });

  final bool hasEntries;
  final int pendingCount;
  final bool hasOverdue;
  final bool hasPaidPlan;
}

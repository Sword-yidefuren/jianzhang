import '../core/dates.dart';
import '../data/ledger_entry.dart';
import '../data/recurring_bill.dart';
import 'categories.dart';

class RecurringSchedule {
  const RecurringSchedule._();

  static String periodKeyFor(RecurringFrequency freq, DateTime dueDate) {
    return switch (freq) {
      RecurringFrequency.monthly =>
        '${dueDate.year.toString().padLeft(4, '0')}-${dueDate.month.toString().padLeft(2, '0')}',
      RecurringFrequency.yearly => dueDate.year.toString().padLeft(4, '0'),
      RecurringFrequency.once => 'once',
    };
  }

  static List<PlannedBillInstance> instancesInRange({
    required List<RecurringRule> rules,
    required List<RecurringOccurrenceRecord> records,
    required DateTime from,
    required DateTime to,
    required DateTime today,
  }) {
    final rangeFrom = dateOnly(from);
    final rangeTo = dateOnly(to);
    if (rangeTo.isBefore(rangeFrom)) return const [];
    final todayDate = dateOnly(today);

    final recordMap = <String, RecurringOccurrenceRecord>{
      for (final record in records) '${record.ruleId}|${record.periodKey}': record,
    };

    final result = <PlannedBillInstance>[];

    void addIfEligible(RecurringRule rule, DateTime dueDate) {
      if (dueDate.isBefore(rangeFrom) || dueDate.isAfter(rangeTo)) return;
      final ruleId = rule.id;
      if (ruleId == null) return;
      final key = periodKeyFor(rule.frequency, dueDate);
      final record = recordMap['$ruleId|$key'];
      final isPaid = record?.status == 'paid';
      if (!rule.active && !isPaid) return;

      final PlannedBillStatus status;
      if (isPaid) {
        status = PlannedBillStatus.paid;
      } else if (record?.status == 'skipped') {
        status = PlannedBillStatus.skipped;
      } else {
        status = dueDate.isBefore(todayDate)
            ? PlannedBillStatus.overdue
            : PlannedBillStatus.pending;
      }

      result.add(
        PlannedBillInstance(
          rule: rule,
          periodKey: key,
          dueDate: dueDate,
          status: status,
          linkedEntryId: record?.entryId,
        ),
      );
    }

    for (final rule in rules) {
      if (rule.id == null) continue;
      final ruleStart = dateOnly(rule.startDate);
      final ruleEnd = rule.endDate == null ? null : dateOnly(rule.endDate!);

      switch (rule.frequency) {
        case RecurringFrequency.once:
          if (ruleEnd != null && ruleStart.isAfter(ruleEnd)) continue;
          addIfEligible(rule, ruleStart);
        case RecurringFrequency.monthly:
          var cursor = monthStart(rangeFrom);
          final startMonth = monthStart(ruleStart);
          if (cursor.isBefore(startMonth)) cursor = startMonth;
          var lastMonth = monthStart(rangeTo);
          if (ruleEnd != null) {
            final endMonth = monthStart(ruleEnd);
            if (endMonth.isBefore(lastMonth)) lastMonth = endMonth;
          }
          while (!cursor.isAfter(lastMonth)) {
            final maxDay = daysInMonth(cursor);
            final day = rule.dayOfMonth.clamp(1, maxDay);
            final dueDate = DateTime(cursor.year, cursor.month, day);
            if (!dueDate.isBefore(ruleStart) &&
                (ruleEnd == null || !dueDate.isAfter(ruleEnd))) {
              addIfEligible(rule, dueDate);
            }
            cursor = addMonths(cursor, 1);
          }
        case RecurringFrequency.yearly:
          final month = (rule.monthOfYear ?? ruleStart.month).clamp(1, 12);
          final startYear =
              rangeFrom.year > ruleStart.year ? rangeFrom.year : ruleStart.year;
          var endYear = rangeTo.year;
          if (ruleEnd != null && ruleEnd.year < endYear) {
            endYear = ruleEnd.year;
          }
          for (var year = startYear; year <= endYear; year++) {
            final maxDay = daysInMonth(DateTime(year, month));
            final day = rule.dayOfMonth.clamp(1, maxDay);
            final dueDate = DateTime(year, month, day);
            if (!dueDate.isBefore(ruleStart) &&
                (ruleEnd == null || !dueDate.isAfter(ruleEnd))) {
              addIfEligible(rule, dueDate);
            }
          }
      }
    }

    result.sort((a, b) {
      final dateCmp = a.dueDate.compareTo(b.dueDate);
      if (dateCmp != 0) return dateCmp;
      return (a.rule.id ?? 0).compareTo(b.rule.id ?? 0);
    });
    return result;
  }

  static PlannedBillInstance? nextUpcoming({
    required List<RecurringRule> rules,
    required List<RecurringOccurrenceRecord> records,
    required DateTime today,
    int horizonDays = 366,
  }) {
    final todayDate = dateOnly(today);
    final items = instancesInRange(
      rules: rules,
      records: records,
      from: todayDate.subtract(const Duration(days: 31)),
      to: todayDate.add(Duration(days: horizonDays)),
      today: todayDate,
    );
    for (final item in items) {
      if (item.isUnresolved) return item;
    }
    return null;
  }

  static List<LedgerEntry> candidateMatchesFor({
    required PlannedBillInstance instance,
    required List<LedgerEntry> entries,
    required Set<int> alreadyLinkedEntryIds,
  }) {
    final due = dateOnly(instance.dueDate);
    final matches = <LedgerEntry>[];
    for (final entry in entries) {
      if (entry.direction != EntryDirection.expense) continue;
      final id = entry.id;
      if (id == null || alreadyLinkedEntryIds.contains(id)) continue;
      final diffDays = dateOnly(entry.occurredAt).difference(due).inDays.abs();
      if (diffDays > 7) continue;
      matches.add(entry);
    }

    matches.sort((a, b) {
      final aExact = a.amountCents == instance.rule.amountCents ? 0 : 1;
      final bExact = b.amountCents == instance.rule.amountCents ? 0 : 1;
      if (aExact != bExact) return aExact.compareTo(bExact);

      final aCat = a.category == instance.rule.category ? 0 : 1;
      final bCat = b.category == instance.rule.category ? 0 : 1;
      if (aCat != bCat) return aCat.compareTo(bCat);

      final aDiff = dateOnly(a.occurredAt).difference(due).inDays.abs();
      final bDiff = dateOnly(b.occurredAt).difference(due).inDays.abs();
      return aDiff.compareTo(bDiff);
    });

    return matches.length > 8 ? matches.sublist(0, 8) : matches;
  }
}

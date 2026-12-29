import '../data/ledger_entry.dart';
import '../data/recurring_bill.dart';
import '../state/ledger_controller.dart';
import 'quick_parser.dart';

enum AssistantBatchStatus { pending, applied, dismissed }

sealed class AssistantPendingAction {
  const AssistantPendingAction({required this.id});

  final String id;
}

class AddEntryAction extends AssistantPendingAction {
  const AddEntryAction({required super.id, required this.entry});

  final ParsedEntry entry;
}

class UpdateEntryAction extends AssistantPendingAction {
  const UpdateEntryAction({
    required super.id,
    required this.before,
    required this.after,
    this.reason = '',
  });

  final LedgerEntry before;
  final LedgerEntry after;
  final String reason;
}

class DeleteEntryAction extends AssistantPendingAction {
  const DeleteEntryAction({
    required super.id,
    required this.target,
    this.reason = '',
  });

  final LedgerEntry target;
  final String reason;
}

class AddRecurringAction extends AssistantPendingAction {
  const AddRecurringAction({required super.id, required this.rule});

  final RecurringRule rule;
}

class AssistantApplyResult {
  const AssistantApplyResult({
    required this.added,
    required this.updated,
    required this.deleted,
    required this.recurringAdded,
    required this.skippedMissing,
    required this.summary,
  });

  final int added;
  final int updated;
  final int deleted;
  final int recurringAdded;
  final int skippedMissing;
  final String summary;

  int get totalApplied => added + updated + deleted + recurringAdded;
}

class AssistantActionBatch {
  const AssistantActionBatch({
    required this.id,
    required this.summary,
    required this.actions,
  });

  final String id;
  final String summary;
  final List<AssistantPendingAction> actions;

  AssistantApplyResult applySelected(
    LedgerController controller,
    Set<String> selectedIds, {
    Map<String, ParsedEntry> editedEntries = const {},
  }) {
    var added = 0;
    var updated = 0;
    var deleted = 0;
    var recurringAdded = 0;
    var skippedMissing = 0;

    for (final action in actions) {
      if (!selectedIds.contains(action.id)) continue;
      switch (action) {
        case AddEntryAction(:final id, :final entry):
          controller.addParsed(editedEntries[id] ?? entry);
          added++;
        case UpdateEntryAction(:final before, :final after):
          final targetId = before.id;
          if (targetId == null || controller.store.byId(targetId) == null) {
            skippedMissing++;
            continue;
          }
          controller.updateEntry(after.copyWith(id: targetId));
          updated++;
        case DeleteEntryAction(:final target):
          final targetId = target.id;
          if (targetId == null || controller.store.byId(targetId) == null) {
            skippedMissing++;
            continue;
          }
          controller.deleteEntry(targetId);
          deleted++;
        case AddRecurringAction(:final rule):
          controller.addRecurringRule(rule);
          recurringAdded++;
      }
    }

    final parts = <String>[
      if (added > 0) '新增 $added 笔账目',
      if (updated > 0) '修改 $updated 笔账目',
      if (deleted > 0) '删除 $deleted 笔账目',
      if (recurringAdded > 0) '新增 $recurringAdded 条待扣计划',
      if (skippedMissing > 0) '跳过 $skippedMissing 条已不存在的记录',
    ];
    final summary = parts.isEmpty ? '未执行任何修改。' : '已执行：${parts.join('，')}。';

    return AssistantApplyResult(
      added: added,
      updated: updated,
      deleted: deleted,
      recurringAdded: recurringAdded,
      skippedMissing: skippedMissing,
      summary: summary,
    );
  }

  static String buildSummary(List<AssistantPendingAction> actions) {
    var addCount = 0;
    var updateCount = 0;
    var deleteCount = 0;
    var recurringCount = 0;
    for (final action in actions) {
      switch (action) {
        case AddEntryAction():
          addCount++;
        case UpdateEntryAction():
          updateCount++;
        case DeleteEntryAction():
          deleteCount++;
        case AddRecurringAction():
          recurringCount++;
      }
    }
    final parts = <String>[
      if (addCount > 0) '新增 $addCount 笔账目',
      if (updateCount > 0) '修改 $updateCount 笔账目',
      if (deleteCount > 0) '删除 $deleteCount 笔账目',
      if (recurringCount > 0) '新增 $recurringCount 条待扣计划',
    ];
    if (parts.isEmpty) return '待确认操作';
    return '待确认：${parts.join('、')}';
  }
}

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/recurring_bill.dart';
import '../../domain/categories.dart';
import '../../domain/ledger_assistant.dart';
import '../../state/ledger_controller.dart';
import '../theme.dart';
import '../widgets/components.dart';
import 'assistant_sheet.dart';
import 'entry_sheet.dart';
import 'quick_record_sheet.dart';
import 'recurring_bill_sheet.dart';

/// 格式化带相对说明的日期标题，避免“周五 · 周五”重复。
String formatB2DateTitle(DateTime day, {DateTime? now}) {
  final today = dateOnly(now ?? DateTime.now());
  final target = dateOnly(day);
  final base = '${target.month}月${target.day}日 ${weekdayLabel(target)}';
  final diff = target.difference(today).inDays;
  if (diff == 0) return '$base · 今天';
  if (diff == -1) return '$base · 昨天';
  if (diff == -2) return '$base · 前天';
  if (diff == 1) return '$base · 明天';
  if (diff == 2) return '$base · 后天';
  if (diff > 2 && diff <= 14) return '$base · $diff 天后';
  return base;
}

Future<void> showDayDetailSheet(
  BuildContext context,
  LedgerController controller,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _DayDetailSheet(controller: controller),
  );
}

class _DayDetailSheet extends StatelessWidget {
  const _DayDetailSheet({required this.controller});

  final LedgerController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final day = controller.selectedDay;
        final entries = controller.entriesForDay(day);
        final today = dateOnly(DateTime.now());
        final plannedBills = controller.plannedBillsForDay(day, today: today);
        final hidden = controller.amountsHidden;
        final expenseCents = entries
            .where((e) => e.direction == EntryDirection.expense)
            .fold<int>(0, (sum, e) => sum + e.amountCents);
        final incomeCents = entries
            .where((e) => e.direction == EntryDirection.income)
            .fold<int>(0, (sum, e) => sum + e.amountCents);
        final isFuture = day.isAfter(today);
        final isToday = isSameDay(day, today);
        final maxHeight = MediaQuery.sizeOf(context).height * 0.85;

        return Container(
          constraints: BoxConstraints(maxHeight: maxHeight),
          decoration: BoxDecoration(
            color: AppColors.paper,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.lineStrong.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                  child: Row(
                    children: [
                      IconButton(
                        key: const Key('day-sheet-prev'),
                        tooltip: '前一天',
                        onPressed: () => controller.selectDay(
                          day.subtract(const Duration(days: 1)),
                        ),
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Expanded(
                        child: Text(
                          formatB2DateTitle(day),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('day-sheet-next'),
                        tooltip: '后一天',
                        onPressed: () => controller.selectDay(
                          day.add(const Duration(days: 1)),
                        ),
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          hidden
                              ? '支出 •••• · 收入 ••••'
                              : '支出 ${Money.format(expenseCents)} · 收入 ${incomeCents > 0 ? Money.format(incomeCents) : '—'}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Text(
                        '${entries.length} 笔',
                        style: TextStyle(fontSize: 12, color: AppColors.faint),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: (entries.isEmpty && plannedBills.isEmpty)
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Text(
                            isFuture
                                ? '这一天还没有计划'
                                : isToday
                                ? '今天还没记账'
                                : '这一天没有记账',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: AppColors.muted,
                            ),
                          ),
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 4,
                          ),
                          itemCount:
                              entries.length +
                              (plannedBills.isNotEmpty
                                  ? 1 + plannedBills.length
                                  : 0),
                          itemBuilder: (context, index) {
                            if (index < entries.length) {
                              final entry = entries[index];
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (index > 0)
                                    const Divider(height: 1, indent: 44),
                                  Dismissible(
                                    key: ValueKey('day-entry-${entry.id}'),
                                    direction: DismissDirection.endToStart,
                                    background: Container(
                                      alignment: Alignment.centerRight,
                                      padding: const EdgeInsets.only(right: 18),
                                      decoration: BoxDecoration(
                                        color: AppColors.paperDeep,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Icon(
                                        Icons.delete_outline_rounded,
                                        color: AppColors.ink,
                                        size: 22,
                                      ),
                                    ),
                                    confirmDismiss: (_) => showConfirmDialog(
                                      context,
                                      title: '删除这笔账？',
                                      message: '删除后无法恢复，统计会立即更新。',
                                      confirmLabel: '删除',
                                      destructive: true,
                                    ),
                                    onDismissed: (_) =>
                                        controller.deleteEntry(entry.id!),
                                    child: EntryTile(
                                      entry: entry,
                                      dense: true,
                                      hideAmount: hidden,
                                      onTap: () => showEntryEditor(
                                        context,
                                        controller,
                                        entry: entry,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            }
                            if (index == entries.length) {
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (entries.isNotEmpty) ...[
                                    const SizedBox(height: 12),
                                    const Divider(height: 1),
                                  ],
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      0,
                                      12,
                                      0,
                                      6,
                                    ),
                                    child: Text(
                                      '待扣计划',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            }
                            final plan =
                                plannedBills[index - entries.length - 1];
                            return _DayPlannedTile(
                              item: plan,
                              controller: controller,
                              hidden: hidden,
                              today: today,
                            );
                          },
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            final navigator = Navigator.of(context);
                            final hostContext = navigator.context;
                            navigator.pop();
                            if (isFuture && entries.isEmpty) {
                              showRecurringBillSheet(
                                hostContext,
                                controller,
                                initialDate: day,
                              );
                            } else {
                              showQuickRecordSheet(hostContext, controller);
                            }
                          },
                          child: Text(
                            isFuture && entries.isEmpty
                                ? '加计划'
                                : (isToday ? '记一笔' : '补一笔'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        key: const Key('day-sheet-ask'),
                        onPressed: () {
                          final navigator = Navigator.of(context);
                          final hostContext = navigator.context;
                          navigator.pop();
                          showAssistantSheet(
                            hostContext,
                            controller,
                            initialScope: AssistantScope.day,
                            initialQuestion: '这天花在哪？',
                          );
                        },
                        child: const Text('问这天 ›'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DayPlannedTile extends StatelessWidget {
  const _DayPlannedTile({
    required this.item,
    required this.controller,
    required this.hidden,
    required this.today,
  });

  final PlannedBillInstance item;
  final LedgerController controller;
  final bool hidden;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final overdue = item.isOverdue;
    final statusColor = item.isPaid
        ? AppColors.income
        : item.isSkipped
        ? AppColors.muted
        : overdue
        ? AppColors.expense
        : AppColors.accent;
    final statusBg = item.isPaid
        ? AppColors.incomeSoft
        : item.isSkipped
        ? AppColors.paperDeep
        : overdue
        ? AppColors.expenseSoft
        : AppColors.accentSoft;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Transform.rotate(
                angle: 0.785398,
                child: Container(
                  width: 7.5,
                  height: 7.5,
                  decoration: BoxDecoration(
                    border: Border.all(color: statusColor, width: 1.4),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.rule.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: item.isSkipped ? AppColors.muted : AppColors.ink,
                    decoration: item.isSkipped
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                hidden ? '••••' : Money.format(item.rule.amountCents),
                style: AppTheme.numeric(
                  size: 14.5,
                  weight: FontWeight.w600,
                  color: item.isSkipped ? AppColors.muted : AppColors.ink,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  plannedStatusLabel(item, now: today),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ),
              Text(
                '${item.rule.frequency.label} · ${item.rule.category}',
                style: TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ],
          ),
          if (item.isUnresolved) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: () =>
                      showMarkPlannedPaidDialog(context, controller, item),
                  child: const Text('记为实付'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  onPressed: () =>
                      showLinkExistingEntrySheet(context, controller, item),
                  child: const Text('关联已有'),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () {
                    controller.skipPlannedBill(item);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('已跳过本期「${item.rule.title}」'),
                        action: SnackBarAction(
                          label: '撤销',
                          onPressed: () =>
                              controller.resetPlannedBillOccurrence(item),
                        ),
                      ),
                    );
                  },
                  child: const Text('跳过本期'),
                ),
              ],
            ),
          ] else if (item.isSkipped) ...[
            const SizedBox(height: 4),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: EdgeInsets.zero,
                foregroundColor: AppColors.accent,
              ),
              onPressed: () => controller.resetPlannedBillOccurrence(item),
              child: const Text('恢复待扣', style: TextStyle(fontSize: 12)),
            ),
          ] else if (item.isPaid && item.linkedEntryId != null) ...[
            const SizedBox(height: 4),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: EdgeInsets.zero,
                foregroundColor: AppColors.income,
              ),
              onPressed: () {
                final linked = controller.store.byId(item.linkedEntryId!);
                if (linked != null) {
                  showEntryEditor(context, controller, entry: linked);
                }
              },
              child: const Text('查看实付账目 ›', style: TextStyle(fontSize: 12)),
            ),
          ],
        ],
      ),
    );
  }
}

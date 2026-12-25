import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../domain/categories.dart';
import '../../domain/ledger_assistant.dart';
import '../../state/ledger_controller.dart';
import '../theme.dart';
import '../widgets/components.dart';
import 'assistant_sheet.dart';
import 'entry_sheet.dart';
import 'quick_record_sheet.dart';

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
        final hidden = controller.amountsHidden;
        final expenseCents = entries
            .where((e) => e.direction == EntryDirection.expense)
            .fold<int>(0, (sum, e) => sum + e.amountCents);
        final incomeCents = entries
            .where((e) => e.direction == EntryDirection.income)
            .fold<int>(0, (sum, e) => sum + e.amountCents);
        final isFuture = day.isAfter(dateOnly(DateTime.now()));
        final isToday = isSameDay(day, DateTime.now());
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
                  child: entries.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Text(
                            isFuture
                                ? '这一天还没有记账'
                                : isToday
                                ? '今天还没记账'
                                : '这一天没有记账',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: AppColors.muted,
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 4,
                          ),
                          itemCount: entries.length,
                          separatorBuilder: (_, _) =>
                              const Divider(height: 1, indent: 44),
                          itemBuilder: (context, index) {
                            final entry = entries[index];
                            return Dismissible(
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
                            Navigator.of(context).pop();
                            showQuickRecordSheet(context, controller);
                          },
                          child: Text(isToday ? '记一笔' : '补一笔'),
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

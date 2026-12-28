import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/recurring_bill.dart';
import '../../domain/recurring_schedule.dart';
import '../../state/ledger_controller.dart';
import '../sheets/recurring_bill_sheet.dart';
import '../theme.dart';
import '../widgets/components.dart';

/// 周期账单与未来待扣管理页。
class RecurringBillsPage extends StatelessWidget {
  const RecurringBillsPage({super.key, required this.controller});

  final LedgerController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        Theme.of(context);
        MediaQuery.platformBrightnessOf(context);
        final today = dateOnly(DateTime.now());
        final hidden = controller.amountsHidden;
        final monthPlans = controller.plannedBillsForMonth(today, today: today);
        final monthPending = monthPlans.where((p) => p.isUnresolved).toList();
        final monthPendingCents = monthPending.fold<int>(
          0,
          (sum, item) => sum + item.rule.amountCents,
        );
        final upcoming = RecurringSchedule.instancesInRange(
          rules: controller.recurringRules,
          records: controller.recurringRecords,
          from: today.subtract(const Duration(days: 31)),
          to: today.add(const Duration(days: 30)),
          today: today,
        ).where((item) => item.isUnresolved).toList();
        final next = controller.nextPlannedBill(today: today);
        final rules = controller.recurringRules;

        return Scaffold(
          appBar: AppBar(
            backgroundColor: AppColors.paper,
            surfaceTintColor: Colors.transparent,
            title: Text(
              '周期与待扣',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
            actions: [
              TextButton.icon(
                key: const Key('recurring-add-btn'),
                onPressed: () => showRecurringBillSheet(context, controller),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('新建'),
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              SectionCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${today.month}月待扣合计',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${monthPending.length} 笔未核对',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.faint,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        hidden ? '••••' : Money.format(monthPendingCents),
                        style: AppTheme.numeric(size: 32, letterSpacing: -1.0),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '待扣计划只做提醒，不计入实际支出、结余或总资产。',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                        height: 1.4,
                      ),
                    ),
                    if (next != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: next.isOverdue
                              ? AppColors.expenseSoft
                              : AppColors.accentSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${next.isOverdue ? '待确认' : '下一笔'}：${next.dueDate.month}月${next.dueDate.day}日 · ${next.rule.title}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: next.isOverdue
                                      ? AppColors.expense
                                      : AppColors.accent,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              hidden
                                  ? '••••'
                                  : Money.format(next.rule.amountCents),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: next.isOverdue
                                    ? AppColors.expense
                                    : AppColors.accent,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (upcoming.isNotEmpty) ...[
                const SizedBox(height: 22),
                Text(
                  '近期未核对',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 10),
                for (final item in upcoming) ...[
                  _UpcomingCard(
                    item: item,
                    controller: controller,
                    hidden: hidden,
                    today: today,
                  ),
                  const SizedBox(height: 10),
                ],
              ],
              const SizedBox(height: 20),
              Text(
                '全部计划规则',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 10),
              if (rules.isEmpty)
                SectionCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 28,
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.event_repeat_rounded,
                        size: 32,
                        color: AppColors.muted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '还没有周期或未来待扣计划',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '记录订阅续费、房租、年费等固定开销，到期前心里有数。',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.muted,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () =>
                            showRecurringBillSheet(context, controller),
                        child: const Text('添加一笔计划'),
                      ),
                    ],
                  ),
                )
              else ...[
                SectionCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < rules.length; i++) ...[
                        if (i > 0) const Divider(height: 1, indent: 18),
                        _RuleRow(
                          rule: rules[i],
                          hidden: hidden,
                          onTap: () => showRecurringBillSheet(
                            context,
                            controller,
                            rule: rules[i],
                          ),
                          onToggleActive: (value) {
                            if (rules[i].id == null) return;
                            controller.toggleRecurringRuleActive(
                              rules[i].id!,
                              value,
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '改价只影响未来未核对期次，不改历史账目；停止跟踪不会替你向商家退订。',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.faint,
                    height: 1.5,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard({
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
    final statusColor = overdue ? AppColors.expense : AppColors.accent;
    final statusBg = overdue ? AppColors.expenseSoft : AppColors.accentSoft;
    return SectionCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Transform.rotate(
                angle: 0.785398,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    border: Border.all(color: statusColor, width: 1.5),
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
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                hidden ? '••••' : Money.format(item.rule.amountCents),
                style: AppTheme.numeric(
                  size: 16,
                  weight: FontWeight.w600,
                  color: AppColors.ink,
                  letterSpacing: -0.3,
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
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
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
                '${item.dueDate.month}月${item.dueDate.day}日 · ${item.rule.frequency.label} · ${item.rule.category}',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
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
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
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
                  minimumSize: const Size(0, 34),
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
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: AppColors.accent,
                ),
                onPressed: () {
                  controller.selectDay(item.dueDate);
                  Navigator.of(context).pop();
                },
                child: const Text('在时间轴上看 ›'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({
    required this.rule,
    required this.hidden,
    required this.onTap,
    required this.onToggleActive,
  });

  final RecurringRule rule;
  final bool hidden;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggleActive;

  @override
  Widget build(BuildContext context) {
    final muted = !rule.active;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          rule.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: muted ? AppColors.muted : AppColors.ink,
                          ),
                        ),
                      ),
                      if (muted) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.paperDeep,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '已暂停',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${recurringScheduleHint(rule)} · ${rule.category} · ${hidden ? '••••' : Money.format(rule.amountCents)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Switch(value: rule.active, onChanged: onToggleActive),
          ],
        ),
      ),
    );
  }
}

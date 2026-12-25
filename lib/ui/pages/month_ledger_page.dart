import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/ledger_entry.dart';
import '../../domain/categories.dart';
import '../../state/ledger_controller.dart';
import '../sheets/entry_sheet.dart';
import '../theme.dart';
import '../widgets/components.dart';

/// 独立整月流水页：承接搜索、收支筛选与按日分组，支持一键跳回首页时间轴。
class MonthLedgerPage extends StatefulWidget {
  const MonthLedgerPage({super.key, required this.controller});

  final LedgerController controller;

  @override
  State<MonthLedgerPage> createState() => _MonthLedgerPageState();
}

class _MonthLedgerPageState extends State<MonthLedgerPage> {
  late final TextEditingController _searchController;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.controller.search);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () {
      widget.controller.setSearch(value.trim());
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    widget.controller.setSearch('');
    setState(() {});
  }

  List<_DayGroup> _groupEntries(List<LedgerEntry> entries) {
    final groups = <_DayGroup>[];
    for (final entry in entries) {
      final day = dateOnly(entry.occurredAt);
      if (groups.isEmpty || !isSameDay(groups.last.date, day)) {
        groups.add(_DayGroup(date: day, entries: [entry]));
      } else {
        groups.last.entries.add(entry);
      }
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final groups = _groupEntries(controller.monthEntries);
        final hidden = controller.amountsHidden;
        final summary = controller.summary;
        return Scaffold(
          appBar: AppBar(
            backgroundColor: AppColors.paper,
            surfaceTintColor: Colors.transparent,
            title: Text(
              '${monthLabel(controller.selectedMonth)}流水',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
            actions: [
              IconButton(
                tooltip: '上个月',
                onPressed: () => controller.shiftMonth(-1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              IconButton(
                tooltip: '下个月',
                onPressed: () => controller.shiftMonth(1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Text(
                hidden
                    ? '已记 ${summary.count} 笔 · 支出 •••• · 收入 ••••'
                    : '已记 ${summary.count} 笔 · 支出 ${Money.format(summary.expenseCents)} · 收入 ${Money.format(summary.incomeCents)}',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: '搜索账目或日期',
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: AppColors.muted,
                  ),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清空搜索',
                          onPressed: _clearSearch,
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  _FilterChip(
                    label: '全部',
                    selected: controller.filter == null,
                    onTap: () => controller.setFilter(null),
                  ),
                  _FilterChip(
                    label: '支出',
                    selected: controller.filter == EntryDirection.expense,
                    onTap: () => controller.setFilter(EntryDirection.expense),
                  ),
                  _FilterChip(
                    label: '收入',
                    selected: controller.filter == EntryDirection.income,
                    onTap: () => controller.setFilter(EntryDirection.income),
                  ),
                  if (controller.search.isNotEmpty || controller.filter != null)
                    TextButton(
                      onPressed: () {
                        _debounce?.cancel();
                        _searchController.clear();
                        controller.clearFilters();
                        setState(() {});
                      },
                      child: const Text('清空筛选'),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              if (groups.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Text(
                      controller.search.isNotEmpty || controller.filter != null
                          ? '没有匹配的账目'
                          : '这个月还没有账目',
                      style: TextStyle(fontSize: 14, color: AppColors.muted),
                    ),
                  ),
                )
              else
                for (final group in groups)
                  _DayGroupSection(
                    group: group,
                    controller: controller,
                    hideAmount: hidden,
                    onJumpToTimeline: () {
                      controller.selectDay(group.date);
                      Navigator.of(context).pop();
                    },
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _DayGroup {
  _DayGroup({required this.date, required this.entries});

  final DateTime date;
  final List<LedgerEntry> entries;

  int get netCents => entries.fold(
    0,
    (sum, entry) =>
        sum +
        (entry.direction == EntryDirection.income
            ? entry.amountCents
            : -entry.amountCents),
  );
}

class _DayGroupSection extends StatelessWidget {
  const _DayGroupSection({
    required this.group,
    required this.controller,
    required this.hideAmount,
    required this.onJumpToTimeline,
  });

  final _DayGroup group;
  final LedgerController controller;
  final bool hideAmount;
  final VoidCallback onJumpToTimeline;

  @override
  Widget build(BuildContext context) {
    final net = group.netCents;
    final summaryText = hideAmount
        ? '${group.entries.length} 笔 · ••••'
        : '${group.entries.length} 笔 · ${net >= 0 ? '+' : '−'}${Money.format(net.abs())}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    dayLabel(group.date),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    summaryText,
                    style: AppTheme.numeric(
                      size: 12,
                      weight: FontWeight.w500,
                      color: net > 0 && !hideAmount
                          ? AppColors.income
                          : AppColors.muted,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: onJumpToTimeline,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  foregroundColor: AppColors.accent,
                ),
                icon: const Text(
                  '在时间轴上看',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                label: const Icon(Icons.chevron_right_rounded, size: 15),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final entry in group.entries) ...[
            Dismissible(
              key: ValueKey('month-entry-${entry.id}'),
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
              onDismissed: (_) => controller.deleteEntry(entry.id!),
              child: EntryTile(
                entry: entry,
                hideAmount: hideAmount,
                onTap: () => showEntryEditor(context, controller, entry: entry),
              ),
            ),
            const Divider(height: 1, indent: 44),
          ],
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: selected ? AppColors.accentSoft : Colors.transparent,
            border: Border.all(
              color: selected ? AppColors.accent : Colors.transparent,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? AppColors.accent : AppColors.muted,
            ),
          ),
        ),
      ),
    );
  }
}

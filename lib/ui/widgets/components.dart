import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/ledger_entry.dart';
import '../../domain/categories.dart';
import '../theme.dart';

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(22),
    this.color,
    this.onTap,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final VoidCallback? onTap;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor ?? AppColors.line),
      ),
      child: child,
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: content,
      ),
    );
  }
}

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    this.kicker = '',
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String kicker;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineLarge),
        if (subtitle?.trim().isNotEmpty ?? false) ...[
          const SizedBox(height: 6),
          Text(
            subtitle!,
            style: TextStyle(fontSize: 14, color: AppColors.muted, height: 1.5),
          ),
        ],
      ],
    );
    // Keep kicker in the API for existing callers; it is no longer decorative UI.
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = constraints.maxWidth < 320 ||
            MediaQuery.textScalerOf(context).scale(14) > 21;
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading,
              if (trailing != null) ...[const SizedBox(height: 12), trailing!],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: heading),
            if (trailing != null) ...[const SizedBox(width: 16), trailing!],
          ],
        );
      },
    );
  }
}

class MonthSwitcher extends StatelessWidget {
  const MonthSwitcher({
    super.key,
    required this.month,
    required this.onPrevious,
    required this.onNext,
    this.onCurrent,
    this.current = true,
    this.compact = false,
  });

  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback? onCurrent;
  final bool current;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      runSpacing: 8,
      children: [
        _ArrowButton(
          icon: Icons.chevron_left_rounded,
          onPressed: onPrevious,
          tooltip: '上个月',
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10),
          child: Text(
            monthLabel(month),
            style: TextStyle(
              fontSize: compact ? 13 : 14,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        _ArrowButton(
          icon: Icons.chevron_right_rounded,
          onPressed: onNext,
          tooltip: '下个月',
        ),
        if (!current && onCurrent != null) ...[
          const SizedBox(width: 6),
          TextButton(onPressed: onCurrent, child: const Text('回到本月')),
        ],
      ],
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
    required this.icon,
    required this.onPressed,
    required this.tooltip,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.line),
            borderRadius: BorderRadius.circular(8),
            color: AppColors.card,
          ),
          child: Icon(icon, size: 18, color: AppColors.ink),
        ),
      ),
    );
  }
}

class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.entry,
    this.onTap,
    this.showDate = false,
    this.dense = false,
    this.hideAmount = false,
  });

  final LedgerEntry entry;
  final VoidCallback? onTap;
  final bool showDate;
  final bool dense;
  final bool hideAmount;

  @override
  Widget build(BuildContext context) {
    final category = categoryFor(entry.category, entry.direction);
    final isExpense = entry.direction == EntryDirection.expense;
    final subtitleParts = <String>[
      if (showDate) dayLabel(entry.occurredAt),
      if (entry.subtitle.isNotEmpty) entry.subtitle,
      if (entry.isImported) entry.sourceLabel,
    ];

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          entry.title,
          style: TextStyle(
            fontSize: dense ? 14 : 16,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
        if (subtitleParts.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            subtitleParts.join(' · '),
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ],
    );
    final amountLabel = hideAmount
        ? '••••'
        : '${isExpense ? '−' : '+'}${Money.format(entry.amountCents)}';
    final amount = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          amountLabel,
          style: AppTheme.numeric(
            size: dense ? 16 : 18,
            color: (hideAmount || isExpense) ? AppColors.ink : AppColors.income,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          entry.category,
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      ],
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: dense ? 14 : 16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final amountText = TextPainter(
              text: TextSpan(
                text: amountLabel,
                style: AppTheme.numeric(size: dense ? 16 : 18, letterSpacing: -0.3),
              ),
              textScaler: MediaQuery.textScalerOf(context),
              textDirection: Directionality.of(context),
            )..layout();
            final stacked = constraints.maxWidth < 300 ||
                MediaQuery.textScalerOf(context).scale(14) > 20 ||
                amountText.width > constraints.maxWidth * 0.45;
            amountText.dispose();
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 32,
                  height: 32,
                  child: Icon(category.icon, size: 22, color: AppColors.muted),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: stacked
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            details,
                            const SizedBox(height: 8),
                            amount,
                          ],
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: details),
                            const SizedBox(width: 12),
                            Flexible(child: amount),
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class CategoryMark extends StatelessWidget {
  const CategoryMark({
    super.key,
    required this.category,
    this.size = 38,
    this.soft = true,
  });

  final Category category;
  final double size;
  final bool soft;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: soft ? Colors.transparent : AppColors.accent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        category.icon,
        size: size * 0.47,
        color: soft ? AppColors.muted : AppColors.onPanel,
      ),
    );
  }
}

class SoftTag extends StatelessWidget {
  const SoftTag({super.key, required this.label, this.color, this.background});

  final String label;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? AppColors.accent;
    final bg = background ?? AppColors.accentSoft;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: fg,
          height: 1.1,
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 20 : 44),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.paperDeep,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, size: 24, color: AppColors.muted),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.muted,
                    height: 1.55,
                  ),
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '确定',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: AppColors.panel)
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

class PageScrollBody extends StatelessWidget {
  const PageScrollBody({
    super.key,
    required this.children,
    this.padding,
    this.maxWidth = 760,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width < 600 ? 20.0 : 36.0;
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: ListView(
            padding:
                padding ?? EdgeInsets.fromLTRB(horizontal, 26, horizontal, 36),
            children: children,
          ),
        ),
      ),
    );
  }
}

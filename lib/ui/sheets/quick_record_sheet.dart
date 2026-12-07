import 'package:flutter/material.dart';

import '../../state/ledger_controller.dart';
import '../theme.dart';
import '../widgets/quick_entry.dart';
import 'detailed_entry_flow.dart';

Future<void> showQuickRecordSheet(
  BuildContext context,
  LedgerController controller,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _QuickRecordSheet(controller: controller),
  );
}

class _QuickRecordSheet extends StatefulWidget {
  const _QuickRecordSheet({required this.controller});

  final LedgerController controller;

  @override
  State<_QuickRecordSheet> createState() => _QuickRecordSheetState();
}

class _QuickRecordSheetState extends State<_QuickRecordSheet> {
  late String _mode;

  @override
  void initState() {
    super.initState();
    _mode = widget.controller.lastEntryMode;
  }

  void _setMode(String mode) {
    if (mode == _mode) return;
    setState(() => _mode = mode);
    widget.controller.setLastEntryMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final media = MediaQuery.of(context);
    final available = (media.size.height - media.padding.top - insets).clamp(
      0.0,
      double.infinity,
    );
    final preferred = _mode == 'quick' ? 660.0 : 610.0;
    final height = preferred.clamp(
      0.0,
      insets > 0 ? available : available * 0.85,
    );
    final compact = height < 400;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SizedBox(
        height: height,
        child: Material(
          color: AppColors.paper,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          child: Column(
            children: [
              if (!compact) ...[
                const SizedBox(height: 10),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.lineStrong,
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ],
              Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  compact ? 0 : 12,
                  10,
                  compact ? 0 : 8,
                ),
                child: Row(
                  children: [
                    Text(
                      '记一笔',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 20),
                      tooltip: '关闭',
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, compact ? 0 : 10),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: AppColors.paperDeep,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ModeTab(
                          label: '一句话',
                          selected: _mode == 'quick',
                          onTap: () => _setMode('quick'),
                        ),
                      ),
                      Expanded(
                        child: _ModeTab(
                          label: '详细记',
                          selected: _mode == 'detailed',
                          onTap: () => _setMode('detailed'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: _mode == 'quick'
                    ? SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
                        child: QuickEntry(
                          controller: widget.controller,
                          autofocus: false,
                          showDetailedAction: false,
                          onSaved: () => Navigator.of(context).pop(),
                        ),
                      )
                    : DetailedEntryFlow(
                        controller: widget.controller,
                        onSaved: () => Navigator.of(context).pop(),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        constraints: const BoxConstraints(minHeight: 48),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.card : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? AppColors.ink : AppColors.muted,
          ),
        ),
      ),
    );
  }
}

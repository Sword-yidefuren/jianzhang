import 'package:flutter/material.dart';

import '../theme.dart';

/// 可折叠的思考过程展示条（默认收起）。
class ReasoningPanel extends StatefulWidget {
  const ReasoningPanel({super.key, required this.text});

  final String text;

  @override
  State<ReasoningPanel> createState() => _ReasoningPanelState();
}

class _ReasoningPanelState extends State<ReasoningPanel> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final trimmed = widget.text.trim();
    if (trimmed.isEmpty) return const SizedBox.shrink();

    return Container(
      decoration: BoxDecoration(
        color: AppColors.paperDeep,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: const Key('assistant-reasoning-toggle'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                children: [
                  Icon(
                    Icons.psychology_outlined,
                    size: 15,
                    color: AppColors.muted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '思考过程',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: AppColors.muted,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            Divider(height: 1, color: AppColors.line),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(10),
                child: Text(
                  trimmed,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// AI 回复后的上下文追问建议标签。
class FollowUpChips extends StatelessWidget {
  const FollowUpChips({super.key, required this.items, required this.onTap});

  final List<String> items;
  final void Function(String prompt) onTap;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, right: 20),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (var i = 0; i < items.length; i++)
            ActionChip(
              key: Key('assistant-followup-$i'),
              label: Text(
                items[i],
                style: const TextStyle(fontSize: 12),
              ),
              visualDensity: VisualDensity.compact,
              onPressed: () => onTap(items[i]),
            ),
        ],
      ),
    );
  }
}

/// 长按消息弹出的操作菜单（复制 / 重新生成 / 编辑重发）。
Future<void> showAssistantMessageActions(
  BuildContext context, {
  required VoidCallback onCopy,
  VoidCallback? onRegenerate,
  VoidCallback? onEdit,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.lineStrong.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(height: 6),
          ListTile(
            key: const Key('msg-action-copy'),
            leading: Icon(Icons.copy_rounded, size: 20, color: AppColors.ink),
            title: Text(
              '复制',
              style: TextStyle(fontSize: 14.5, color: AppColors.ink),
            ),
            onTap: () {
              Navigator.of(sheetCtx).pop();
              onCopy();
            },
          ),
          if (onRegenerate != null)
            ListTile(
              key: const Key('msg-action-regenerate'),
              leading: Icon(
                Icons.refresh_rounded,
                size: 20,
                color: AppColors.ink,
              ),
              title: Text(
                '重新生成',
                style: TextStyle(fontSize: 14.5, color: AppColors.ink),
              ),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                onRegenerate();
              },
            ),
          if (onEdit != null)
            ListTile(
              key: const Key('msg-action-edit'),
              leading: Icon(
                Icons.edit_outlined,
                size: 20,
                color: AppColors.ink,
              ),
              title: Text(
                '编辑重发',
                style: TextStyle(fontSize: 14.5, color: AppColors.ink),
              ),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                onEdit();
              },
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

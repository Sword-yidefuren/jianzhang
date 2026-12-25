import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../domain/categories.dart';
import '../../state/ledger_controller.dart';
import '../pages/import_page.dart';
import '../theme.dart';
import '../widgets/components.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.controller});

  final LedgerController controller;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _exporting = false;

  Future<void> _exportCsv() async {
    if (_exporting) return;
    final entries = widget.controller.store.allEntries();
    if (entries.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('还没有账目可以导出')));
      return;
    }
    setState(() => _exporting = true);
    try {
      final rows = <List<dynamic>>[
        ['日期', '类型', '分类', '金额(元)', '账户', '商家', '备注', '来源', '交易单号'],
        for (final entry in entries)
          [
            csvTimestamp(entry.occurredAt),
            entry.direction.label,
            entry.category,
            (entry.amountCents / 100).toStringAsFixed(2),
            entry.account,
            entry.merchant,
            entry.note,
            entry.sourceLabel,
            entry.externalId ?? '',
          ],
      ];
      final csvText = Csv(
        fieldDelimiter: ',',
        lineDelimiter: '\n',
        addBom: true,
      ).encode(rows);
      final bytes = Uint8List.fromList(utf8.encode(csvText));
      final uri = await FilePicker.saveFile(
        dialogTitle: '导出账目 CSV',
        fileName: '简账-${compactDate(DateTime.now())}.csv',
        bytes: bytes,
        mimeType: 'text/csv',
      );
      if (!mounted) return;
      if (uri != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('已导出 ${entries.length} 笔账目')));
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('导出失败：$error')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _clearAll() async {
    final confirmed = await showConfirmDialog(
      context,
      title: '清空所有账目？',
      message: '共 ${widget.controller.totalCount} 笔，删除后无法恢复。建议先导出 CSV。',
      confirmLabel: '全部删除',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    widget.controller.clearAll();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('账本已清空')));
  }

  Future<void> _chooseTheme() async {
    final controller = widget.controller;
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('外观'),
        children: [
          for (final item in const [
            ('system', '跟随系统'),
            ('light', '浅色'),
            ('dark', '深色'),
          ])
            ListTile(
              title: Text(item.$2),
              trailing: controller.themeMode == item.$1
                  ? const Icon(Icons.check_rounded, size: 18)
                  : null,
              onTap: () => Navigator.of(context).pop(item.$1),
            ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    controller.setThemeMode(selected);
  }

  Future<void> _editSalary() async {
    final controller = widget.controller;
    final amount = TextEditingController(
      text: controller.salaryCents > 0
          ? Money.inputValue(controller.salaryCents)
          : '',
    );
    var enabled = controller.salaryEnabled;
    String? error;
    var resultCents = controller.salaryCents;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('固定月收入'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(child: Text('每月自动计入收入')),
                  Switch(
                    value: enabled,
                    onChanged: (value) => setDialogState(() {
                      enabled = value;
                      error = null;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: amount,
                enabled: enabled,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  prefixText: '¥ ',
                  labelText: '月收入',
                  errorText: error,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '开启后每月 1 号自动生成一笔“工资”收入；关闭后不再新增，已生成的收入不会删除。',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.55,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                if (enabled) {
                  final cents = Money.tryParseToCents(amount.text.trim());
                  if (cents == null || cents <= 0) {
                    setDialogState(() => error = '请输入大于 0 的金额');
                    return;
                  }
                  resultCents = cents;
                }
                Navigator.of(context).pop(true);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 400), amount.dispose);
    if (saved != true || !mounted) return;
    controller.saveSalarySettings(enabled: enabled, cents: resultCents);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(enabled ? '固定收入已开启' : '固定收入已关闭')));
  }

  void _showSyncExplanation() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('为什么不能自动同步？'),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '微信/支付宝没有开放个人流水接口，第三方 App 拿不到实时账单。',
                style: TextStyle(fontSize: 13, height: 1.65),
              ),
              SizedBox(height: 10),
              Text(
                '可以从微信或支付宝导出官方账单文件，再导入本账本。',
                style: TextStyle(fontSize: 13, height: 1.65),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  void _showPrivacy() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('隐私与数据'),
        content: const SingleChildScrollView(
          child: Text(
            '账目和导入文件在本机处理，账本保存在这台设备。卸载或清除应用数据可能丢失账目，建议定期导出备份。\n\n'
            '语音输入使用设备提供的识别服务。本机识别是否可用取决于设备和语言包；选择系统识别时，服务可能联网处理音频，请留意录音时显示的识别模式。\n\n'
            '导出的文件由你选择保存位置，请自行保管，分享后接收方可以读取其中的账目。',
            style: TextStyle(fontSize: 14, height: 1.6),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return PageScrollBody(
      children: [
        const PageHeader(title: '设置'),
        const SizedBox(height: 22),
        SectionCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _SettingRow(
                icon: Icons.dark_mode_outlined,
                title: '外观',
                subtitle: switch (controller.themeMode) {
                  'dark' => '深色',
                  'light' => '浅色',
                  _ => '跟随系统',
                },
                onTap: _chooseTheme,
              ),
              const Divider(height: 1, indent: 66),
              _SettingRow(
                icon: Icons.account_balance_wallet_outlined,
                title: '固定月收入',
                subtitle: controller.salaryEnabled
                    ? '每月 1 号自动计入 ${controller.amountsHidden ? '••••' : Money.format(controller.salaryCents)}'
                    : '未开启，收入手动记录',
                onTap: _editSalary,
              ),
              const Divider(height: 1, indent: 66),
              _SettingRow(
                icon: Icons.file_download_outlined,
                title: '导入微信 / 支付宝账单',
                subtitle: '官方 CSV / Excel，自动分类与去重',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (context) => ImportPage(controller: controller),
                  ),
                ),
              ),
              const Divider(height: 1, indent: 66),
              _SettingRow(
                icon: Icons.table_view_outlined,
                title: '导出账目 CSV',
                subtitle: _exporting
                    ? '正在准备文件…'
                    : '${controller.totalCount} 笔，可用 Excel 打开',
                onTap: _exporting ? null : _exportCsv,
                trailing: _exporting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
              ),
              const Divider(height: 1, indent: 66),
              _SettingRow(
                icon: Icons.sync_disabled_rounded,
                title: '为什么不能实时同步？',
                onTap: _showSyncExplanation,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _SettingRow(
                icon: Icons.storage_rounded,
                title: '本地存储',
                subtitle: '${controller.totalCount} 笔，只在这台设备',
              ),
              const Divider(height: 1, indent: 66),
              _SettingRow(
                icon: Icons.delete_outline_rounded,
                title: '清空所有账目',
                destructive: true,
                onTap: _clearAll,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          padding: EdgeInsets.zero,
          child: _SettingRow(
            icon: Icons.info_outline_rounded,
            title: '隐私与数据',
            subtitle: '简账 1.7.0',
            onTap: _showPrivacy,
          ),
        ),
      ],
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppColors.expense : AppColors.ink;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: destructive
                    ? AppColors.expenseSoft
                    : AppColors.paperDeep,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                size: 18,
                color: destructive ? AppColors.expense : AppColors.muted,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            trailing ??
                (onTap == null
                    ? const SizedBox.shrink()
                    : Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppColors.faint,
                      )),
          ],
        ),
      ),
    );
  }
}

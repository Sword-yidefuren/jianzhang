import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/ledger_store.dart';
import '../../domain/categories.dart';
import '../../state/ledger_controller.dart';
import '../pages/ai_settings_page.dart';
import '../pages/import_page.dart';
import '../pages/theme_picker_page.dart';
import '../theme.dart';
import '../widgets/components.dart';
import '../widgets/privacy_unlock.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.controller});

  final LedgerController controller;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _exporting = false;
  bool _backingUp = false;
  bool _restoring = false;

  Future<void> _backupLedger() async {
    if (_backingUp || _restoring) return;
    final allowed = await verifyForHiddenSensitiveAction(
      context,
      widget.controller,
      reason: '验证身份以备份整本账本',
    );
    if (!allowed || !mounted) return;
    setState(() => _backingUp = true);
    File? tempFile;
    try {
      final tempDir = await getTemporaryDirectory();
      final tempPath = p.join(
        tempDir.path,
        'jianzhang-backup-${DateTime.now().millisecondsSinceEpoch}.sqlite',
      );
      tempFile = File(tempPath);
      widget.controller.store.backupTo(tempPath);
      final bytes = await tempFile.readAsBytes();
      final count = widget.controller.totalCount;
      final uri = await FilePicker.saveFile(
        dialogTitle: '保存简账备份',
        fileName: '简账备份-${compactDate(DateTime.now())}.sqlite',
        bytes: bytes,
        mimeType: 'application/octet-stream',
      );
      if (!mounted) return;
      if (uri != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('已备份 $count 笔账目与设置')));
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('备份失败：$error')));
    } finally {
      try {
        if (tempFile != null && tempFile.existsSync()) {
          tempFile.deleteSync();
        }
      } catch (_) {}
      if (mounted) setState(() => _backingUp = false);
    }
  }

  Future<void> _restoreLedger() async {
    if (_backingUp || _restoring) return;
    final allowed = await verifyForHiddenSensitiveAction(
      context,
      widget.controller,
      reason: '验证身份以从备份恢复账本',
    );
    if (!allowed || !mounted) return;
    setState(() => _restoring = true);
    File? tempFile;
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: '选择简账备份',
        type: FileType.any,
      );
      if (files.isEmpty) return;
      final bytes = await files.first.readAsBytes();
      final tempDir = await getTemporaryDirectory();
      final tempPath = p.join(
        tempDir.path,
        'jianzhang-restore-${DateTime.now().millisecondsSinceEpoch}.sqlite',
      );
      tempFile = File(tempPath);
      await tempFile.writeAsBytes(bytes, flush: true);

      final info = LedgerStore.inspectBackup(tempPath);
      if (!mounted) return;
      final range = info.first != null && info.last != null
          ? '（${compactDate(info.first!)} 至 ${compactDate(info.last!)}）'
          : '';
      final confirmed = await showConfirmDialog(
        context,
        title: '用备份替换当前账本？',
        message:
            '备份里有 ${info.entryCount} 笔$range，当前 ${widget.controller.totalCount} 笔会被替换，替换前会自动在本机另存一份。',
        confirmLabel: '确认恢复',
        destructive: true,
      );
      if (!confirmed || !mounted) return;

      final store = widget.controller.store;
      if (store.databasePath != ':memory:') {
        final backupDir = Directory(
          p.join(p.dirname(store.databasePath), 'backups'),
        );
        if (!backupDir.existsSync()) {
          backupDir.createSync(recursive: true);
        }
        final preRestorePath = p.join(
          backupDir.path,
          'pre-restore-${DateTime.now().millisecondsSinceEpoch}.sqlite',
        );
        store.backupTo(preRestorePath);
        final existing = backupDir
            .listSync()
            .whereType<File>()
            .where((file) {
              final name = p.basename(file.path);
              return name.startsWith('pre-restore-') &&
                  name.endsWith('.sqlite');
            })
            .toList()
          ..sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
        while (existing.length > 3) {
          final oldest = existing.removeAt(0);
          try {
            oldest.deleteSync();
          } catch (_) {}
        }
      }

      store.restoreFrom(
        tempPath,
        keepSettingKeys: {
          'privacy.amountsHidden',
          ...LedgerController.aiSettingKeys,
        },
      );
      widget.controller.reloadAfterRestore();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已恢复 ${info.entryCount} 笔账目')));
    } on FormatException {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('这不是简账备份文件')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('恢复失败：$error')));
    } finally {
      try {
        if (tempFile != null && tempFile.existsSync()) {
          tempFile.deleteSync();
        }
      } catch (_) {}
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _exportCsv() async {
    if (_exporting) return;
    final allowed = await verifyForHiddenSensitiveAction(
      context,
      widget.controller,
      reason: '验证身份以导出账目 CSV',
    );
    if (!allowed || !mounted) return;
    final entries = widget.controller.store.allEntries();
    if (entries.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('还没有账目可以导出')));
      return;
    }
    final rawRows = entries
        .map(
          (entry) => <Object>[
            entry.occurredAt,
            entry.direction.label,
            entry.category,
            entry.amountCents,
            entry.account,
            entry.merchant,
            entry.note,
            entry.sourceLabel,
            entry.externalId ?? '',
          ],
        )
        .toList(growable: false);
    final entryCount = rawRows.length;
    setState(() => _exporting = true);
    try {
      final bytes = await Isolate.run(() {
        final rows = <List<dynamic>>[
          ['日期', '类型', '分类', '金额(元)', '账户', '商家', '备注', '来源', '交易单号'],
          for (final r in rawRows)
            [
              csvTimestamp(r[0] as DateTime),
              r[1] as String,
              r[2] as String,
              ((r[3] as int) / 100).toStringAsFixed(2),
              r[4] as String,
              r[5] as String,
              r[6] as String,
              r[7] as String,
              r[8] as String,
            ],
        ];
        final csvText = Csv(
          fieldDelimiter: ',',
          lineDelimiter: '\n',
          addBom: true,
        ).encode(rows);
        return Uint8List.fromList(utf8.encode(csvText));
      });
      final uri = await FilePicker.saveFile(
        dialogTitle: '导出账目 CSV',
        fileName: '简账-${compactDate(DateTime.now())}.csv',
        bytes: bytes,
        mimeType: 'text/csv',
      );
      if (!mounted) return;
      if (uri != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('已导出 $entryCount 笔账目')));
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
    final allowed = await verifyForHiddenSensitiveAction(
      context,
      widget.controller,
      reason: '验证身份以清空所有账目',
    );
    if (!allowed || !mounted) return;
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
    final allowed = await verifyForHiddenSensitiveAction(
      context,
      controller,
      reason: '验证身份以修改固定月收入',
    );
    if (!allowed || !mounted) return;
    final result = await showDialog<({bool enabled, int cents})>(
      context: context,
      builder: (dialogContext) => _SalaryDialog(
        initialEnabled: controller.salaryEnabled,
        initialCents: controller.salaryCents,
      ),
    );
    if (result == null || !mounted) return;
    controller.saveSalarySettings(
      enabled: result.enabled,
      cents: result.cents,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result.enabled ? '固定收入已开启' : '固定收入已关闭')),
    );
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
            '账目和导入文件在本机处理，账本保存在这台设备。本应用已关闭 Android 系统自动云备份，本地账本不会随系统备份上传；换机或重装前请使用「备份整本账本」。\n\n'
            '如你主动开启「AI 小助手」并填写自己的 API Key，仅在你发问或发送截图时，才会按需把相关汇总/账目或图片发送到你配置的接口服务；API Key 保存在本机独立凭据文件中，不会写入 .sqlite 备份。开启「脱敏模式」后不会发送具体商家名与备注。关闭 AI 或开启「隐藏金额」时不会发出任何请求。\n\n'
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
                icon: Icons.palette_outlined,
                title: '主题配色',
                subtitle: themeColorDisplayName(controller.themeColorId),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.lineStrong),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: AppColors.faint,
                    ),
                  ],
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (context) =>
                          ThemePickerPage(controller: controller),
                    ),
                  );
                },
              ),
              const Divider(height: 1, indent: 66),
              _SettingRow(
                icon: Icons.auto_awesome_outlined,
                title: 'AI 小助手',
                subtitle: controller.aiReady
                    ? '${controller.aiConfig.providerLabel} · 已开启'
                    : (controller.aiConfig.apiKey.trim().isNotEmpty
                          ? '已配置 · 未开启'
                          : '未配置，当前使用本机规则'),
                onTap: () async {
                  final allowed = await verifyForHiddenSensitiveAction(
                    context,
                    controller,
                    reason: '验证身份以打开 AI 小助手设置',
                  );
                  if (!allowed || !context.mounted) return;
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (context) =>
                          AiSettingsPage(controller: controller),
                    ),
                  );
                },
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
                onTap: () async {
                  final allowed = await verifyForHiddenSensitiveAction(
                    context,
                    controller,
                    reason: '验证身份以导入微信或支付宝账单',
                  );
                  if (!allowed || !context.mounted) return;
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (context) => ImportPage(controller: controller),
                    ),
                  );
                },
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
                icon: Icons.backup_outlined,
                title: '备份整本账本',
                subtitle: _backingUp
                    ? '正在准备备份…'
                    : '账目 + 全部设置，换手机/重装时恢复',
                onTap: _backingUp || _restoring ? null : _backupLedger,
                trailing: _backingUp
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
              ),
              const Divider(height: 1, indent: 66),
              _SettingRow(
                icon: Icons.restore_outlined,
                title: '从备份恢复',
                subtitle: _restoring
                    ? '正在处理备份…'
                    : '用备份文件替换当前账本与设置',
                onTap: _backingUp || _restoring ? null : _restoreLedger,
                trailing: _restoring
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
            subtitle: '简账 1.10.0',
            onTap: _showPrivacy,
          ),
        ),
      ],
    );
  }
}

class _SalaryDialog extends StatefulWidget {
  const _SalaryDialog({
    required this.initialEnabled,
    required this.initialCents,
  });

  final bool initialEnabled;
  final int initialCents;

  @override
  State<_SalaryDialog> createState() => _SalaryDialogState();
}

class _SalaryDialogState extends State<_SalaryDialog> {
  late final TextEditingController _amountController;
  late bool _enabled;
  String? _error;

  @override
  void initState() {
    super.initState();
    _enabled = widget.initialEnabled;
    _amountController = TextEditingController(
      text: widget.initialCents > 0
          ? Money.inputValue(widget.initialCents)
          : '',
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('固定月收入'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: Text('每月自动计入收入')),
              Switch(
                value: _enabled,
                onChanged: (value) => setState(() {
                  _enabled = value;
                  _error = null;
                }),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _amountController,
            enabled: _enabled,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              prefixText: '¥ ',
              labelText: '月收入',
              errorText: _error,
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
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            var cents = widget.initialCents;
            if (_enabled) {
              final parsed = Money.tryParseToCents(
                _amountController.text.trim(),
              );
              if (parsed == null || parsed <= 0) {
                setState(() => _error = '请输入大于 0 的金额');
                return;
              }
              cents = parsed;
            }
            Navigator.of(context).pop((enabled: _enabled, cents: cents));
          },
          child: const Text('保存'),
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

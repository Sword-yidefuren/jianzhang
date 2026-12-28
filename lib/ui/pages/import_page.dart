import 'dart:isolate';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/money.dart';
import '../../domain/bill_importer.dart';
import '../../state/ledger_controller.dart';
import '../theme.dart';
import '../widgets/components.dart';
import '../widgets/privacy_unlock.dart';

class ImportPage extends StatefulWidget {
  const ImportPage({super.key, required this.controller});

  final LedgerController controller;

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  final List<BillParseResult> _results = [];
  final List<String> _errors = [];
  final Set<int> _includedPossible = {};
  ImportPlan? _plan;
  bool _picking = false;
  bool _importing = false;

  Future<void> _pickFiles() async {
    final allowed = await verifyForHiddenSensitiveAction(
      context,
      widget.controller,
      reason: '验证身份以导入账单',
    );
    if (!allowed || !mounted) return;
    setState(() {
      _picking = true;
      _errors.clear();
    });
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: '选择账单文件',
        type: FileType.custom,
        allowedExtensions: const ['csv', 'txt', 'xlsx'],
      );
      if (files.isEmpty) {
        if (mounted) setState(() => _picking = false);
        return;
      }
      final results = <BillParseResult>[];
      final errors = <String>[];
      for (final file in files) {
        try {
          final bytes = await file.readAsBytes();
          final fileName = file.name;
          results.add(
            await Isolate.run(
              () => BillImporter.parseBytes(bytes, fileName: fileName),
            ),
          );
        } on BillImportException catch (error) {
          errors.add('${file.name}：${error.message}');
        } on PlatformException catch (error) {
          errors.add('${file.name}：读取失败（${error.message ?? '系统限制'}）');
        } catch (error) {
          errors.add('${file.name}：读取失败（$error）');
        }
      }
      if (!mounted) return;
      setState(() {
        _results
          ..clear()
          ..addAll(results);
        _includedPossible.clear();
        _errors.addAll(errors);
        _plan = _results.isEmpty
            ? null
            : widget.controller.buildImportPlan(_results);
        _picking = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errors.add('打开文件选择器失败：$error');
        _picking = false;
      });
    }
  }

  Future<void> _import() async {
    final plan = _plan;
    if (plan == null || _importing) return;
    final selectedEntries = plan.entriesToImport(
      includePossibleIndices: _includedPossible,
    );
    if (selectedEntries.isEmpty) return;
    final skippedPossible =
        plan.possibleDuplicates.length - _includedPossible.length;
    setState(() => _importing = true);
    final result = widget.controller.importPlan(
      plan,
      includePossibleIndices: _includedPossible,
    );
    if (!mounted) return;
    setState(() => _importing = false);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('导入完成'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('新增 ${result.inserted} 笔账目。'),
            if (plan.duplicateCount > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('另有 ${plan.duplicateCount} 笔之前已经导入过，已自动跳过。'),
              ),
            if (skippedPossible > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('另有 $skippedPossible 笔疑似与手记重复，已按选择跳过。'),
              ),
            if (plan.skippedRows > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('账单里 ${plan.skippedRows} 行不计收支或已关闭，没有导入。'),
              ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    final hidden = widget.controller.amountsHidden;
    final importCount = plan == null
        ? 0
        : plan.entriesToImport(includePossibleIndices: _includedPossible).length;
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width < 600 ? 20.0 : 36.0;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.paper,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: const Text(
          '导入账单',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        centerTitle: false,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: EdgeInsets.fromLTRB(horizontal, 8, horizontal, 36),
            children: [
              const _HowToCard(),
              const SizedBox(height: 16),
              _PickerCard(
                picking: _picking,
                hasResults: _results.isNotEmpty,
                onTap: _picking ? null : _pickFiles,
              ),
              if (_errors.isNotEmpty) ...[
                const SizedBox(height: 14),
                for (final error in _errors)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.expenseSoft,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.expense.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 17,
                          color: AppColors.expense,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            error,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.expense,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              if (_results.isNotEmpty && plan != null) ...[
                const SizedBox(height: 18),
                for (final result in _results) ...[
                  _FileResultCard(result: result, hidden: hidden),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 6),
                _PlanCard(
                  plan: plan,
                  includedPossible: _includedPossible,
                  hidden: hidden,
                ),
                if (plan.possibleDuplicates.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _PossibleDuplicatesCard(
                    duplicates: plan.possibleDuplicates,
                    included: _includedPossible,
                    hidden: hidden,
                    onToggle: (index, checked) {
                      setState(() {
                        if (checked) {
                          _includedPossible.add(index);
                        } else {
                          _includedPossible.remove(index);
                        }
                      });
                    },
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: importCount == 0 || _importing ? null : _import,
                    icon: _importing
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.onPanel,
                            ),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: Text(
                      importCount == 0 ? '没有新账目可导入' : '导入 $importCount 笔',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    '导入后仍可在明细里修改分类或删除',
                    style: TextStyle(fontSize: 12, color: AppColors.faint),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HowToCard extends StatelessWidget {
  const _HowToCard();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        title: const Text(
          '如何导出账单',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: const Border(),
        collapsedShape: const Border(),
        expansionAnimationStyle: const AnimationStyle(
          duration: Duration(milliseconds: 160),
          reverseDuration: Duration(milliseconds: 160),
        ),
        children: const [
          _Step(
            number: '01',
            title: '微信支付',
            detail: '我 → 服务 → 钱包 → 账单 → 常见问题 → 下载账单，选择“用于个人对账”。',
          ),
          SizedBox(height: 12),
          _Step(
            number: '02',
            title: '支付宝',
            detail: '我的 → 账单 → 右上角更多 → 开具交易流水证明；或在电脑端下载余额收支明细。',
          ),
          SizedBox(height: 12),
          _Step(
            number: '03',
            title: '解压得到 CSV 或 Excel',
            detail: '微信账单是加密 ZIP，先用邮件里的解压码在系统里解压，再来这里选 CSV 或 .xlsx。',
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.detail,
  });

  final String number;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.paperDeep,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            number,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.6,
              color: AppColors.muted,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                detail,
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.muted,
                  height: 1.55,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PickerCard extends StatelessWidget {
  const _PickerCard({
    required this.picking,
    required this.hasResults,
    required this.onTap,
  });

  final bool picking;
  final bool hasResults;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.lineStrong),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
          child: Column(
            children: [
              Icon(
                Icons.upload_file_rounded,
                size: 24,
                color: AppColors.accent,
              ),
              const SizedBox(height: 12),
              Text(
                picking
                    ? '正在读取…'
                    : hasResults
                    ? '重新选择账单'
                    : '选择账单文件',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '微信 / 支付宝账单或简账导出的 CSV / Excel',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileResultCard extends StatelessWidget {
  const _FileResultCard({required this.result, required this.hidden});

  final BillParseResult result;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SoftTag(
                label: result.source.label,
                color: AppColors.accent,
                background: AppColors.accentSoft,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  result.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text(
                '${result.importableCount} 笔',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  hidden
                      ? '支出 ••••'
                      : '支出 ${Money.format(result.expenseCents)}',
                  style: TextStyle(fontSize: 12, color: AppColors.ink),
                ),
              ),
              Expanded(
                child: Text(
                  hidden
                      ? '收入 ••••'
                      : '收入 ${Money.format(result.incomeCents)}',
                  style: TextStyle(fontSize: 12, color: AppColors.income),
                ),
              ),
              if (result.skippedRows > 0)
                Text(
                  '跳过 ${result.skippedRows} 行',
                  style: TextStyle(fontSize: 12, color: AppColors.faint),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.includedPossible,
    required this.hidden,
  });

  final ImportPlan plan;
  final Set<int> includedPossible;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final importCount = plan
        .entriesToImport(includePossibleIndices: includedPossible)
        .length;
    final expenseCents = plan.expenseCentsWith(includedPossible);
    final incomeCents = plan.incomeCentsWith(includedPossible);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.paperDeep,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '导入预览',
            style: TextStyle(
              fontSize: 12,
              letterSpacing: 1.6,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$importCount',
                style: AppTheme.numeric(size: 34, color: AppColors.ink),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: EdgeInsets.only(bottom: 5),
                child: Text(
                  '笔可导入',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
              const Spacer(),
              if (plan.duplicateCount > 0)
                Text(
                  '重复 ${plan.duplicateCount} 笔',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Container(height: 1, color: AppColors.line),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _PlanMetric(
                  label: '支出',
                  value: hidden ? '••••' : Money.format(expenseCents),
                  color: AppColors.ink,
                ),
              ),
              Expanded(
                child: _PlanMetric(
                  label: '收入',
                  value: hidden ? '••••' : Money.format(incomeCents),
                  color: AppColors.income,
                ),
              ),
              Expanded(
                child: _PlanMetric(
                  label: '跳过行',
                  value: '${plan.skippedRows}',
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PossibleDuplicatesCard extends StatelessWidget {
  const _PossibleDuplicatesCard({
    required this.duplicates,
    required this.included,
    required this.hidden,
    required this.onToggle,
  });

  final List<PossibleManualDuplicate> duplicates;
  final Set<int> included;
  final bool hidden;
  final void Function(int index, bool checked) onToggle;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      key: const Key('import-possible-dups-card'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '疑似已手记 · ${duplicates.length} 笔（默认跳过）',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '同金额、同账户且日期在前后 1 天内；如确认是不同消费，可勾选一并导入。',
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: AppColors.muted,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < duplicates.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            InkWell(
              onTap: () => onToggle(i, !included.contains(i)),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: included.contains(i),
                      visualDensity: VisualDensity.compact,
                      onChanged: (value) => onToggle(i, value ?? false),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  duplicates[i].imported.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                hidden
                                    ? '••••'
                                    : Money.format(
                                        duplicates[i].imported.amountCents,
                                      ),
                                style: AppTheme.numeric(
                                  size: 13,
                                  weight: FontWeight.w600,
                                  color: AppColors.ink,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '账单：${duplicates[i].imported.occurredAt.month}月${duplicates[i].imported.occurredAt.day}日 · ${duplicates[i].imported.account}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.muted,
                            ),
                          ),
                          Text(
                            hidden
                                ? '已有手记（已隐藏）'
                                : '已有手记：${duplicates[i].existing.title} · ${duplicates[i].existing.occurredAt.month}月${duplicates[i].existing.occurredAt.day}日 · ${duplicates[i].existing.account}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.faint,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PlanMetric extends StatelessWidget {
  const _PlanMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 5),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: AppTheme.numeric(size: 14, color: color)),
        ),
      ],
    );
  }
}

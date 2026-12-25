import 'package:flutter/material.dart';

import '../../state/ledger_controller.dart';
import '../../state/privacy_lock_service.dart';

/// 请求解锁并恢复显示金额。
///
/// - 优先调用系统生物识别或锁屏密码（指纹 / 人脸 / PIN / 图案 / 密码）。
/// - 用户取消或验证失败时保持隐藏，不弹出降级弹窗。
/// - 系统锁定次数过多时提示稍后再试并保持隐藏。
/// - 仅当设备未启用或不支持系统锁屏验证时，才弹出确认弹窗作为兜底。
Future<bool> requestUnlockAmounts(
  BuildContext context,
  LedgerController controller, {
  PrivacyLockService? service,
}) async {
  if (!controller.amountsHidden) return true;

  final outcome = await (service ?? PrivacyLockService.shared)
      .verifyToShowAmounts();
  if (!context.mounted) return false;

  switch (outcome) {
    case PrivacyAuthOutcome.authenticated:
      controller.setAmountsHidden(false);
      return true;
    case PrivacyAuthOutcome.canceled:
      return false;
    case PrivacyAuthOutcome.lockedOut:
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('验证尝试次数过多，请稍后再试')),
        );
      return false;
    case PrivacyAuthOutcome.unavailable:
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('恢复显示金额？'),
          content: const Text('当前设备未启用系统指纹或锁屏密码，确认直接显示金额？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('保持隐藏'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('显示金额'),
            ),
          ],
        ),
      );
      if (confirmed == true) {
        controller.setAmountsHidden(false);
        return true;
      }
      return false;
  }
}

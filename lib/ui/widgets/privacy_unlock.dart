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

/// 当金额处于隐藏状态时，拦截并验证单次敏感操作（如打开预填金额的编辑框、导出明文）。
///
/// 验证通过仅放行本次操作，不会解除全局 `amountsHidden` 遮蔽状态。
Future<bool> verifyForHiddenSensitiveAction(
  BuildContext context,
  LedgerController controller, {
  PrivacyLockService? service,
  String reason = '当前金额已隐藏，请先验证身份后继续',
}) async {
  if (!controller.amountsHidden) return true;

  final outcome = await (service ?? PrivacyLockService.shared)
      .verifyToShowAmounts(localizedReason: reason);
  if (!context.mounted) return false;

  switch (outcome) {
    case PrivacyAuthOutcome.authenticated:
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
          title: const Text('确认继续操作？'),
          content: const Text('当前金额已隐藏，且设备未启用系统指纹或锁屏密码。确认继续查看或导出相关金额？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('继续'),
            ),
          ],
        ),
      );
      return confirmed == true;
  }
}

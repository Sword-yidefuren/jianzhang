import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// 系统身份验证结果。
enum PrivacyAuthOutcome {
  /// 验证通过。
  authenticated,

  /// 用户取消、超时或当前已在验证中，保持隐藏且不弹出降级弹窗。
  canceled,

  /// 验证失败次数过多，已被系统暂时锁定。
  lockedOut,

  /// 设备不支持或未配置指纹 / 锁屏密码。
  unavailable,
}

/// 系统生物识别 / 锁屏密码驱动抽象，便于在测试中替换。
abstract class PrivacyAuthDriver {
  Future<PrivacyAuthOutcome> authenticate({required String localizedReason});
}

/// 基于 `local_auth` 3.x 的默认驱动，支持生物识别与系统锁屏密码/图案回退。
class SystemPrivacyAuthDriver implements PrivacyAuthDriver {
  SystemPrivacyAuthDriver({LocalAuthentication? auth})
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<PrivacyAuthOutcome> authenticate({
    required String localizedReason,
  }) async {
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) return PrivacyAuthOutcome.unavailable;

      final ok = await _auth.authenticate(
        localizedReason: localizedReason,
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
      return ok ? PrivacyAuthOutcome.authenticated : PrivacyAuthOutcome.canceled;
    } on LocalAuthException catch (error) {
      return mapLocalAuthExceptionCode(error.code);
    } on MissingPluginException {
      return PrivacyAuthOutcome.unavailable;
    } on PlatformException catch (error) {
      final code = error.code.toLowerCase();
      if (code.contains('lockedout') || code.contains('lockout')) {
        return PrivacyAuthOutcome.lockedOut;
      }
      if (code.contains('notavailable') ||
          code.contains('passcodenotset') ||
          code.contains('notenrolled') ||
          code.contains('nocredentials')) {
        return PrivacyAuthOutcome.unavailable;
      }
      return PrivacyAuthOutcome.canceled;
    }
  }
}

/// 将 `local_auth` 3.x 异常码映射到统一结果。
PrivacyAuthOutcome mapLocalAuthExceptionCode(LocalAuthExceptionCode code) {
  return switch (code) {
    LocalAuthExceptionCode.temporaryLockout ||
    LocalAuthExceptionCode.biometricLockout => PrivacyAuthOutcome.lockedOut,
    LocalAuthExceptionCode.noCredentialsSet ||
    LocalAuthExceptionCode.noBiometricsEnrolled ||
    LocalAuthExceptionCode.noBiometricHardware ||
    LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable ||
    LocalAuthExceptionCode.uiUnavailable => PrivacyAuthOutcome.unavailable,
    LocalAuthExceptionCode.userCanceled ||
    LocalAuthExceptionCode.timeout ||
    LocalAuthExceptionCode.systemCanceled ||
    LocalAuthExceptionCode.authInProgress ||
    LocalAuthExceptionCode.userRequestedFallback ||
    LocalAuthExceptionCode.deviceError ||
    LocalAuthExceptionCode.unknownError => PrivacyAuthOutcome.canceled,
  };
}

/// 应用级隐私锁验证服务。
class PrivacyLockService {
  PrivacyLockService({PrivacyAuthDriver? driver})
    : _driver = driver ?? SystemPrivacyAuthDriver();

  static PrivacyLockService shared = PrivacyLockService();

  final PrivacyAuthDriver _driver;

  /// 测试时替换驱动。
  static void setDriverForTest(PrivacyAuthDriver driver) {
    shared = PrivacyLockService(driver: driver);
  }

  /// 测试后恢复默认驱动。
  static void resetForTest() {
    shared = PrivacyLockService();
  }

  /// 请求系统验证以恢复显示账本金额，或放行单次受保护操作。
  Future<PrivacyAuthOutcome> verifyToShowAmounts({
    String localizedReason = '验证身份以显示账本金额',
  }) {
    return _driver.authenticate(localizedReason: localizedReason);
  }
}

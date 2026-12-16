import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class WidgetSyncService {
  WidgetSyncService._();
  static final WidgetSyncService instance = WidgetSyncService._();

  static const _channel = MethodChannel('com.mithpoint.mithpoint/widget');

  Future<void> refreshStreakWidget() async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod<void>('refreshStreakWidget');
    } catch (_) {
      // Safe no-op on non-Android or test environments.
    }
  }
}

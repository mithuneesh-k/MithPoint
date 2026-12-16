import 'package:flutter/services.dart';

enum MithPointAppIcon {
  blue('blue', 'Blue (White M)', 'assets/icons/icon_blue.png'),
  white('white', 'White (Blue M)', 'assets/icons/icon_white.png');

  const MithPointAppIcon(this.key, this.label, this.assetPath);
  final String key;
  final String label;
  final String assetPath;
}

class AppIconService {
  AppIconService._();
  static final AppIconService instance = AppIconService._();
  static const _channel = MethodChannel('com.mithpoint.mithpoint/icon');

  Future<MithPointAppIcon> getCurrentIcon() async {
    try {
      final key = await _channel.invokeMethod<String>('getAppIcon');
      return key == 'white' ? MithPointAppIcon.white : MithPointAppIcon.blue;
    } catch (_) {
      return MithPointAppIcon.blue;
    }
  }

  Future<void> setIcon(MithPointAppIcon icon) async {
    try {
      await _channel.invokeMethod('setAppIcon', icon.key);
    } catch (_) {}
  }
}

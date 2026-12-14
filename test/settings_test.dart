import 'package:material_ui/material_ui.dart' show ThemeMode;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hivecast/core/settings.dart';

void main() {
  test('default room follows device until explicitly named; names persist after restart', () async {
    final directory = await Directory.systemTemp.createTemp(
      'hivecast-preferences-',
    );
    final file = File('${directory.path}/preferences.json');
    try {
      final first = await AppSettings.load(file: file);
      first.updateDeviceName('设计工作站');
      expect(first.roomName, '设计工作站的房间');
      first.updateRoomName('设计评审');
      first.updateDeviceName('演示设备');
      expect(first.roomName, '设计评审');
      first.updateThemeMode(ThemeMode.dark);
      await first.flush();
      first.dispose();
      final restored = await AppSettings.load(file: file);
      expect(restored.themeMode, ThemeMode.dark);
      expect(restored.deviceName, '演示设备');
      expect(restored.roomName, '设计评审');
      restored.updateRoomName('');
      expect(restored.roomName, '演示设备的房间');
      await restored.flush();
      restored.dispose();
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('corrupt cache recovers to usable defaults', () async {
    final directory = await Directory.systemTemp.createTemp(
      'hivecast-corrupt-',
    );
    try {
      final file = File('${directory.path}/preferences.json');
      await file.writeAsString('{broken');
      final settings = await AppSettings.load(file: file);
      expect(settings.deviceName, isNotEmpty);
      expect(settings.roomName, endsWith('的房间'));
      expect(settings.error, isNotNull);
      settings.dispose();
    } finally {
      await directory.delete(recursive: true);
    }
  });
}

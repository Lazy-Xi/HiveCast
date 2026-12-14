import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart' show ChangeNotifier, ThemeMode;

import 'app_info.dart';
import 'android_platform.dart';

class AppSettings extends ChangeNotifier {
  AppSettings.memory({String? deviceName, String? roomName})
    : _deviceName =
          deviceName ??
          (Platform.isAndroid ? 'Android' : Platform.localHostname),
      _customRoomName = roomName;
  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;
  void updateThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    _schedule();
  }

  String _deviceName;
  String? _customRoomName;
  File? _file;
  Timer? _timer;
  Future<void> _pending = Future.value();
  String? error;
  String get deviceName => _deviceName;
  bool get hasCustomRoomName => _customRoomName != null;
  String get roomName =>
      _customRoomName ??
      '${_deviceName.isEmpty ? Platform.localHostname : _deviceName}的房间';

  static Future<AppSettings> load({File? file}) async {
    final settings = AppSettings.memory();
    try {
      if (file != null) {
        settings._file = file;
      } else {
        final String root;
        if (Platform.isAndroid) {
          root = (await androidPlatform.invokeMethod<String>(
            'settingsDirectory',
          ))!;
        } else if (Platform.isLinux) {
          root =
              Platform.environment['XDG_CONFIG_HOME'] ??
              '${Platform.environment['HOME']}/.config';
        } else {
          root =
              Platform.environment['APPDATA'] ??
              Platform.environment['LOCALAPPDATA'] ??
              Directory.systemTemp.path;
        }
        settings._file = File('$root/$applicationId/preferences.json');
      }
      if (await settings._file!.exists()) {
        final data = jsonDecode(await settings._file!.readAsString());
        if (data is Map) {
          settings._themeMode = ThemeMode.values.firstWhere(
            (mode) => mode.name == data['themeMode'],
            orElse: () => ThemeMode.system,
          );
          final name = data['deviceName'];
          final room = data['roomName'];
          if (name is String && name.trim().isNotEmpty && name.length <= 32) {
            settings._deviceName = name.trim();
          }
          if (room is String && room.trim().isNotEmpty && room.length <= 64) {
            settings._customRoomName = room.trim();
          }
        }
      }
    } catch (_) {
      settings.error = '未能读取设置，已使用默认值';
    }
    return settings;
  }

  void updateDeviceName(String value) {
    _deviceName = value.trim();
    _schedule();
  }

  void updateRoomName(String value) {
    _customRoomName = value.trim().isEmpty ? null : value.trim();
    _schedule();
  }

  void dismissError() {
    error = null;
    notifyListeners();
  }

  void _schedule() {
    notifyListeners();
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), () => unawaited(flush()));
  }

  Future<void> flush() {
    _timer?.cancel();
    final file = _file;
    if (file == null) return Future.value();
    final contents = jsonEncode({
      'version': 1,
      'themeMode': _themeMode.name,
      'deviceName': _deviceName,
      'roomName': _customRoomName,
    });
    _pending = _pending.then((_) async {
      try {
        await file.parent.create(recursive: true);
        final temporary = File('${file.path}.$pid.tmp');
        await temporary.writeAsString(contents, flush: true);
        await temporary.rename(file.path);
      } catch (_) {
        error = '设置保存失败，请检查应用数据目录权限';
        notifyListeners();
      }
    });
    return _pending;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

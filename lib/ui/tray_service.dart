import 'dart:io';

import 'package:flutter/services.dart';
import 'package:tray_manager/tray_manager.dart' as native;

import '../core/app_info.dart';

class TrayService {
  TrayService({required this.onShow, required this.onExit});
  final void Function() onShow;
  final Future<void> Function() onExit;
  native.TrayIcon? _tray;
  native.Image? _image;
  native.Menu? _menu;
  final List<native.MenuItem> _items = [];
  bool _registered = false;
  bool get available => _registered;
  Future<bool> canHideWindow() async {
    if (!_registered || !Platform.isLinux) return _registered;
    return await const MethodChannel('hivecast/window')
            .invokeMethod<bool>('hasTrayHost') ??
        false;
  }

  String? get identifier => _tray?.identifier;

  void start() {
    try {
      final path =
          '${File(Platform.resolvedExecutable).parent.path}${Platform.pathSeparator}data${Platform.pathSeparator}flutter_assets${Platform.pathSeparator}assets${Platform.pathSeparator}brand${Platform.pathSeparator}hivecast.png';
      _image = native.Image.fromFile(path);
      if (_image == null) throw StateError('无法读取托盘图标');
      _tray = native.TrayIcon.createWithIdentifier(applicationId);
      _menu = native.Menu.create();
      if (_tray == null || _menu == null) throw StateError('无法创建系统托盘');
      _tray!.icon = _image;
      _tray!.setTooltip('HiveCast · 右键退出');
      final show = native.MenuItem.createWithLabelAndType(
        '打开 HiveCast',
        native.MenuItemType.normal,
      )!;
      final quit = native.MenuItem.createWithLabelAndType(
        '退出 HiveCast',
        native.MenuItemType.normal,
      )!;
      _items.addAll([show, quit]);
      show.addListener((event) {
        if (event is native.MenuItemClickedEvent) onShow();
      });
      quit.addListener((event) async {
        if (event is native.MenuItemClickedEvent) await onExit();
      });
      _menu!.addItem(show);
      _menu!.addSeparator();
      _menu!.addItem(quit);
      _tray!.setContextMenu(_menu);
      _tray!.setContextMenuTrigger(native.ContextMenuTrigger.rightClicked);
      _tray!.addListener((event) {
        if (event is native.TrayIconClickedEvent ||
            event is native.TrayIconDoubleClickedEvent) {
          onShow();
        }
      });
      if (!_tray!.setVisible(true)) throw StateError('系统未接受托盘图标');
      _registered = true;
    } catch (_) {
      dispose();
      rethrow;
    }
  }

  void dispose() {
    _registered = false;
    _tray?.setVisible(false);
    _tray?.dispose();
    _tray = null;
    _menu?.dispose();
    _menu = null;
    for (final item in _items) {
      item.dispose();
    }
    _items.clear();
    _image?.dispose();
    _image = null;
  }
}

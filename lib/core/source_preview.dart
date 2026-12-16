import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart';

final _isShareable = DynamicLibrary.executable()
    .lookupFunction<Bool Function(Int64), bool Function(int)>(
      'HiveCastShareableWindow',
    );

bool isShareableWindow(String source) {
  if (!Platform.isWindows) return true;
  final id = int.tryParse(source);
  return id == null || _isShareable(id);
}

Future<int?> ownSourceWindow() async {
  try {
    return await const MethodChannel(
      'hivecast/window',
    ).invokeMethod<int>(Platform.isWindows ? 'getHandle' : 'getSourceWindowId');
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

Future<Uint8List?> nativePreview(String source, bool window) async {
  final id = int.tryParse(source);
  if (id == null) return null;
  if (Platform.isLinux) {
    return const MethodChannel('hivecast/window')
        .invokeMethod<Uint8List>('sourcePreview', {'id': id, 'window': window});
  }
  if (!Platform.isWindows) return null;
  return Isolate.run(() => _capture(id, window));
}

Uint8List? _capture(int id, bool window) {
  final runner = DynamicLibrary.executable();
  final capture = runner
      .lookupFunction<
        Pointer<Uint8> Function(Int64, Bool),
        Pointer<Uint8> Function(int, bool)
      >('HiveCastPreview');
  final release = runner
      .lookupFunction<
        Void Function(Pointer<Uint8>),
        void Function(Pointer<Uint8>)
      >('HiveCastFreePreview');
  final data = capture(id, window);
  if (data == nullptr) return null;
  try {
    final size = ByteData.sublistView(data.asTypedList(6))
        .getUint32(2, Endian.little);
    return Uint8List.fromList(data.asTypedList(size));
  } finally {
    release(data);
  }
}

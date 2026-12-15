import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// Never call getDisplayMedia during preflight. A real capture requires a
/// user gesture, and cancelling the picker does not mean sharing is disabled.
String? checkDisplayCapture() {
  if (!web.window.isSecureContext) return '当前连接不支持屏幕共享';
  try {
    final devices = web.window.navigator.getProperty<JSObject?>(
      'mediaDevices'.toJS,
    );
    final capture = devices?.getProperty<JSAny?>('getDisplayMedia'.toJS);
    if (capture == null || !capture.typeofEquals('function')) {
      return '当前浏览器不支持屏幕共享';
    }
  } catch (_) {
    return '浏览器限制了屏幕共享';
  }

  try {
    final policy =
        web.document.getProperty<JSObject?>('permissionsPolicy'.toJS) ??
        web.document.getProperty<JSObject?>('featurePolicy'.toJS);
    if (policy != null && policy.has('allowsFeature')) {
      const feature = 'display-capture';
      // Some engines report false for every unrecognized directive.
      if (policy.has('features')) {
        final features = policy.callMethod<JSArray<JSString>>('features'.toJS);
        if (!features.toDart.any((value) => value.toDart == feature)) {
          return null;
        }
      }
      if (!policy
          .callMethod<JSBoolean>('allowsFeature'.toJS, feature.toJS)
          .toDart) {
        return '页面权限策略禁止屏幕共享';
      }
    }
  } catch (_) {
    // Permissions Policy introspection is optional.
  }
  return null;
}

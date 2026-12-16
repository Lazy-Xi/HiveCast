import 'package:flutter_test/flutter_test.dart';
import 'package:hivecast/session/media_hub.dart';

void main() {
  test('closing or declining the browser picker is a normal return', () {
    for (final reason in [
      'NotAllowedError: Permission denied',
      'NotAllowedError: Permission dismissed',
      'NotAllowedError: 用户拒绝了请求',
      'AbortError: Screen picker cancelled',
    ]) {
      expect(
        isDisplayPickerCancellation('Unable to getDisplayMedia: $reason'),
        isTrue,
        reason: reason,
      );
    }
  });

  test('policy, OS, activation and capture failures stay visible', () {
    for (final reason in [
      'NotAllowedError: Permission denied by system',
      'NotAllowedError: Permissions policy blocked display-capture',
      'NotReadableError: Failed to start capture',
      'AbortError: Capture failed',
      'InvalidStateError: No transient activation',
    ]) {
      expect(
        isDisplayPickerCancellation('Unable to getDisplayMedia: $reason'),
        isFalse,
        reason: reason,
      );
    }
  });
}

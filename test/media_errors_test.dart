import 'package:flutter_test/flutter_test.dart';
import 'package:hivecast/core/protocol.dart';
import 'package:hivecast/session/media_hub.dart';

void main() {
  test('stopping outgoing sharing preserves the incoming error', () async {
    final hub = MediaHub(
      selfId: 'A',
      send: (_) {},
      changed: () {},
      onCaptureEnded: () {},
    );
    hub.errors[('A', 'B')] = 'send failed';
    hub.errors[('B', 'A')] = 'receive failed';
    await hub.stop();
    expect(hub.errors, {('B', 'A'): 'receive failed'});
    await hub.sync([const Member(id: 'A', name: 'A')]);
    expect(hub.errors, isEmpty);
  });
}

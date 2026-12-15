import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hivecast/core/protocol.dart';
import 'package:hivecast/ui/address_menu.dart';
import 'package:hivecast/ui/style.dart';

void main() {
  for (final count in [3, 10]) {
    testWidgets('address menu edges and scrolling with $count interfaces', (
      t,
    ) async {
      final addresses = List.generate(
        count,
        (i) => LocalAddress('Ethernet $i', '192.168.0.$i'),
      );
      String? chosen;
      await t.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          home: Scaffold(
            body: Center(
              child: PopupMenuButton<String>(
                menuPadding: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                constraints: const BoxConstraints.tightFor(width: 360),
                onSelected: (value) => chosen = value,
                itemBuilder: (_) => [
                  AddressMenu(
                    addresses: addresses,
                    selected: addresses.first.ip,
                    width: 360,
                  ),
                ],
                child: const Text('网卡'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('网卡'));
      await t.pumpAndSettle();
      final bounds = t.getRect(find.byType(AddressMenu));
      final rows = find.byType(RoundedMenuItem<String>);
      final surface = t.widget<Material>(
        find.descendant(of: rows.first, matching: find.byType(Material)).first,
      );
      expect(surface.shape, controlShape);
      expect(surface.clipBehavior, Clip.antiAlias);
      expect(surface.color, lightTheme.colorScheme.primaryContainer);
      final first = t.getRect(rows.first);
      expect(first.top, bounds.top);
      expect(bounds.right - first.right, count > 5 ? AddressMenu.gutter : 0);
      if (count > 5) {
        final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: bounds.center);
        await mouse.moveTo(bounds.center);
        await t.pumpAndSettle();
        Future<void> wheel(double dy) async {
          await t.sendEventToBinding(
            PointerScrollEvent(
              position: bounds.center,
              scrollDelta: Offset(0, dy),
            ),
          );
          await t.pump();
        }

        await wheel(48);
        await t.pump(const Duration(milliseconds: 40));
        final partial = bounds.top - t.getTopLeft(rows.first).dy;
        expect(partial, inExclusiveRange(0, 48));
        await wheel(48);
        await t.pumpAndSettle();
        expect(bounds.top - t.getTopLeft(rows.first).dy, closeTo(96, .01));
        await wheel(48);
        await t.pump(const Duration(milliseconds: 30));
        await wheel(-48);
        await t.pumpAndSettle();
        expect(bounds.top - t.getTopLeft(rows.first).dy, lessThan(96));
        await wheel(1000);
        await t.pumpAndSettle();
        await mouse.removePointer();
      }
      expect(t.getRect(rows.last).bottom, closeTo(bounds.bottom, .01));
      await t.tap(rows.last);
      await t.pumpAndSettle();
      expect(chosen, addresses.last.ip);
    });
  }
}

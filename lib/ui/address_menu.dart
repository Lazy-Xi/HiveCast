import 'package:material_ui/material_ui.dart';

import '../core/protocol.dart';
import 'style.dart';

/// One bounded viewport keeps the scroll thumb outside the menu item ink.
class AddressMenu extends PopupMenuEntry<String> {
  const AddressMenu({
    super.key,
    required this.addresses,
    required this.selected,
    required this.width,
  });
  final List<LocalAddress> addresses;
  final String? selected;
  final double width;
  static const maxRows = 5;
  static const gutter = 14.0;

  @override
  double get height => addresses.length.clamp(0, maxRows) * actionHeight;

  @override
  bool represents(String? value) => addresses.any((a) => a.ip == value);

  @override
  State<AddressMenu> createState() => _AddressMenuState();
}

class _AddressMenuState extends State<AddressMenu> {
  final _scroll = _MenuScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _scroll.reduceMotion = MediaQuery.disableAnimationsOf(context);
    final overflow = widget.addresses.length > AddressMenu.maxRows;
    final stacked =
        widget.width < 280 || MediaQuery.textScalerOf(context).scale(14) > 16;
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: RawScrollbar(
          controller: _scroll,
          thumbVisibility: overflow,
          interactive: true,
          thickness: 6,
          crossAxisMargin: 4,
          mainAxisMargin: 8,
          radius: const Radius.circular(3),
          thumbColor: context.colors.onSurfaceVariant.withValues(alpha: .5),
          child: SingleChildScrollView(
            controller: _scroll,
            child: Padding(
              padding: EdgeInsets.only(
                right: overflow ? AddressMenu.gutter : 0,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final address in widget.addresses)
                    RoundedMenuItem<String>(
                      value: address.ip,
                      selected: address.ip == widget.selected,
                      child: Tooltip(
                        message: address.interfaceName,
                        excludeFromSemantics: true,
                        child: ChoiceMenuLabel(
                          label: address.ip,
                          labelWidth: 128,
                          detail: address.interfaceName,
                          selected: address.ip == widget.selected,
                          stacked: stacked,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Handle wheel input at the scroll position: the viewport ignores child
// pointer events while a driven animation is in progress.
class _MenuScrollController extends ScrollController {
  bool reduceMotion = false;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _MenuScrollPosition(
    physics: physics,
    context: context,
    oldPosition: oldPosition,
    controller: this,
  );
}

class _MenuScrollPosition extends ScrollPositionWithSingleContext {
  _MenuScrollPosition({
    required super.physics,
    required super.context,
    super.oldPosition,
    required this.controller,
  });
  final _MenuScrollController controller;
  double? _target;

  @override
  void pointerScroll(double delta) {
    if (controller.reduceMotion || delta == 0) {
      _target = null;
      super.pointerScroll(delta);
      return;
    }
    final previous = _target ?? pixels;
    final start = (previous - pixels) * delta < 0 ? pixels : previous;
    final next = (start + delta)
        .clamp(minScrollExtent, maxScrollExtent)
        .toDouble();
    if (next == _target) return;
    _target = next;
    animateTo(
      next,
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
    ).whenComplete(() {
      if (_target == next) _target = null;
    });
  }
}

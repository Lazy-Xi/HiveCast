import 'dart:async';

import 'package:flutter/services.dart';

import 'font_ranges.dart';

const _ui = String.fromEnvironment('HIVECAST_UI_HAN');
final _loaded = <int>{};
final webFontFallbacks = [
  if (_ui.isNotEmpty)
    for (var i = firstBlock; i < endBlock; i++) blockFamily(i),
];

// Development builds without build_web.dart already include the full font.
void ensureNameFonts(String text) {
  if (_ui.isEmpty) return;
  for (final c in text.runes) {
    if (c < hanStart || c >= hanEnd || _ui.contains(String.fromCharCode(c))) {
      continue;
    }
    final block = c ~/ blockSize;
    if (_loaded.add(block)) unawaited(_load(block));
  }
}

Future<void> _load(int block) async {
  final family = blockFamily(block);
  try {
    final loader = FontLoader(family)
      ..addFont(rootBundle.load('fonts/$family.ttf'));
    await loader.load();
  } catch (_) {
    _loaded.remove(block);
  }
}

import 'dart:convert';
import 'dart:io';
import 'dart:ffi' show Abi;

import 'package:crypto/crypto.dart';
import 'package:hivecast/core/font_ranges.dart';

Future<void> subsetFonts(Directory root, Set<int> ui) async {
  final cache = File(Platform.resolvedExecutable).parent.parent.parent;
  final arch = Abi.current().toString().replaceAll('_', '-');
  final tool =
      '${cache.path}/artifacts/engine/$arch/font-subset${Platform.isWindows ? ".exe" : ""}';
  const source = 'assets/fonts/NotoSansSC-Variable.ttf';
  Future<void> subset(String target, Iterable<int> chars) async {
    final process = await Process.start(tool, [target, source]);
    final errors = process.stderr.transform(utf8.decoder).join();
    final output = process.stdout.transform(utf8.decoder).join();
    process.stdin.write(chars.map((c) => 'optional:$c').join(' '));
    await process.stdin.close();
    if (await process.exitCode != 0) {
      throw StateError('$target: ${await errors} ${await output}');
    }
  }

  final assets = '${root.path}/assets';
  final manifest = File('$assets/FontManifest.json');
  final families = jsonDecode(await manifest.readAsString()) as List;
  final hive = families.singleWhere((f) => f['family'] == 'HiveSans');
  hive['fonts'] = [
    {'asset': 'fonts/interface.ttf'},
  ];
  await manifest.writeAsString(jsonEncode(families));
  await File('$assets/$source').delete();
  await subset('$assets/fonts/interface.ttf', {
    for (int i = 32; i < hanStart; i++) i,
    ...ui,
    for (int i = 0xf900; i <= 0xffff; i++) i,
  });
  for (int block = firstBlock; block < endBlock; block++) {
    await subset(
      '$assets/fonts/${blockFamily(block)}.ttf',
      Iterable.generate(blockSize, (i) => block * blockSize + i),
    );
  }
}

Future<void> main() async {
  final ui = <int>{};
  for (final file in Directory(
    'lib',
  ).listSync(recursive: true).whereType<File>()) {
    if (file.path.endsWith('.dart')) {
      ui.addAll(
        file.readAsStringSync().runes.where((c) => c >= hanStart && c < hanEnd),
      );
    }
  }
  final chars = String.fromCharCodes(ui.toList()..sort());
  final build = await Process.start(
    'flutter',
    [
      'build',
      'web',
      '--release',
      '--dart-define=HIVECAST_UI_HAN=$chars',
      '--no-web-resources-cdn',
      '--no-wasm-dry-run',
      '--target',
      'lib/web_main.dart',
    ],
    runInShell: Platform.isWindows,
    mode: ProcessStartMode.inheritStdio,
  );
  if (await build.exitCode != 0) exit(1);
  final root = Directory('build/web');
  await subsetFonts(root, ui);
  final hashes = <String, String>{};
  for (final file in root.listSync(recursive: true).whereType<File>()) {
    final path = file.path
        .substring(root.path.length + 1)
        .replaceAll('\\', '/');
    if ((path.startsWith('assets/') && path.endsWith('.ttf')) ||
        path == 'canvaskit/canvaskit.wasm' ||
        path == 'canvaskit/chromium/canvaskit.wasm') {
      hashes['/$path'] = (await sha256.bind(file.openRead()).first).toString();
    }
  }
  final bootstrap = File('${root.path}/flutter_bootstrap.js');
  final js = await bootstrap.readAsString();
  await bootstrap.writeAsString(
    js.replaceFirst('/* asset hashes */{}', jsonEncode(hashes)),
  );
  final out = Directory('assets/web')..createSync(recursive: true);
  final keep = <String>{};
  for (final file in root.listSync(recursive: true).whereType<File>()) {
    final path = file.path
        .substring(root.path.length + 1)
        .replaceAll('\\', '/');
    if (path.startsWith('.') ||
        path.endsWith('.map') ||
        path.endsWith('.symbols') ||
        path.contains('skwasm') ||
        path.startsWith('assets/assets/web/')) {
      continue;
    }
    final key = base64Url.encode(utf8.encode(path));
    final target = File('${out.path}/$key.gz');
    target.writeAsBytesSync(gzip.encode(file.readAsBytesSync()));
    keep.add(target.uri.pathSegments.last);
  }
  for (final old in out.listSync().whereType<File>()) {
    if (old.path.endsWith('.gz') && !keep.contains(old.uri.pathSegments.last)) {
      old.deleteSync();
    }
  }
}

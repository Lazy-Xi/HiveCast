import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final build = await Process.start(
    'flutter',
    [
      'build',
      'web',
      '--release',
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

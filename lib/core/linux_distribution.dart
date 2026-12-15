import 'dart:io';

enum LinuxDistribution {
  ubuntu('Ubuntu'),
  debian('Debian'),
  arch('Arch Linux'),
  fedora('Fedora'),
  centos('CentOS'),
  rhel('Red Hat Enterprise Linux'),
  opensuse('openSUSE'),
  suse('SUSE Linux Enterprise'),
  raspbian('Raspberry Pi OS'),
  steamos('SteamOS'),
  other('Linux');

  const LinuxDistribution(this.label);
  final String label;

  static LinuxDistribution parse(Object? id) =>
      values.firstWhere((item) => item.name == id, orElse: () => other);

  static LinuxDistribution fromRelease(String contents) {
    // ID_LIKE describes ancestry, not the distribution actually installed.
    final id = RegExp(
      r'''^ID=["']?([a-z0-9._-]+)["']?\s*$''',
      multiLine: true,
    ).firstMatch(contents)?.group(1);
    return switch (id) {
      'opensuse-leap' ||
      'opensuse-tumbleweed' ||
      'opensuse-slowroll' => opensuse,
      'sles' || 'sled' => suse,
      'archlinux' => arch,
      _ => parse(id),
    };
  }

  static final Future<LinuxDistribution> local = _readLocal();

  static Future<LinuxDistribution> _readLocal() async {
    for (final path in ['/etc/os-release', '/usr/lib/os-release']) {
      try {
        return fromRelease(await File(path).readAsString());
      } on FileSystemException {
        continue;
      } on FormatException {
        return other;
      }
    }
    return other;
  }
}

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'browser_kind.dart';
import 'linux_distribution.dart';

const defaultPort = 45888;
const protocolVersion = 1;

String newId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

Map<String, dynamic> decodeMessage(dynamic raw) {
  if (raw is! String || utf8.encode(raw).length > 262144) {
    throw const FormatException('消息格式或大小不正确');
  }
  final data = jsonDecode(raw);
  if (data is! Map<String, dynamic> || data['type'] is! String) {
    throw const FormatException('无效协议消息');
  }
  return data;
}

bool isIPv4(String input) {
  final address = InternetAddress.tryParse(input);
  return address != null &&
      address.type == InternetAddressType.IPv4 &&
      address.address != '0.0.0.0' &&
      !address.isMulticast;
}

class Member {
  const Member({
    required this.id,
    required this.name,
    this.platform = '',
    this.browser = BrowserKind.other,
    this.distribution = LinuxDistribution.other,
    this.sharing = false,
    this.generation = '',
  });
  final String id;
  final String name;
  final String platform;
  final BrowserKind browser;
  final LinuxDistribution distribution;
  final bool sharing;
  final String generation;

  factory Member.fromJson(Map<String, dynamic> json) => Member(
    id: json['id'] as String,
    name: json['name'] as String,
    platform: json['platform'] as String? ?? '',
    browser: BrowserKind.parse(json['browser']),
    distribution: LinuxDistribution.parse(json['distribution']),
    sharing: json['sharing'] == true,
    generation: json['generation'] as String? ?? '',
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'platform': platform,
    if (platform == 'linux' && distribution != LinuxDistribution.other)
      'distribution': distribution.name,
    if (browser != BrowserKind.other) 'browser': browser.name,
    'sharing': sharing,
    'generation': generation,
  };
}

class LocalAddress {
  const LocalAddress(this.interfaceName, this.ip);
  final String interfaceName;
  final String ip;
  static Future<List<LocalAddress>> list() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    final addresses = [
      for (final interface in interfaces)
        for (final address in interface.addresses)
          if (!address.isLoopback && !address.isLinkLocal)
            LocalAddress(interface.name, address.address),
    ];
    int priority(LocalAddress address) {
      final virtual = RegExp(
        r'clash|virtual|vmware|vethernet|vpn|\btun\b|\btap\b|wsl|docker',
        caseSensitive: false,
      ).hasMatch(address.interfaceName);
      final octets = address.ip.split('.').map(int.parse).toList();
      final private =
          octets[0] == 10 ||
          (octets[0] == 192 && octets[1] == 168) ||
          (octets[0] == 172 && octets[1] >= 16 && octets[1] <= 31);
      final wifi =
          Platform.isAndroid &&
          RegExp(
            r'^wlan\d+$',
            caseSensitive: false,
          ).hasMatch(address.interfaceName);
      return (virtual ? 100 : 0) + (private ? 0 : 10) - (wifi ? 1 : 0);
    }

    addresses.sort((a, b) => priority(a).compareTo(priority(b)));
    return addresses;
  }
}

class RoomAddress {
  const RoomAddress(this.ip, this.port);
  final String ip;
  final int port;
  static RoomAddress? tryParse(String input, {int fallbackPort = defaultPort}) {
    final parts = input.trim().split(':');
    if (parts.length > 2 || !isIPv4(parts.first)) return null;
    final port = parts.length == 2 ? int.tryParse(parts.last) : fallbackPort;
    if (port == null || port < 1024 || port > 65535) return null;
    return RoomAddress(parts.first, port);
  }
}

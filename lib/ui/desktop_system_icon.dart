import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/linux_distribution.dart';

class DesktopSystemIcon extends StatelessWidget {
  const DesktopSystemIcon.windows({super.key}) : distribution = null;
  const DesktopSystemIcon.linux(this.distribution, {super.key});

  final LinuxDistribution? distribution;

  @override
  Widget build(BuildContext context) {
    final icon = switch (distribution) {
      null => FontAwesomeIcons.windows,
      LinuxDistribution.ubuntu => FontAwesomeIcons.ubuntu,
      LinuxDistribution.debian => FontAwesomeIcons.debian,
      LinuxDistribution.arch => FontAwesomeIcons.archLinux,
      LinuxDistribution.fedora => FontAwesomeIcons.fedora,
      LinuxDistribution.centos => FontAwesomeIcons.centos,
      LinuxDistribution.rhel => FontAwesomeIcons.redhat,
      LinuxDistribution.opensuse => FontAwesomeIcons.opensuse,
      LinuxDistribution.suse => FontAwesomeIcons.suse,
      LinuxDistribution.raspbian => FontAwesomeIcons.raspberryPi,
      LinuxDistribution.steamos => FontAwesomeIcons.steam,
      LinuxDistribution.other => FontAwesomeIcons.linux,
    };
    return Center(child: FaIcon(icon, size: 18));
  }
}

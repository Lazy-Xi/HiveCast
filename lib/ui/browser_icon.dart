import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../core/browser_kind.dart';

class BrowserIcon extends StatelessWidget {
  const BrowserIcon(this.browser, {super.key, required this.size, this.color});
  final BrowserKind browser;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final icon = switch (browser) {
      BrowserKind.edge => FontAwesomeIcons.edge,
      BrowserKind.chrome => FontAwesomeIcons.chrome,
      BrowserKind.firefox => FontAwesomeIcons.firefoxBrowser,
      BrowserKind.safari => FontAwesomeIcons.safari,
      BrowserKind.opera => FontAwesomeIcons.opera,
      BrowserKind.brave => FontAwesomeIcons.brave,
      BrowserKind.wechat => FontAwesomeIcons.weixin,
      BrowserKind.qq => FontAwesomeIcons.qq,
      BrowserKind.yandex => FontAwesomeIcons.yandex,
      BrowserKind.samsung => FontAwesomeIcons.globe,
      BrowserKind.other => null,
    };
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: icon == null
          ? Icon(
              Icons.language,
              size: size,
              color: color,
              semanticLabel: browser.label,
            )
          : FaIcon(
              icon,
              size: size,
              color: color,
              semanticLabel: browser.label,
            ),
    );
  }
}

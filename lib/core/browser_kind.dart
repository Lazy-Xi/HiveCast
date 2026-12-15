/// Only this identifier is shared with the room, never the raw user agent.
enum BrowserKind {
  edge('Microsoft Edge'),
  firefox('Firefox'),
  opera('Opera'),
  brave('Brave'),
  wechat('微信'),
  qq('QQ 浏览器'),
  yandex('Yandex'),
  samsung('Samsung Internet'),
  chrome('Google Chrome'),
  safari('Safari'),
  other('浏览器');

  const BrowserKind(this.label);
  final String label;

  static BrowserKind parse(Object? value) =>
      values.firstWhere((kind) => kind.name == value, orElse: () => other);

  static BrowserKind detect(String userAgent, {bool isBrave = false}) {
    final ua = userAgent.toLowerCase();
    // Check embedded clients and derivatives before their compatibility tokens.
    if (ua.contains('micromessenger/')) return wechat;
    if (ua.contains('qqbrowser/')) return qq;
    if (RegExp(r'\b(edg|edge|edgios|edga)/').hasMatch(ua)) return edge;
    if (RegExp(r'\b(opr|opera|opios|opt)/').hasMatch(ua)) return opera;
    if (ua.contains('yabrowser/')) return yandex;
    if (ua.contains('samsungbrowser/')) return samsung;
    if (ua.contains('firefox/') || ua.contains('fxios/')) return firefox;
    if (isBrave || ua.contains('brave/')) return brave;
    if (ua.contains('; wv)')) return other;
    if (ua.contains('chrome/') || ua.contains('crios/')) return chrome;
    if (ua.contains('safari/') && ua.contains('version/')) return safari;
    return other;
  }
}

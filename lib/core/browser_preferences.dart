import 'package:web/web.dart' as web;

/// Host-only cookies keep preferences available when the room port changes.
/// Fall back to origin-local storage if cookies are disabled.
class BrowserPreferences {
  String? read(String key) {
    final prefix = 'hivecast_$key=';
    try {
      for (final entry in web.document.cookie.split(';')) {
        final cookie = entry.trimLeft();
        if (cookie.startsWith(prefix)) {
          return Uri.decodeComponent(cookie.substring(prefix.length));
        }
      }
    } catch (_) {
      // The browser may block cookies or contain a malformed value.
    }
    try {
      return web.window.localStorage.getItem('hivecast.$key');
    } catch (_) {
      return null;
    }
  }

  void write(String key, String value) {
    try {
      final cookie = 'hivecast_$key=${Uri.encodeComponent(value)}';
      final secure = Uri.base.scheme == 'https' ? '; Secure' : '';
      web.document.cookie =
          '$cookie; Path=/; Max-Age=31536000; SameSite=Strict$secure';
      if (web.document.cookie
          .split(';')
          .any((entry) => entry.trim() == cookie)) {
        return;
      }
    } catch (_) {
      // Try local storage instead.
    }
    try {
      web.window.localStorage.setItem('hivecast.$key', value);
    } catch (_) {
      // Keep the in-memory selection when all persistent storage is disabled.
    }
  }
}

import 'package:web/web.dart' as web;

/// An Android phone or tablet in a browser, including Chrome's "Desktop site"
/// mode, which reports Linux but still has a touch screen (Chromebooks say CrOS).
bool get androidBrowser {
  final ua = web.window.navigator.userAgent;
  if (ua.contains('Android')) return true;
  return ua.contains('Linux') && !ua.contains('CrOS') && web.window.navigator.maxTouchPoints > 0;
}

// What kind of browser the website runs in (always false in the apps).
export 'browser_env_stub.dart' if (dart.library.js_interop) 'browser_env_web.dart';

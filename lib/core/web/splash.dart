// Tells the HTML splash (web/index.html) that the first real screen is ready, so it can fade out.
// The splash waits for this on the home and library routes, so readers never see a half-loaded
// library. Safe to call many times; does nothing off the web.
export 'splash_stub.dart' if (dart.library.js_interop) 'splash_web.dart';

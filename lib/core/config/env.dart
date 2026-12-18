/// App-wide constants. Firebase configuration lives in firebase_options.dart.
class Env {
  const Env._();
  static const appUrl = String.fromEnvironment('APP_URL', defaultValue: 'https://bookverse-1214-13658.web.app');

  /// The store's live address – starts as [appUrl] and follows the address the
  /// administrator activates in Admin → Website address (set in app.dart).
  static String liveUrl = appUrl;
  static const supportEmail = String.fromEnvironment('SUPPORT_EMAIL', defaultValue: 'support@bookverse.pk');

  /// Free (Spark) plan: payments run in sandbox mode inside the app.
  static const paymentMode = 'sandbox';
}

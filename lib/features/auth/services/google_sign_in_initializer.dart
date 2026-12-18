import 'package:google_sign_in/google_sign_in.dart';

/// GoogleSignIn is a process-wide singleton and must be initialized once.
/// Firebase login and the separately requested Drive permission share it.
abstract final class GoogleSignInInitializer {
  static Future<void>? _initialization;

  static bool get isInitialized => _initialization != null;

  static Future<void> ensureInitialized() async {
    final current = _initialization;
    if (current != null) {
      await current;
      return;
    }

    final initialization = GoogleSignIn.instance.initialize();
    _initialization = initialization;
    try {
      await initialization;
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }
}

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'google_sign_in_initializer.dart';

/// Wraps Firebase Authentication and Google sign-in for the auth screens.
class AuthService {
  AuthService(this._auth);

  /// Firebase SDK instance used to perform account operations.
  final FirebaseAuth _auth;

  /// Stream consumed by [AuthGate] to choose login or dashboard.
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// Currently authenticated Firebase user, if any.
  User? get currentUser => _auth.currentUser;

  /// Creates an email/password account and stores [name] as its display name.
  Future<UserCredential> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final result = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await result.user?.updateDisplayName(name.trim());
    return result;
  }

  /// Signs in with an existing email/password Firebase account.
  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  /// Asks Firebase to email a password-reset link to [email].
  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  /// Authenticates through Google and exchanges its ID token with Firebase.
  ///
  /// Returns null when the user cancels the Google account picker.
  Future<UserCredential?> signInWithGoogle() async {
    await GoogleSignInInitializer.ensureInitialized();
    try {
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw FirebaseAuthException(code: 'missing-google-id-token');
      }
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      return await _auth.signInWithCredential(credential);
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  /// Ends the Firebase session and any initialized Google sign-in session.
  Future<void> signOut() async {
    await _auth.signOut();
    if (GoogleSignInInitializer.isInitialized) {
      await GoogleSignIn.instance.signOut();
    }
  }
}

/// Converts Firebase and Google authentication failures into UI-safe text.
String authErrorMessage(Object error) {
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'invalid-email' => 'Enter a valid email address.',
      'weak-password' => 'Choose a stronger password (at least 6 characters).',
      'email-already-in-use' =>
        'An account with this email already exists. Try signing in.',
      'user-not-found' ||
      'wrong-password' ||
      'invalid-credential' => 'The email or password is incorrect.',
      'user-disabled' => 'This account is disabled. Contact support.',
      'too-many-requests' => 'Too many attempts. Please wait and try again.',
      'network-request-failed' =>
        'Check your internet connection and try again.',
      'operation-not-allowed' =>
        'This sign-in method is not enabled in Firebase yet.',
      'account-exists-with-different-credential' => 'This email already uses another sign-in method. Sign in with that method first.',
      'missing-google-id-token' => 'Google sign-in setup is incomplete.',
      'user-token-expired' => 'Your session expired. Please sign in again.',
      _ => 'Authentication failed. Please try again.',
    };
  }
  if (error is GoogleSignInException) {
    return switch (error.code) {
      GoogleSignInExceptionCode.canceled => 'Google sign-in was cancelled.',
      GoogleSignInExceptionCode.clientConfigurationError ||
      GoogleSignInExceptionCode.providerConfigurationError =>
        'Google sign-in is not configured yet. Check the Firebase setup steps.',
      _ => 'Google sign-in could not complete. Please try again.',
    };
  }
  return 'Something went wrong. Please try again.';
}

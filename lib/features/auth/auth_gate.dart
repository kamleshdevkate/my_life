import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'screens/login_screen.dart';
import 'services/auth_service.dart';

/// Shows loading, login, or dashboard based on Firebase's auth-state stream.
class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.authService,
    required this.dashboardBuilder,
  });

  /// Supplies Firebase sign-in actions and the current auth-state stream.
  final AuthService authService;

  /// Builds the authenticated home page after a user signs in.
  final Widget Function() dashboardBuilder;

  /// Rebuilds as Firebase emits sign-in, sign-out, or session updates.
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: authService.authStateChanges,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (snapshot.hasError) {
        return const Scaffold(
          body: Center(child: Text('Could not check your sign-in status.')),
        );
      }
      if (snapshot.data != null) return dashboardBuilder();
      return LoginScreen(authService: authService);
    },
  );
}

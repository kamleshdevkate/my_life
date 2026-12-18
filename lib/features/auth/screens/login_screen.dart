import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../widgets/auth_widgets.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

/// Collects email/password or Google credentials before opening the dashboard.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.authService});

  /// Firebase authentication operations supplied by [AuthGate].
  final AuthService authService;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscurePassword = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// Runs a sign-in request while showing progress and readable failures.
  Future<void> _run(Future<Object?> Function() operation) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await operation();
    } catch (error) {
      if (mounted) setState(() => _error = authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Builds the login form; its buttons trigger [_login] or [_google].
  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: 'Welcome back',
    subtitle: 'Sign in to continue to your personal space.',
    child: Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuthErrorMessage(_error),
          AuthTextField(
            controller: _email,
            label: 'Email address',
            icon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            validator: _validateEmail,
          ),
          const SizedBox(height: 14),
          AuthTextField(
            controller: _password,
            label: 'Password',
            icon: Icons.lock_outline_rounded,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            suffixIcon: IconButton(
              tooltip: _obscurePassword ? 'Show password' : 'Hide password',
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
            validator: (value) =>
                value == null || value.isEmpty ? 'Enter your password' : null,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _loading
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ForgotPasswordScreen(
                          authService: widget.authService,
                        ),
                      ),
                    ),
              child: const Text('Forgot password?'),
            ),
          ),
          AuthSubmitButton(
            label: 'Sign in',
            loading: _loading,
            onPressed: _login,
          ),
          const AuthDivider(),
          GoogleSignInButton(loading: _loading, onPressed: _google),
          const SizedBox(height: 16),
          AuthFooter(
            prompt: 'New to MyLife?',
            action: 'Create account',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => RegisterScreen(authService: widget.authService),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  /// Called by the Sign in button after checking email and password fields.
  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    await _run(
      () => widget.authService.signIn(
        email: _email.text,
        password: _password.text,
      ),
    );
  }

  /// Called by the Google button to start Firebase-backed Google sign-in.
  Future<void> _google() => _run(widget.authService.signInWithGoogle);

  /// Validates a non-empty email address before sending it to Firebase.
  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Enter your email address';
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return 'Enter a valid email address';
    }
    return null;
  }
}

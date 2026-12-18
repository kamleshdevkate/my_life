import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../widgets/auth_widgets.dart';

/// Collects account details and creates a Firebase email or Google account.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.authService});

  /// Firebase authentication operations supplied by the login route.
  final AuthService authService;
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  /// Runs account creation/sign-in while showing progress and auth errors.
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

  /// Builds the registration form and its email/password/Google actions.
  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: 'Create your account',
    subtitle: 'Set up your MyLife account to keep your space private.',
    child: Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuthErrorMessage(_error),
          AuthTextField(
            controller: _name,
            label: 'Name',
            icon: Icons.person_outline_rounded,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Enter your name'
                : null,
          ),
          const SizedBox(height: 13),
          AuthTextField(
            controller: _email,
            label: 'Email address',
            icon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            validator: (value) {
              final email = value?.trim() ?? '';
              if (email.isEmpty) return 'Enter your email address';
              if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
                return 'Enter a valid email address';
              }
              return null;
            },
          ),
          const SizedBox(height: 13),
          AuthTextField(
            controller: _password,
            label: 'Password',
            icon: Icons.lock_outline_rounded,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.next,
            suffixIcon: IconButton(
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
            validator: (value) => value == null || value.length < 6
                ? 'Use at least 6 characters'
                : null,
          ),
          const SizedBox(height: 13),
          AuthTextField(
            controller: _confirm,
            label: 'Confirm password',
            icon: Icons.lock_reset_rounded,
            obscureText: _obscureConfirm,
            textInputAction: TextInputAction.done,
            suffixIcon: IconButton(
              onPressed: () =>
                  setState(() => _obscureConfirm = !_obscureConfirm),
              icon: Icon(
                _obscureConfirm
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
            validator: (value) =>
                value != _password.text ? 'Passwords do not match' : null,
          ),
          const SizedBox(height: 19),
          AuthSubmitButton(
            label: 'Create account',
            loading: _loading,
            onPressed: _register,
          ),
          const AuthDivider(),
          GoogleSignInButton(loading: _loading, onPressed: _google),
          const SizedBox(height: 14),
          AuthFooter(
            prompt: 'Already have an account?',
            action: 'Sign in',
            onTap: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    ),
  );

  /// Called by Create account after the name/email/password validators pass.
  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;
    await _run(
      () => widget.authService.register(
        name: _name.text,
        email: _email.text,
        password: _password.text,
      ),
    );
  }

  /// Called by the Google button to create or resume a Google-backed account.
  Future<void> _google() => _run(widget.authService.signInWithGoogle);
}

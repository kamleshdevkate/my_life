import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../widgets/auth_widgets.dart';

/// Lets a signed-out user request Firebase's email password-reset link.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, required this.authService});

  /// Firebase auth wrapper used to send the reset email.
  final AuthService authService;
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _loading = false;
  String? _error;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  /// Builds the email field, validation message, and send-link action.
  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: 'Reset your password',
    subtitle: 'We’ll email a reset link to the address on your account.',
    child: Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_sent)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF5EF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'If an account exists for that email, a password reset link has been sent.',
                style: TextStyle(color: Color(0xFF25835B)),
              ),
            ),
          AuthErrorMessage(_error),
          AuthTextField(
            controller: _email,
            label: 'Email address',
            icon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            validator: (value) {
              final email = value?.trim() ?? '';
              if (email.isEmpty) return 'Enter your email address';
              if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
                return 'Enter a valid email address';
              }
              return null;
            },
          ),
          const SizedBox(height: 18),
          AuthSubmitButton(
            label: _sent ? 'Send link again' : 'Send reset link',
            loading: _loading,
            onPressed: _send,
          ),
          const SizedBox(height: 12),
          AuthFooter(
            prompt: 'Remembered your password?',
            action: 'Back to sign in',
            onTap: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    ),
  );

  /// Called by Send reset link after the email passes form validation.
  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
      _sent = false;
    });
    try {
      await widget.authService.sendPasswordReset(_email.text);
      if (mounted) setState(() => _sent = true);
    } catch (error) {
      if (mounted) setState(() => _error = authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

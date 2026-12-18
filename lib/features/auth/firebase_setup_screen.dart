import 'package:flutter/material.dart';

import '../../app/app_theme.dart';

/// Explains Firebase setup when app configuration is missing or incomplete.
class FirebaseSetupScreen extends StatelessWidget {
  const FirebaseSetupScreen({super.key});

  /// Shows project linking steps instead of entering the normal auth flow.
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _AuthBrand(),
                const SizedBox(height: 28),
                const Text(
                  'Connect a Firebase project',
                  style: TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.navy,
                  ),
                ),
                const SizedBox(height: 9),
                const Text(
                  'The authentication screens are ready, but this app still needs your Firebase project configuration. No Firebase values have been invented.',
                  style: TextStyle(height: 1.5, color: Color(0xFF77798B)),
                ),
                const SizedBox(height: 20),
                const _SetupStep(
                  number: '1',
                  text: 'Create a Firebase project and add an Android app with package name com.example.my_life.',
                ),
                const _SetupStep(
                  number: '2',
                  text: 'In Firebase Authentication, enable Email/Password and Google sign-in providers.',
                ),
                const _SetupStep(
                  number: '3',
                  text: 'Add the debug SHA-1 fingerprint in Firebase Console, enable Google sign-in, then download google-services.json into android/app/.',
                ),
                const _SetupStep(
                  number: '4',
                  text: 'Run flutterfire configure from this project folder and select the Firebase project and Android platform.',
                ),
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0EEFF),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const SelectableText(
                    'firebase login\ndart pub global activate flutterfire_cli\nflutterfire configure',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      height: 1.6,
                      color: AppTheme.navy,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'After configuration, restart the app. Authentication uses Firebase only; personal finance records remain in the local SQLite database.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: Color(0xFF77798B),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Small MyLife brand mark used at the top of the setup instructions.
class _AuthBrand extends StatelessWidget {
  const _AuthBrand();

  /// Renders the icon and app name.
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: AppTheme.purple,
          borderRadius: BorderRadius.circular(15),
        ),
        child: const Icon(Icons.auto_awesome_rounded, color: Colors.white),
      ),
      const SizedBox(width: 12),
      const Text(
        'MyLife',
        style: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w800,
          color: AppTheme.navy,
        ),
      ),
    ],
  );
}

/// Renders one numbered instruction in the Firebase setup checklist.
class _SetupStep extends StatelessWidget {
  const _SetupStep({required this.number, required this.text});

  /// Number shown in the step badge.
  final String number;

  /// Instruction text shown next to the badge.
  final String text;

  /// Lays out the badge and its setup instruction.
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 13,
          backgroundColor: const Color(0xFFE9E6FF),
          foregroundColor: AppTheme.purple,
          child: Text(
            number,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(height: 1.4, color: AppTheme.navy),
          ),
        ),
      ],
    ),
  );
}

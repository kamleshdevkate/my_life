import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../features/dashboard/dashboard_screen.dart';
import '../features/auth/auth_gate.dart';
import '../features/auth/firebase_setup_screen.dart';
import '../features/auth/services/auth_service.dart';
import '../features/todo/screens/todo_screen.dart';
import '../features/todo/services/todo_notification_service.dart';
import 'app_theme.dart';
import 'app_navigation.dart';

class MyLifeApp extends StatelessWidget {
  const MyLifeApp({super.key, required this.firebaseConfigured});
  final bool firebaseConfigured;

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final taskId = TodoNotificationService.instance.takeInitialTaskId();
      if (taskId != null) {
        appNavigatorKey.currentState?.push(
          MaterialPageRoute<void>(
            builder: (_) => TodoScreen(openTaskId: taskId),
          ),
        );
      }
    });
    late final Widget home;
    if (firebaseConfigured) {
      final authService = AuthService(FirebaseAuth.instance);
      home = AuthGate(
        authService: authService,
        dashboardBuilder: () => DashboardScreen(onSignOut: authService.signOut),
      );
    } else {
      home = const FirebaseSetupScreen();
    }
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'MyLife',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: home,
    );
  }
}

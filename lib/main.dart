import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';

import 'app/app_provider.dart';
import 'app/app.dart';
import 'core/database/app_database.dart';
import 'firebase_options.dart';
import 'features/todo/services/todo_notification_service.dart';

/// Initializes Flutter, plugins, Firebase, shared state, and the root app.
///
/// This is the first Dart function run when Flutter launches the application.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await TodoNotificationService.instance.initialize();
  var firebaseConfigured = false;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    firebaseConfigured = true;
  } on Object {
    // Show setup instructions until FlutterFire generates real project options.
  }
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppProvider(AppDatabase.instance)..load(),
      child: MyLifeApp(firebaseConfigured: firebaseConfigured),
    ),
  );
}

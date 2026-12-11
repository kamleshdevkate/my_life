import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app/app_provider.dart';
import 'app/app_theme.dart';
import 'core/database/app_database.dart';
import 'features/dashboard/dashboard_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppProvider(AppDatabase.instance)..load(),
      child: const MyLifeApp(),
    ),
  );
}

class MyLifeApp extends StatelessWidget {
  const MyLifeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MyLife',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const DashboardScreen(),
    );
  }
}

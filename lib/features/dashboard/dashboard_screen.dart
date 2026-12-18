import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import '../backup_restore/screens/backup_restore_screen.dart';
import '../diary/screens/daily_journal_screen.dart';
import '../money_management/screens/overview_screen.dart';
import '../password_manager/screens/password_manager_screen.dart';
import '../todo/screens/todo_screen.dart';

/// Shows the user's feature cards and shortcuts after authentication.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, this.onSignOut});

  final Future<void> Function()? onSignOut;

  /// Builds the dashboard; tapping a module card pushes its feature route.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('MyLife'),
        actions: [
          IconButton(
            tooltip: 'Backup & Restore',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const BackupRestoreScreen()),
            ),
            icon: const Icon(Icons.cloud_sync_outlined),
          ),
          if (onSignOut != null)
            IconButton(
              tooltip: 'Sign out',
              onPressed: () => onSignOut!(),
              icon: const Icon(Icons.logout_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: const LinearGradient(
                  colors: [Color(0xFF6B58DF), Color(0xFF8A79EA)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.waving_hand_rounded,
                    color: Colors.white,
                    size: 27,
                  ),
                  SizedBox(height: 18),
                  Text(
                    'A little more organized,\nevery day.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Your personal space for the things that matter.',
                    style: TextStyle(color: Color(0xFFECE9FF), fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            const Text(
              'YOUR MODULES',
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
                color: Color(0xFF88899A),
              ),
            ),
            const SizedBox(height: 12),
            _ModuleCard(
              title: 'Money Lent & Borrowed',
              description: 'Keep track of money you owe or are owed.',
              icon: Icons.swap_horiz_rounded,
              color: AppTheme.purple,
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const OverviewScreen())),
            ),
            const SizedBox(height: 10),
            const _ModuleCard(
              title: 'Finance Tracker',
              description: 'Understand your income and spending.',
              icon: Icons.account_balance_wallet_outlined,
              color: Color(0xFF288B69),
              comingSoon: true,
            ),
            const SizedBox(height: 10),
            _ModuleCard(
              title: 'Password Manager',
              description: 'Save and generate logins in an encrypted vault.',
              icon: Icons.lock_outline_rounded,
              color: Color(0xFFDE9841),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const PasswordManagerScreen(),
                ),
              ),
            ),
            const SizedBox(height: 10),
            _ModuleCard(
              title: 'To-Do List',
              description: 'Keep your tasks and plans together.',
              icon: Icons.checklist_rounded,
              color: Color(0xFF4787C8),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const TodoScreen())),
            ),
            const SizedBox(height: 10),
            _ModuleCard(
              title: 'Daily Journal',
              description: 'Capture the day and search your past entries.',
              icon: Icons.auto_stories_outlined,
              color: const Color(0xFF9B6BC1),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const DailyJournalScreen()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reusable dashboard card for a module or a not-yet-available feature.
class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    this.onTap,
    this.comingSoon = false,
  });
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final bool comingSoon;

  /// Builds a tappable card when a route exists, otherwise a disabled preview.
  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.navy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF77798B),
                    ),
                  ),
                ],
              ),
            ),
            if (comingSoon)
              const Text(
                'SOON',
                style: TextStyle(
                  color: Color(0xFF9697A5),
                  fontSize: 9,
                  letterSpacing: .7,
                  fontWeight: FontWeight.w800,
                ),
              )
            else
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF9999A8)),
          ],
        ),
      ),
    ),
  );
}

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/app_provider.dart';
import '../../../app/app_theme.dart';
import '../services/backup_service.dart';
import '../services/google_drive_service.dart';

/// Presents Drive connection, manual backup, restore, and disconnect controls.
/// It delegates file/database work to [BackupService] after user actions.
class BackupRestoreScreen extends StatefulWidget {
  const BackupRestoreScreen({super.key});

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

/// Keeps the current Drive session, backup metadata, busy state, and feedback.
class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  final _drive = GoogleDriveService();
  late final BackupService _backup;
  DriveSession? _session;
  DriveBackupMetadata? _lastBackup;
  bool _busy = false;
  String? _message;
  bool _messageIsError = false;

  /// Firebase account used to require the same email for Drive access.
  User? get _user => FirebaseAuth.instance.currentUser;

  /// Reuses cached Drive authorization or silently restores it on screen entry.
  @override
  void initState() {
    super.initState();
    _backup = BackupService(_drive);
    final email = _user?.email;
    final cached = email == null
        ? null
        : GoogleDriveService.cachedSessionFor(email);
    if (cached != null) {
      _session = cached;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _loadLatestBackup(cached),
      );
    } else {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _restoreDriveSession(),
      );
    }
  }

  @override
  void dispose() {
    _drive.close();
    super.dispose();
  }

  /// Attempts silent authorization on entry; it does not prompt the user.
  Future<void> _restoreDriveSession() async {
    final email = _user?.email;
    if (email == null || email.isEmpty) return;
    try {
      final session = await _drive.tryRestoreSession(email);
      if (session == null || !mounted) return;
      setState(() => _session = session);
      await _loadLatestBackup(session);
    } catch (_) {
      // Keep the screen usable; the user can explicitly reconnect below.
    }
  }

  /// Fetches backup metadata after a cached or newly connected Drive session.
  Future<void> _loadLatestBackup(DriveSession session) async {
    try {
      final backup = await _backup.latestBackup(session);
      if (!mounted) return;
      setState(() => _lastBackup = backup);
    } catch (_) {
      // Keep the cached Drive session visible if the network is unavailable.
    }
  }

  /// Starts explicit Google authorization after the user taps Connect.
  Future<void> _connectDrive() async {
    final user = _user;
    if (user == null) {
      _showMessage(
        'Sign in to MyLife before connecting Google Drive.',
        error: true,
      );
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final session = await _drive.connect(user);
      final backup = await _backup.latestBackup(session);
      if (!mounted) return;
      setState(() {
        _session = session;
        _lastBackup = backup;
      });
      _showMessage('Google Drive connected as ${session.email}.');
    } catch (error) {
      if (mounted) _showMessage(_friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Creates a database snapshot and uploads it after Back up now is tapped.
  Future<void> _createBackup() async {
    final session = _session;
    if (session == null) {
      _showMessage('Connect Google Drive first.', error: true);
      return;
    }
    setState(() {
      _busy = true;
      _message = 'Preparing a consistent database snapshot…';
      _messageIsError = false;
    });
    try {
      final metadata = await _backup.createBackup(session);
      if (!mounted) return;
      setState(() => _lastBackup = metadata);
      _showMessage('Backup uploaded to Google Drive.');
    } catch (error) {
      if (mounted) _showMessage(_friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Confirms replacement, then downloads and restores the Drive snapshot.
  Future<void> _restoreBackup() async {
    final session = _session;
    if (session == null) {
      _showMessage('Connect Google Drive first.', error: true);
      return;
    }
    final shouldRestore = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Replace this phone’s records?'),
        content: const Text(
          'Restore replaces all MyLife transaction records on this phone with the records in Google Drive. The current database is kept temporarily while the restore is checked. Continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (shouldRestore != true || !mounted) return;

    setState(() {
      _busy = true;
      _message = 'Downloading and checking the backup…';
      _messageIsError = false;
    });
    try {
      await _backup.restoreBackup(session, context.read<AppProvider>());
      if (!mounted) return;
      _showMessage('Backup restored successfully.');
    } catch (error) {
      if (mounted) _showMessage(_friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Confirms and revokes Drive authorization while leaving Firebase signed in.
  Future<void> _disconnectDrive() async {
    final shouldDisconnect = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Disconnect Google Drive?'),
        content: const Text(
          'MyLife will revoke its Google authorization on this device. Your Firebase MyLife account stays signed in, and the backup file remains in Drive.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (shouldDisconnect != true) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _drive.disconnect();
      if (!mounted) return;
      setState(() {
        _session = null;
        _lastBackup = null;
      });
      _showMessage('Google Drive disconnected.');
    } catch (error) {
      if (mounted) _showMessage(_friendlyError(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Updates the status text displayed after a backup operation.
  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _messageIsError = error;
    });
  }

  /// Converts service/API exceptions into a concise message for this screen.
  String _friendlyError(Object error) {
    if (error is DriveBackupException) return error.message;
    if (error is FormatException) return error.message;
    if (error is StateError) return error.message;
    return 'The backup operation failed. Check your internet connection and try again.';
  }

  /// Builds the controls and metadata; button callbacks start async operations.
  @override
  Widget build(BuildContext context) {
    final session = _session;
    final backup = _lastBackup;
    return Scaffold(
      appBar: AppBar(title: const Text('Backup & Restore')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(17),
                child: Row(
                  children: [
                    const Icon(Icons.cloud_outlined, color: AppTheme.purple),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Google Drive',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            session == null
                                ? 'Not connected'
                                : 'Connected as ${session.email}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF77798B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (session == null)
                      TextButton(
                        onPressed: _busy ? null : _connectDrive,
                        child: const Text('Connect'),
                      )
                    else
                      TextButton(
                        onPressed: _busy ? null : _disconnectDrive,
                        child: const Text('Disconnect'),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(17),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Latest backup',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      backup == null
                          ? 'No backup found in Google Drive.'
                          : 'MyLife_Backup.mylife\n${_dateLabel(backup.modifiedTime)} · ${_sizeLabel(backup.sizeBytes)}',
                      style: const TextStyle(
                        height: 1.5,
                        fontSize: 13,
                        color: Color(0xFF77798B),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _busy || session == null ? null : _createBackup,
              icon: const Icon(Icons.cloud_upload_outlined),
              label: const Text('Back up now'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _busy || session == null || backup == null
                  ? null
                  : _restoreBackup,
              icon: const Icon(Icons.cloud_download_outlined),
              label: const Text('Restore from Drive'),
            ),
            if (_busy) ...[
              const SizedBox(height: 18),
              const LinearProgressIndicator(),
            ],
            if (_message != null) ...[
              const SizedBox(height: 14),
              Text(
                _message!,
                style: TextStyle(
                  color: _messageIsError ? AppTheme.red : AppTheme.green,
                  fontSize: 13,
                ),
              ),
            ],
            const SizedBox(height: 20),
            const Text(
              'Backups run only when you tap Back up now. MyLife keeps one file in the visible MyLife folder in your Drive.',
              style: TextStyle(
                height: 1.45,
                fontSize: 12,
                color: Color(0xFF77798B),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Formats the last successful Drive backup timestamp for display.
  String _dateLabel(DateTime? value) {
    if (value == null) return 'Date unavailable';
    final local = value.toLocal();
    final date =
        '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year}';
    final time =
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    return 'Last successful backup: $date at $time';
  }

  /// Converts Drive's byte count to a readable B, KB, or MB label.
  String _sizeLabel(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

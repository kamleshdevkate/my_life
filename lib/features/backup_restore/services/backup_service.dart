import '../../../core/database/app_database.dart';
import '../../../app/app_provider.dart';
import 'google_drive_service.dart';
import '../../todo/services/todo_notification_service.dart';

/// Coordinates database snapshots/restores with Google Drive transport.
/// The screen calls these methods after the user chooses backup or restore.
class BackupService {
  BackupService(this._drive);

  final GoogleDriveService _drive;

  /// Snapshots SQLite consistently, then uploads the snapshot to the signed-in Drive.
  Future<DriveBackupMetadata> createBackup(DriveSession session) async {
    final snapshot = await AppDatabase.instance.createConsistentSnapshot();
    return _drive.uploadBackup(session, snapshot);
  }

  /// Looks up the latest MyLife backup metadata without downloading its data.
  Future<DriveBackupMetadata?> latestBackup(DriveSession session) =>
      _drive.getBackup(session);

  /// Downloads, validates, and replaces local data, then refreshes UI and reminders.
  Future<void> restoreBackup(DriveSession session, AppProvider provider) async {
    final bytes = await _drive.downloadBackup(session);
    await AppDatabase.instance.restoreFromBackup(bytes);
    await provider.load();
    await TodoNotificationService.instance.reconcile(
      await AppDatabase.instance.getTodoTasks(),
    );
  }
}

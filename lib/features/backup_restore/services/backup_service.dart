import '../../../core/database/app_database.dart';
import '../../../app/app_provider.dart';
import 'google_drive_service.dart';
import '../../todo/services/todo_notification_service.dart';

class BackupService {
  BackupService(this._drive);

  final GoogleDriveService _drive;

  Future<DriveBackupMetadata> createBackup(DriveSession session) async {
    final snapshot = await AppDatabase.instance.createConsistentSnapshot();
    return _drive.uploadBackup(session, snapshot);
  }

  Future<DriveBackupMetadata?> latestBackup(DriveSession session) =>
      _drive.getBackup(session);

  Future<void> restoreBackup(DriveSession session, AppProvider provider) async {
    final bytes = await _drive.downloadBackup(session);
    await AppDatabase.instance.restoreFromBackup(bytes);
    await provider.load();
    await TodoNotificationService.instance.reconcile(
      await AppDatabase.instance.getTodoTasks(),
    );
  }
}

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/database/app_database.dart';
import '../../auth/services/google_sign_in_initializer.dart';

const _driveFileScope = 'https://www.googleapis.com/auth/drive.file';
const _folderMimeType = 'application/vnd.google-apps.folder';
const _folderName = 'MyLife';
const _backupFileName = 'MyLife_Backup.mylife';
const _folderMarkerKey = 'myLifeBackupFolder';
const _backupMarkerKey = 'myLifeBackup';

/// Holds the Google account authorized to access MyLife's Drive backup file.
class DriveSession {
  const DriveSession(this.account);

  /// Google Sign-In account whose OAuth token is used for Drive API requests.
  final GoogleSignInAccount account;

  /// Email address used to match Drive access to the Firebase MyLife account.
  String get email => account.email;
}

/// Metadata shown by Backup & Restore without downloading the backup contents.
class DriveBackupMetadata {
  const DriveBackupMetadata({
    required this.fileId,
    required this.fileName,
    required this.sizeBytes,
    required this.modifiedTime,
  });

  /// Drive identifier used to download or update the existing backup.
  final String fileId;

  /// User-visible name of the single backup file kept by MyLife.
  final String fileName;

  /// Backup size reported by Drive, in bytes.
  final int sizeBytes;

  /// Last modification time reported by Drive, if available.
  final DateTime? modifiedTime;
}

/// A user-readable failure from Drive backup authorization or API operations.
class DriveBackupException implements Exception {
  const DriveBackupException(this.message);

  /// Message safe to display in the backup screen.
  final String message;

  @override
  String toString() => message;
}

/// Signals that the selected Drive account differs from the app login email.
class DriveAccountMismatchException extends DriveBackupException {
  const DriveAccountMismatchException()
    : super(
        'Choose the same Google account that you use to sign in to MyLife.',
      );
}

/// Authenticates the matching Google account and transfers the SQLite backup.
/// [BackupService] calls this class; it uses the Drive REST API and OAuth token.
class GoogleDriveService {
  static DriveSession? _cachedSession;
  static String? _cachedSessionEmail;

  final HttpClient _client = HttpClient();

  /// Returns the in-memory authorization only when its email matches Firebase.
  static DriveSession? cachedSessionFor(String firebaseEmail) {
    if (_cachedSessionEmail == firebaseEmail.trim().toLowerCase()) {
      return _cachedSession;
    }
    return null;
  }

  /// Starts Google sign-in, checks account email, and requests Drive file access.
  Future<DriveSession> connect(User firebaseUser) async {
    final expectedEmail = firebaseUser.email?.trim().toLowerCase();
    if (expectedEmail == null || expectedEmail.isEmpty) {
      throw const DriveBackupException(
        'Your MyLife account does not have an email address to match with Drive.',
      );
    }

    await GoogleSignInInitializer.ensureInitialized();
    final signIn = GoogleSignIn.instance;
    final lightweightAttempt = signIn.attemptLightweightAuthentication();
    GoogleSignInAccount? account;
    try {
      if (lightweightAttempt != null) account = await lightweightAttempt;
      account ??= await signIn.authenticate(scopeHint: const [_driveFileScope]);
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw const DriveBackupException(
          'Google Drive connection was cancelled.',
        );
      }
      rethrow;
    }

    if (account.email.trim().toLowerCase() != expectedEmail) {
      // Clear only the local Google Sign-In session so the user can select the
      // matching account on the next tap. Firebase Authentication stays signed in.
      await signIn.signOut();
      _cachedSession = null;
      _cachedSessionEmail = null;
      throw const DriveAccountMismatchException();
    }

    try {
      await account.authorizationClient.authorizeScopes(const [
        _driveFileScope,
      ]);
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw const DriveBackupException('Google Drive access was cancelled.');
      }
      rethrow;
    }
    final session = DriveSession(account);
    _rememberSession(session, expectedEmail);
    return session;
  }

  /// Restores an existing Drive authorization without showing sign-in/consent UI.
  Future<DriveSession?> tryRestoreSession(String firebaseEmail) async {
    final cached = cachedSessionFor(firebaseEmail);
    if (cached != null) return cached;
    await GoogleSignInInitializer.ensureInitialized();
    final signIn = GoogleSignIn.instance;
    final attempt = signIn.attemptLightweightAuthentication();
    if (attempt == null) return null;
    final account = await attempt;
    if (account == null ||
        account.email.trim().toLowerCase() !=
            firebaseEmail.trim().toLowerCase()) {
      return null;
    }
    final authorization = await account.authorizationClient
        .authorizationForScopes(const [_driveFileScope]);
    if (authorization == null) return null;
    final session = DriveSession(account);
    _rememberSession(session, firebaseEmail.trim().toLowerCase());
    return session;
  }

  void _rememberSession(DriveSession session, String email) {
    _cachedSession = session;
    _cachedSessionEmail = email.trim().toLowerCase();
  }

  /// Revokes local Google Drive authorization without signing out of Firebase.
  Future<void> disconnect() async {
    await GoogleSignIn.instance.disconnect();
    _cachedSession = null;
    _cachedSessionEmail = null;
  }

  /// Finds the app-owned backup and returns its Drive metadata, if present.
  Future<DriveBackupMetadata?> getBackup(DriveSession session) async {
    final token = await _accessToken(session);
    final folder = await _findFolder(token, session.email);
    if (folder == null) return null;
    final folderId = folder['id'] as String;
    final files = await _listFiles(
      token,
      "'${_escapeQuery(folderId)}' in parents and "
      "name = '$_backupFileName' and "
      "appProperties has { key='$_backupMarkerKey' and value='v1' } and "
      'trashed = false',
    );
    final file = _ownedFile(files, session.email);
    if (file == null) return null;
    return _metadataFrom(file);
  }

  /// Creates or replaces the single MyLife backup file in the user's Drive.
  Future<DriveBackupMetadata> uploadBackup(
    DriveSession session,
    Uint8List bytes,
  ) async {
    if (bytes.isEmpty) {
      throw const DriveBackupException('The local database is empty.');
    }
    final token = await _accessToken(session);
    final folder = await _findFolder(
      token,
      session.email,
      createIfMissing: true,
    );
    final folderId = folder!['id'] as String;
    final files = await _listFiles(
      token,
      "'${_escapeQuery(folderId)}' in parents and "
      "name = '$_backupFileName' and "
      "appProperties has { key='$_backupMarkerKey' and value='v1' } and "
      'trashed = false',
    );
    final existing = _ownedFile(files, session.email);
    final metadata = <String, Object?>{
      'name': _backupFileName,
      'appProperties': <String, String>{
        _backupMarkerKey: 'v1',
        'databaseSchemaVersion': AppDatabase.schemaVersion.toString(),
        'backupFormatVersion': '1',
      },
      if (existing == null) 'parents': [folderId],
    };
    final uri = existing == null
        ? Uri.https('www.googleapis.com', '/upload/drive/v3/files', {
            'uploadType': 'multipart',
            'fields': _fileFields,
          })
        : Uri.https(
            'www.googleapis.com',
            '/upload/drive/v3/files/${existing['id']}',
            {'uploadType': 'multipart', 'fields': _fileFields},
          );
    final response = await _multipartRequest(
      existing == null ? 'POST' : 'PATCH',
      uri,
      token,
      metadata,
      bytes,
    );
    final file = _ownedFile([response], session.email);
    if (file == null || file['id'] is! String) {
      throw const DriveBackupException(
        'Drive did not confirm the uploaded backup. Please check Drive and try again.',
      );
    }
    return _metadataFrom(file, fallbackSize: bytes.length);
  }

  /// Downloads backup bytes; database validation happens in [AppDatabase].
  Future<Uint8List> downloadBackup(DriveSession session) async {
    final token = await _accessToken(session);
    final folder = await _findFolder(token, session.email);
    if (folder == null) {
      throw const DriveBackupException('No MyLife backup was found in Drive.');
    }
    final folderId = folder['id'] as String;
    final files = await _listFiles(
      token,
      "'${_escapeQuery(folderId)}' in parents and "
      "name = '$_backupFileName' and "
      "appProperties has { key='$_backupMarkerKey' and value='v1' } and "
      'trashed = false',
    );
    final file = _ownedFile(files, session.email);
    if (file == null || file['id'] is! String) {
      throw const DriveBackupException('No MyLife backup was found in Drive.');
    }
    final uri = Uri.https(
      'www.googleapis.com',
      '/drive/v3/files/${file['id']}',
      {'alt': 'media'},
    );
    final request = await _client.getUrl(uri);
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw _apiException(response.statusCode, await _readText(response));
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  Future<String> _accessToken(DriveSession session) async {
    final authorization = await session.account.authorizationClient
        .authorizationForScopes(const [_driveFileScope]);
    if (authorization == null) {
      throw const DriveBackupException(
        'Google Drive access expired. Tap Connect Google Drive and try again.',
      );
    }
    return authorization.accessToken;
  }

  Future<Map<String, Object?>?> _findFolder(
    String token,
    String ownerEmail, {
    bool createIfMissing = false,
  }) async {
    final folders = await _listFiles(
      token,
      "name = '$_folderName' and mimeType = '$_folderMimeType' and "
      "appProperties has { key='$_folderMarkerKey' and value='v1' } and "
      'trashed = false',
    );
    final existing = _ownedFile(folders, ownerEmail);
    if (existing != null) return existing;
    if (!createIfMissing) return null;

    final created = await _jsonRequest(
      'POST',
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'fields': _fileFields,
      }),
      token,
      body: {
        'name': _folderName,
        'mimeType': _folderMimeType,
        'appProperties': {_folderMarkerKey: 'v1'},
      },
    );
    final folder = _ownedFile([created], ownerEmail);
    if (folder == null || folder['id'] is! String) {
      throw const DriveBackupException(
        'Google Drive did not confirm the MyLife folder.',
      );
    }
    return folder;
  }

  Future<List<Map<String, Object?>>> _listFiles(
    String token,
    String query,
  ) async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'q': query,
      'spaces': 'drive',
      'pageSize': '100',
      'orderBy': 'modifiedTime desc',
      'fields': 'files($_fileFields)',
    });
    final result = await _jsonRequest('GET', uri, token);
    final files = result['files'];
    if (files is! List) return const [];
    return files
        .whereType<Map>()
        .map((value) => Map<String, Object?>.from(value))
        .toList();
  }

  Map<String, Object?>? _ownedFile(
    List<Map<String, Object?>> files,
    String ownerEmail,
  ) {
    for (final file in files) {
      final owners = file['owners'];
      if (owners is! List) continue;
      final belongsToAccount = owners.any(
        (owner) =>
            owner is Map &&
            (owner['emailAddress'] as String?)?.toLowerCase() ==
                ownerEmail.toLowerCase(),
      );
      if (belongsToAccount) return file;
    }
    return null;
  }

  DriveBackupMetadata _metadataFrom(
    Map<String, Object?> file, {
    int fallbackSize = 0,
  }) => DriveBackupMetadata(
    fileId: file['id']! as String,
    fileName: (file['name'] as String?) ?? _backupFileName,
    sizeBytes: int.tryParse('${file['size']}') ?? fallbackSize,
    modifiedTime: DateTime.tryParse('${file['modifiedTime']}'),
  );

  Future<Map<String, Object?>> _jsonRequest(
    String method,
    Uri uri,
    String token, {
    Map<String, Object?>? body,
  }) async {
    final request = await _client.openUrl(method, uri);
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close();
    final text = await _readText(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _apiException(response.statusCode, text);
    }
    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw const DriveBackupException(
        'Google Drive returned an invalid response.',
      );
    }
    return Map<String, Object?>.from(decoded);
  }

  Future<Map<String, Object?>> _multipartRequest(
    String method,
    Uri uri,
    String token,
    Map<String, Object?> metadata,
    Uint8List bytes,
  ) async {
    final boundary = 'mylife_${Random.secure().nextInt(1 << 32)}';
    final prefix = utf8.encode(
      '--$boundary\r\n'
      'Content-Type: application/json; charset=UTF-8\r\n\r\n'
      '${jsonEncode(metadata)}\r\n'
      '--$boundary\r\n'
      'Content-Type: application/octet-stream\r\n\r\n',
    );
    final suffix = utf8.encode('\r\n--$boundary--\r\n');
    final request = await _client.openUrl(method, uri);
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    request.headers.set(
      HttpHeaders.contentTypeHeader,
      'multipart/related; boundary="$boundary"',
    );
    request.contentLength = prefix.length + bytes.length + suffix.length;
    request.add(prefix);
    request.add(bytes);
    request.add(suffix);

    final response = await request.close();
    final text = await _readText(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _apiException(response.statusCode, text);
    }
    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw const DriveBackupException(
        'Google Drive returned an invalid upload response.',
      );
    }
    return Map<String, Object?>.from(decoded);
  }

  DriveBackupException _apiException(int statusCode, String body) {
    final errorText = body.toLowerCase();
    if (errorText.contains('quotaexceeded') ||
        errorText.contains('storagequotaexceeded')) {
      return const DriveBackupException(
        'Google Drive is out of storage space. Free up Drive space and retry.',
      );
    }
    if (statusCode == HttpStatus.unauthorized) {
      return const DriveBackupException(
        'Google Drive access expired. Reconnect Google Drive and retry.',
      );
    }
    if (statusCode == HttpStatus.forbidden) {
      return const DriveBackupException(
        'Google Drive denied access. Check that the Drive API is enabled, then reconnect and retry.',
      );
    }
    if (statusCode == HttpStatus.notFound) {
      return const DriveBackupException('The Drive backup could not be found.');
    }
    return DriveBackupException(
      'Google Drive request failed ($statusCode). Check your connection and try again.',
    );
  }

  Future<String> _readText(HttpClientResponse response) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
    }
    return utf8.decode(builder.takeBytes(), allowMalformed: true);
  }

  String _escapeQuery(String value) =>
      value.replaceAll(r'\', r'\\').replaceAll("'", r"\'");

  static const _fileFields =
      'id,name,mimeType,modifiedTime,size,parents,owners(emailAddress),appProperties';

  /// Closes the HTTP client when the backup screen is disposed.
  void close() => _client.close(force: true);
}

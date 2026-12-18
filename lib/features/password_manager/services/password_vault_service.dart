import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../../../core/database/app_database.dart';
import '../models/password_entry.dart';

/// User-facing failure from vault setup, PIN verification, or encryption.
class PasswordVaultException implements Exception {
  const PasswordVaultException(this.message);

  /// Explanation shown by the password vault and journal screens.
  final String message;

  @override
  String toString() => message;
}

/// Owns PIN-derived encryption keys and encrypts password and journal content.
/// Screens call it after PIN input; encrypted records are stored by [AppDatabase].
class PasswordVaultService {
  PasswordVaultService(this._database);

  final AppDatabase _database;
  static const _formatPrefix = 'v1:';
  static const _verificationText = 'mylife-password-vault-v1';
  static const _saltLength = 16;
  static const _kdfIterations = 600000;
  static final _cipher = AesGcm.with256bits();
  static final _kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: _kdfIterations,
    bits: 256,
  );

  SecretKey? _key;

  /// Whether this service currently holds the decrypted in-memory vault key.
  bool get isUnlocked => _key != null;

  /// Checks SQLite for vault setup metadata before showing setup or PIN entry.
  Future<bool> hasVault() async =>
      await _database.getPasswordVaultSettings() != null;

  /// Validates a four-digit PIN, derives a key, and persists salt/verifier data.
  Future<void> createVault(String pin) async {
    if (!RegExp(r'^[0-9]{4}$').hasMatch(pin)) {
      throw const PasswordVaultException('The vault PIN must be 4 digits.');
    }
    if (await hasVault()) {
      throw const PasswordVaultException('The password vault already exists.');
    }
    final random = Random.secure();
    final salt = List<int>.generate(
      _saltLength,
      (_) => random.nextInt(256),
      growable: false,
    );
    final key = await _deriveKey(pin, salt);
    final verifier = await _encryptText(_verificationText, key);
    try {
      await _database.createPasswordVaultSettings(
        salt: base64Encode(salt),
        verifier: verifier,
      );
      _key = key;
    } catch (_) {
      key.destroy();
      rethrow;
    }
  }

  /// Derives the PIN key and unlocks only if the stored verifier decrypts.
  Future<void> unlock(String pin) async {
    final settings = await _database.getPasswordVaultSettings();
    if (settings == null) {
      throw const PasswordVaultException('The password vault is not set up.');
    }
    final salt = base64Decode(settings['salt']! as String);
    final key = await _deriveKey(pin, salt);
    try {
      final verified = await _decryptText(settings['verifier']! as String, key);
      if (verified != _verificationText) {
        throw const FormatException('Vault verification failed.');
      }
      await lock();
      _key = key;
    } on Object {
      key.destroy();
      throw const PasswordVaultException('That PIN did not unlock the vault.');
    }
  }

  /// Decrypts saved password records for display after the vault is unlocked.
  Future<List<PasswordEntry>> getEntries() async {
    final key = _requireKey();
    final rows = await _database.getEncryptedPasswordEntries();
    final entries = <PasswordEntry>[];
    for (final row in rows) {
      final id = row['id']! as int;
      final createdAt = row['created_at']! as String;
      final payload = await _decryptText(
        row['encrypted_payload']! as String,
        key,
      );
      final data = jsonDecode(payload) as Map<String, dynamic>;
      entries.add(
        PasswordEntry(
          id: id,
          title: data['title'] as String,
          username: data['username'] as String,
          password: data['password'] as String,
          website: data['website'] as String,
          notes: data['notes'] as String,
          createdAt: createdAt,
        ),
      );
    }
    return entries;
  }

  /// Encrypts form values and inserts or updates one password in SQLite.
  Future<void> saveEntry({
    int? id,
    String? createdAt,
    required String title,
    required String username,
    required String password,
    required String website,
    required String notes,
  }) async {
    final key = _requireKey();
    final payload = jsonEncode({
      'title': title.trim(),
      'username': username.trim(),
      'password': password,
      'website': website.trim(),
      'notes': notes.trim(),
    });
    final encrypted = await _encryptText(payload, key);
    await _database.saveEncryptedPasswordEntry(
      id: id,
      createdAt: createdAt,
      encryptedPayload: encrypted,
    );
  }

  /// Deletes an encrypted password record after confirming the vault is open.
  Future<void> deleteEntry(int id) async {
    _requireKey();
    await _database.deleteEncryptedPasswordEntry(id);
  }

  /// Encrypts private journal content with the same key used by the password vault.
  Future<String> encryptJournalContent(String content) =>
      _encryptText(content, _requireKey());

  /// Reads encrypted journal content, while allowing legacy plaintext entries
  /// to be migrated the next time the user opens the journal.
  Future<String> decryptJournalContent(String content) {
    _requireKey();
    if (!content.startsWith(_formatPrefix)) return Future.value(content);
    return _decryptText(content, _requireKey());
  }

  bool isJournalContentEncrypted(String content) =>
      content.startsWith(_formatPrefix);

  /// Locks and removes vault settings and encrypted password records.
  Future<void> resetVault() async {
    await lock();
    await _database.deletePasswordVault();
  }

  /// Drops and destroys the in-memory encryption key when leaving protected UI.
  Future<void> lock() async {
    final key = _key;
    _key = null;
    key?.destroy();
  }

  SecretKey _requireKey() {
    final key = _key;
    if (key == null) {
      throw const PasswordVaultException('Unlock the password vault first.');
    }
    return key;
  }

  Future<SecretKey> _deriveKey(String pin, List<int> salt) =>
      _kdf.deriveKeyFromPassword(password: pin, nonce: salt);

  Future<String> _encryptText(String plaintext, SecretKey key) async {
    final box = await _cipher.encrypt(utf8.encode(plaintext), secretKey: key);
    return '$_formatPrefix${base64Encode(box.concatenation())}';
  }

  Future<String> _decryptText(String encoded, SecretKey key) async {
    if (!encoded.startsWith(_formatPrefix)) {
      throw const FormatException('Unsupported password vault format.');
    }
    final bytes = base64Decode(encoded.substring(_formatPrefix.length));
    final box = SecretBox.fromConcatenation(
      bytes,
      nonceLength: _cipher.nonceLength,
      macLength: _cipher.macAlgorithm.macLength,
    );
    return utf8.decode(await _cipher.decrypt(box, secretKey: key));
  }
}

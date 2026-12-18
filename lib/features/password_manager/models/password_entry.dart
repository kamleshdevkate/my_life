/// Decrypted credential held in memory while the password vault is unlocked.
class PasswordEntry {
  const PasswordEntry({
    required this.id,
    required this.title,
    required this.username,
    required this.password,
    required this.website,
    required this.notes,
    required this.createdAt,
  });

  /// SQLite row ID; credential details themselves are encrypted at rest.
  final int id;

  /// User-defined label, such as a website or service name.
  final String title;

  /// Optional login name or email for the account.
  final String username;

  /// Account password, decrypted only after the vault unlocks.
  final String password;

  /// Optional website associated with the account.
  final String website;

  /// Optional private notes for the account.
  final String notes;

  /// Creation timestamp stored outside the encrypted credential payload.
  final String createdAt;
}

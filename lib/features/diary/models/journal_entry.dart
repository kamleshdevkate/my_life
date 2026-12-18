/// Journal record shown in the UI after its stored text has been decrypted.
class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.entryDate,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
  });

  /// SQLite row ID used to edit or delete the entry.
  final int id;

  /// Entry date used for display and newest-first sorting.
  final DateTime entryDate;

  /// Plain text in memory; SQLite stores this field encrypted.
  final String content;

  /// Creation timestamp for the stored row.
  final String createdAt;

  /// Most recent save timestamp for the stored row.
  final String updatedAt;

  /// Builds the model from one SQLite query row.
  factory JournalEntry.fromMap(Map<String, Object?> map) => JournalEntry(
    id: map['id'] as int,
    entryDate: DateTime.parse(map['entry_date'] as String),
    content: map['content'] as String,
    createdAt: map['created_at'] as String,
    updatedAt: map['updated_at'] as String,
  );
}

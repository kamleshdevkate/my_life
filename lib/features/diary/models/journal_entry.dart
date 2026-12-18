class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.entryDate,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final DateTime entryDate;
  final String content;
  final String createdAt;
  final String updatedAt;

  factory JournalEntry.fromMap(Map<String, Object?> map) => JournalEntry(
    id: map['id'] as int,
    entryDate: DateTime.parse(map['entry_date'] as String),
    content: map['content'] as String,
    createdAt: map['created_at'] as String,
    updatedAt: map['updated_at'] as String,
  );
}

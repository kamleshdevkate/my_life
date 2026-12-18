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

  final int id;
  final String title;
  final String username;
  final String password;
  final String website;
  final String notes;
  final String createdAt;
}

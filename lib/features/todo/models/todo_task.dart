enum TodoPriority { low, normal, high }

class TodoTask {
  const TodoTask({
    this.id,
    required this.title,
    this.notes = '',
    this.dueAt,
    this.priority = TodoPriority.normal,
    this.reminderEnabled = false,
    this.completed = false,
    this.createdAt,
    this.updatedAt,
  });

  final int? id;
  final String title;
  final String notes;
  final DateTime? dueAt;
  final TodoPriority priority;
  final bool reminderEnabled;
  final bool completed;
  final String? createdAt;
  final String? updatedAt;

  factory TodoTask.fromMap(Map<String, Object?> map) => TodoTask(
    id: map['id'] as int,
    title: map['title'] as String,
    notes: map['notes'] as String? ?? '',
    dueAt: map['due_at'] == null
        ? null
        : DateTime.parse(map['due_at'] as String).toLocal(),
    priority: TodoPriority.values.firstWhere(
      (value) => value.name == map['priority'],
      orElse: () => TodoPriority.normal,
    ),
    reminderEnabled: map['reminder_enabled'] == 1,
    completed: map['completed'] == 1,
    createdAt: map['created_at'] as String?,
    updatedAt: map['updated_at'] as String?,
  );

  Map<String, Object?> toMap() => {
    if (id != null) 'id': id,
    'title': title.trim(),
    'notes': notes.trim(),
    'due_at': dueAt?.toIso8601String(),
    'priority': priority.name,
    'reminder_enabled': reminderEnabled ? 1 : 0,
    'completed': completed ? 1 : 0,
    if (createdAt != null) 'created_at': createdAt,
  };
}

/// Priority displayed on a task card and saved with the task.
enum TodoPriority { low, normal, high }

/// Local task data plus the settings used to schedule its reminder.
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

  /// SQLite row ID, null until a new task is first saved.
  final int? id;

  /// Required short name shown in the task list and reminder notification.
  final String title;

  /// Optional supporting details shown when editing the task.
  final String notes;

  /// Optional local due date/time; a future value can trigger a reminder.
  final DateTime? dueAt;

  /// User-selected task priority.
  final TodoPriority priority;

  /// Whether the app should schedule a local notification for this task.
  final bool reminderEnabled;

  /// Whether the task is complete; completed tasks have no reminder.
  final bool completed;

  /// First-save timestamp retained when an existing task is edited.
  final String? createdAt;

  /// Last local save timestamp.
  final String? updatedAt;

  /// Converts a SQLite task row to a model, converting due time to local time.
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

  /// Converts this task into SQLite column values for insert or update.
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

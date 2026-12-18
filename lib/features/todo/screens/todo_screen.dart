import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../models/todo_task.dart';
import '../services/todo_notification_service.dart';

/// Categories selected by the To-Do list filter chips.
enum _TaskFilter { all, today, upcoming, completed }

/// Lists tasks and opens the task editor, with reminders scheduled locally.
class TodoScreen extends StatefulWidget {
  const TodoScreen({super.key, this.openTaskId});

  /// Optional task ID passed when the app is opened from a reminder notification.
  final int? openTaskId;

  @override
  State<TodoScreen> createState() => _TodoScreenState();
}

/// Loads SQLite tasks and coordinates edits with local notification scheduling.
class _TodoScreenState extends State<TodoScreen> {
  final _database = AppDatabase.instance;
  final _notifications = TodoNotificationService.instance;
  List<TodoTask> _tasks = [];
  _TaskFilter _filter = _TaskFilter.all;
  bool _loading = true;
  int? _openedTaskId;

  /// Loads persisted tasks and reconciles their reminders when the screen opens.
  @override
  void initState() {
    super.initState();
    _loadTasks();
  }

  /// Reads SQLite, repairs reminder schedules, and opens a tapped task if needed.
  Future<void> _loadTasks() async {
    try {
      final tasks = await _database.getTodoTasks();
      await _notifications.reconcile(tasks);
      if (!mounted) return;
      setState(() {
        _tasks = tasks;
        _loading = false;
      });
      final taskId = widget.openTaskId;
      if (taskId != null && taskId != _openedTaskId) {
        _openedTaskId = taskId;
        final matches = tasks.where((task) => task.id == taskId);
        if (matches.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _showTaskForm(task: matches.first);
          });
        }
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('Could not load your tasks: $error', error: true);
    }
  }

  /// Applies the selected all/today/upcoming/completed filter to loaded tasks.
  List<TodoTask> get _visibleTasks {
    final now = DateTime.now();
    return _tasks.where((task) {
      switch (_filter) {
        case _TaskFilter.all:
          return !task.completed;
        case _TaskFilter.today:
          return !task.completed &&
              task.dueAt != null &&
              task.dueAt!.year == now.year &&
              task.dueAt!.month == now.month &&
              task.dueAt!.day == now.day;
        case _TaskFilter.upcoming:
          return !task.completed &&
              task.dueAt != null &&
              task.dueAt!.isAfter(DateTime(now.year, now.month, now.day + 1));
        case _TaskFilter.completed:
          return task.completed;
      }
    }).toList();
  }

  /// Opens add/edit dialog, validates permissions, persists, then schedules reminder.
  Future<void> _showTaskForm({TodoTask? task}) async {
    final result = await showDialog<TodoTask>(
      context: context,
      builder: (_) => _TaskFormDialog(task: task),
    );
    if (result == null || !mounted) return;

    final reminderEnabled =
        result.dueAt != null && result.dueAt!.isAfter(DateTime.now());
    var reminderMessage = '';
    if (result.dueAt != null && !reminderEnabled) {
      reminderMessage =
          'Task saved. Its due time has passed, so no reminder was scheduled.';
    } else if (reminderEnabled) {
      final notificationsAllowed = await _notifications
          .requestNotificationPermission();
      if (!notificationsAllowed) {
        reminderMessage =
            'Task saved. Allow notifications in Settings to get reminders.';
      } else {
        final exactAllowed = await _notifications.requestExactAlarmPermission();
        if (!exactAllowed) {
          reminderMessage = 'Reminder saved; Android may deliver it a little after the selected time.';
        }
      }
    }

    final saved = TodoTask(
      id: result.id,
      title: result.title,
      notes: result.notes,
      dueAt: result.dueAt,
      priority: result.priority,
      reminderEnabled: reminderEnabled,
      completed: result.completed,
      createdAt: result.createdAt,
    );
    final id = await _database.saveTodoTask(saved);
    final persisted = TodoTask(
      id: id,
      title: saved.title,
      notes: saved.notes,
      dueAt: saved.dueAt,
      priority: saved.priority,
      reminderEnabled: saved.reminderEnabled,
      completed: saved.completed,
      createdAt: saved.createdAt,
    );
    if (persisted.reminderEnabled) {
      final exact = await _notifications.schedule(persisted);
      if (!exact && reminderMessage.isEmpty) {
        reminderMessage = 'Reminder saved; Android may deliver it a little after the selected time.';
      }
    } else if (id > 0) {
      await _notifications.cancel(id);
    }
    await _loadTasks();
    if (reminderMessage.isNotEmpty) _message(reminderMessage);
  }

  /// Persists completion and cancels or restores the task's scheduled reminder.
  Future<void> _complete(TodoTask task, bool completed) async {
    final id = task.id;
    if (id == null) return;
    await _database.setTodoTaskCompleted(id, completed);
    if (completed) {
      await _notifications.cancel(id);
    } else if (task.reminderEnabled) {
      await _notifications.schedule(task);
    }
    await _loadTasks();
  }

  /// Confirms deletion, removes the task from SQLite, and cancels its reminder.
  Future<void> _delete(TodoTask task) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text('“${task.title}” will be permanently deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (shouldDelete != true || task.id == null) return;
    await _notifications.cancel(task.id!);
    await _database.deleteTodoTask(task.id!);
    await _loadTasks();
  }

  /// Shows an operation result as a snackbar.
  void _message(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error ? AppTheme.red : null,
      ),
    );
  }

  /// Builds filters, counts, and task cards from the currently loaded tasks.
  @override
  Widget build(BuildContext context) {
    final activeCount = _tasks.where((task) => !task.completed).length;
    final dueToday = _tasks.where((task) {
      final due = task.dueAt;
      final now = DateTime.now();
      return !task.completed &&
          due != null &&
          due.year == now.year &&
          due.month == now.month &&
          due.day == now.day;
    }).length;
    final visible = _visibleTasks;

    return Scaffold(
      appBar: AppBar(title: const Text('To-Do List')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showTaskForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add task'),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadTasks,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                  children: [
                    _SummaryCard(activeCount: activeCount, dueToday: dueToday),
                    const SizedBox(height: 20),
                    SegmentedButton<_TaskFilter>(
                      segments: const [
                        ButtonSegment(
                          value: _TaskFilter.all,
                          label: Text('Active'),
                        ),
                        ButtonSegment(
                          value: _TaskFilter.today,
                          label: Text('Today'),
                        ),
                        ButtonSegment(
                          value: _TaskFilter.upcoming,
                          label: Text('Upcoming'),
                        ),
                        ButtonSegment(
                          value: _TaskFilter.completed,
                          label: Text('Done'),
                        ),
                      ],
                      selected: {_filter},
                      showSelectedIcon: false,
                      onSelectionChanged: (selection) =>
                          setState(() => _filter = selection.first),
                    ),
                    const SizedBox(height: 16),
                    if (visible.isEmpty)
                      _EmptyTasks(filter: _filter, onAdd: () => _showTaskForm())
                    else
                      ...visible.map(
                        (task) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _TaskCard(
                            task: task,
                            onChanged: (value) => _complete(task, value),
                            onTap: () => _showTaskForm(task: task),
                            onDelete: () => _delete(task),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.activeCount, required this.dueToday});
  final int activeCount;
  final int dueToday;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(
        colors: [Color(0xFF4388C9), Color(0xFF67A4DC)],
      ),
    ),
    child: Row(
      children: [
        const Icon(Icons.checklist_rounded, color: Colors.white, size: 34),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$activeCount active ${activeCount == 1 ? 'task' : 'tasks'}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$dueToday due today',
                style: const TextStyle(color: Color(0xFFE8F3FF), fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _EmptyTasks extends StatelessWidget {
  const _EmptyTasks({required this.filter, required this.onAdd});
  final _TaskFilter filter;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final isCompleted = filter == _TaskFilter.completed;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 45),
      child: Column(
        children: [
          Icon(
            isCompleted ? Icons.task_alt_rounded : Icons.event_note_rounded,
            size: 50,
            color: const Color(0xFFB4B7C6),
          ),
          const SizedBox(height: 12),
          Text(
            isCompleted ? 'No completed tasks yet' : 'Nothing on your list',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppTheme.navy,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isCompleted
                ? 'Finished tasks will show here.'
                : 'Add a task and choose when to be reminded.',
            style: const TextStyle(color: Color(0xFF77798B), fontSize: 12),
          ),
          if (filter == _TaskFilter.all) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Add your first task'),
            ),
          ],
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.onChanged,
    required this.onTap,
    required this.onDelete,
  });
  final TodoTask task;
  final ValueChanged<bool> onChanged;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final due = task.dueAt;
    final priorityColor = switch (task.priority) {
      TodoPriority.low => const Color(0xFF288B69),
      TodoPriority.normal => const Color(0xFF77798B),
      TodoPriority.high => AppTheme.red,
    };
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(7, 8, 8, 8),
          child: Row(
            children: [
              Checkbox(
                value: task.completed,
                onChanged: (value) => onChanged(value ?? false),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.navy,
                        decoration: task.completed
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    if (task.notes.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        task.notes,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF77798B),
                        ),
                      ),
                    ],
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        if (due != null)
                          _MetaLabel(
                            icon: Icons.schedule_rounded,
                            text: _formatDue(due),
                          ),
                        if (task.reminderEnabled)
                          const _MetaLabel(
                            icon: Icons.notifications_active_outlined,
                            text: 'Reminder',
                          ),
                        _MetaLabel(
                          icon: Icons.flag_outlined,
                          text: task.priority.name,
                          color: priorityColor,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (action) {
                  if (action == 'delete') onDelete();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _formatDue(DateTime value) {
    final date =
        '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
    final time = TimeOfDay.fromDateTime(value).formatTime();
    return '$date · $time';
  }
}

extension on TimeOfDay {
  String formatTime() {
    final hour12 = hourOfPeriod == 0 ? 12 : hourOfPeriod;
    final minuteText = minute.toString().padLeft(2, '0');
    return '$hour12:$minuteText ${period == DayPeriod.am ? 'AM' : 'PM'}';
  }
}

class _MetaLabel extends StatelessWidget {
  const _MetaLabel({
    required this.icon,
    required this.text,
    this.color = const Color(0xFF77798B),
  });
  final IconData icon;
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 13, color: color),
      const SizedBox(width: 3),
      Text(text, style: TextStyle(fontSize: 10, color: color)),
    ],
  );
}

class _TaskFormDialog extends StatefulWidget {
  const _TaskFormDialog({this.task});
  final TodoTask? task;
  @override
  State<_TaskFormDialog> createState() => _TaskFormDialogState();
}

class _TaskFormDialogState extends State<_TaskFormDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _notesController;
  DateTime? _dueAt;
  TodoPriority _priority = TodoPriority.normal;
  String? _error;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _titleController = TextEditingController(text: task?.title ?? '');
    _notesController = TextEditingController(text: task?.notes ?? '');
    _dueAt = task?.dueAt;
    _priority = task?.priority ?? TodoPriority.normal;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  /// Picks a due date/time; task reminders use this saved timestamp automatically.
  Future<void> _pickDue() async {
    final now = DateTime.now();
    final initial = _dueAt ?? now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    setState(() {
      _dueAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      _error = null;
    });
  }

  /// Validates form values and returns a task object to the screen's save flow.
  void _save() {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Enter a task name.');
      return;
    }
    Navigator.pop(
      context,
      TodoTask(
        id: widget.task?.id,
        title: title,
        notes: _notesController.text.trim(),
        dueAt: _dueAt,
        priority: _priority,
        reminderEnabled: _dueAt != null && _dueAt!.isAfter(DateTime.now()),
        completed: widget.task?.completed ?? false,
        createdAt: widget.task?.createdAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.task == null ? 'Add task' : 'Edit task'),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _titleController,
              autofocus: true,
              maxLength: 100,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Task name *',
                hintText: 'e.g. Pay electricity bill',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notesController,
              maxLines: 2,
              maxLength: 300,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<TodoPriority>(
              initialValue: _priority,
              decoration: const InputDecoration(labelText: 'Priority'),
              items: TodoPriority.values
                  .map(
                    (priority) => DropdownMenuItem(
                      value: priority,
                      child: Text(_capitalize(priority.name)),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _priority = value);
              },
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _pickDue,
              icon: const Icon(Icons.calendar_month_outlined),
              label: Text(
                _dueAt == null
                    ? 'Add due date & time'
                    : _TaskCard._formatDue(_dueAt!),
              ),
            ),
            if (_dueAt != null)
              TextButton(
                onPressed: () => setState(() {
                  _dueAt = null;
                }),
                child: const Text('Clear due date'),
              ),
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'A reminder is added automatically when you set a future due date and time.',
                style: TextStyle(fontSize: 11, color: Color(0xFF77798B)),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppTheme.red, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save task')),
    ],
  );

  static String _capitalize(String value) =>
      '${value[0].toUpperCase()}${value.substring(1)}';
}

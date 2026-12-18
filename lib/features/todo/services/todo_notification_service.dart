import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../../app/app_navigation.dart';
import '../models/todo_task.dart';
import '../screens/todo_screen.dart';

/// Schedules and opens reminders for To-Do tasks using Android local notifications.
/// The To-Do screen calls this after saving tasks and when it reloads its list.
class TodoNotificationService {
  TodoNotificationService._();
  static final instance = TodoNotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  int? _initialTaskId;

  /// Returns and clears the task ID that launched the app from a notification.
  int? takeInitialTaskId() {
    final id = _initialTaskId;
    _initialTaskId = null;
    return id;
  }

  /// Initializes time-zone data and notification callbacks once per app process.
  Future<void> initialize() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Etc/UTC'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: _onNotificationTap,
    );
    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp ?? false) {
      _initialTaskId = int.tryParse(
        launchDetails?.notificationResponse?.payload ?? '',
      );
    }
    _initialized = true;
  }

  /// Opens the To-Do screen for the task when a user taps its notification.
  void _onNotificationTap(NotificationResponse response) {
    final id = int.tryParse(response.payload ?? '');
    final navigator = appNavigatorKey.currentState;
    if (id == null || navigator == null) return;
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => TodoScreen(openTaskId: id)),
    );
  }

  /// Requests Android notification permission before a reminder is scheduled.
  Future<bool> requestNotificationPermission() async {
    await initialize();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? true;
  }

  /// Requests exact-alarm access when Android requires it for precise reminders.
  Future<bool> requestExactAlarmPermission() async {
    await initialize();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return true;
    final canSchedule = await android.canScheduleExactNotifications();
    if (canSchedule == null || canSchedule) return true;
    await android.requestExactAlarmsPermission();
    return await android.canScheduleExactNotifications() ?? false;
  }

  /// Schedules a future task reminder, or cancels it when it is invalid/inactive.
  Future<bool> schedule(TodoTask task) async {
    await initialize();
    final dueAt = task.dueAt;
    final id = task.id;
    if (!task.reminderEnabled ||
        task.completed ||
        dueAt == null ||
        id == null) {
      if (id != null) await cancel(id);
      return true;
    }
    if (!dueAt.isAfter(DateTime.now())) {
      await cancel(id);
      return false;
    }

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null &&
        !(await android.areNotificationsEnabled() ?? false)) {
      return false;
    }
    final exact = android == null
        ? true
        : await android.canScheduleExactNotifications() ?? true;

    await _plugin.zonedSchedule(
      id: id,
      title: 'MyLife task reminder',
      body: task.title,
      scheduledDate: tz.TZDateTime.from(dueAt, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'mylife_todo_reminders',
          'To-Do reminders',
          channelDescription: 'Reminders for your MyLife tasks',
          importance: Importance.max,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      payload: '$id',
    );
    return exact;
  }

  /// Removes the scheduled reminder associated with a task database ID.
  Future<void> cancel(int id) async {
    await initialize();
    await _plugin.cancel(id: id);
  }

  /// Rebuilds scheduled reminders from persisted tasks after app launch/restore.
  Future<void> reconcile(List<TodoTask> tasks) async {
    await initialize();
    for (final task in tasks) {
      if (!task.reminderEnabled || task.completed || task.dueAt == null) {
        if (task.id != null) await cancel(task.id!);
      } else {
        await schedule(task);
      }
    }
  }
}

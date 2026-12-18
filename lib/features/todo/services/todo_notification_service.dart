import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../../app/app_navigation.dart';
import '../models/todo_task.dart';
import '../screens/todo_screen.dart';

class TodoNotificationService {
  TodoNotificationService._();
  static final instance = TodoNotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  int? _initialTaskId;

  int? takeInitialTaskId() {
    final id = _initialTaskId;
    _initialTaskId = null;
    return id;
  }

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

  void _onNotificationTap(NotificationResponse response) {
    final id = int.tryParse(response.payload ?? '');
    final navigator = appNavigatorKey.currentState;
    if (id == null || navigator == null) return;
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => TodoScreen(openTaskId: id)),
    );
  }

  Future<bool> requestNotificationPermission() async {
    await initialize();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? true;
  }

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

  Future<void> cancel(int id) async {
    await initialize();
    await _plugin.cancel(id: id);
  }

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

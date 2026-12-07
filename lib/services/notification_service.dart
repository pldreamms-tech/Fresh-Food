import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../logic/expiry.dart';
import '../logic/reminder_frequency.dart';
import '../models/food_item.dart';

/// Schedules one reminder per food: 09:00 on the day 30 days before expiry.
/// If that morning has already passed, the caller can ask for an immediate one.
class ReminderAccess {
  const ReminderAccess({required this.notificationsEnabled, required this.exactAlarm});

  /// From NotificationManagerCompat.areNotificationsEnabled(). Null if the system could not be asked.
  final bool? notificationsEnabled;

  /// Separate from notifications. Reminders still fire without it, only less punctually.
  final bool exactAlarm;
}

class NotificationService {
  NotificationService({required this.onOpen});

  static const _systemChannel = MethodChannel('com.baoxianji/system');
  static const channelId = 'baoxianji_expiry';

  final void Function(int id) onOpen;
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  bool ready = false;
  int? _launchFoodId;

  Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (_) {
        tz.setLocalLocation(tz.getLocation('Asia/Shanghai'));
      }
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_baoxianji'),
      );
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          final id = int.tryParse(response.payload ?? '');
          if (id != null) onOpen(id);
        },
      );
      await _android?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          '保质期提醒',
          description: '食物到期前一个月提醒',
          importance: Importance.high,
        ),
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        _launchFoodId = int.tryParse(launch?.notificationResponse?.payload ?? '');
      }
      ready = true;
    } catch (_) {
      ready = false;
    }
  }

  int? takeLaunchId() {
    final id = _launchFoodId;
    _launchFoodId = null;
    return id;
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Reads the real notification switch. Does not cache a previous false.
  Future<ReminderAccess> refreshAccess() async {
    return ReminderAccess(
      notificationsEnabled: await _notificationsEnabled(),
      exactAlarm: await _exactAlarm(),
    );
  }

  Future<bool> areEnabled() async {
    final enabled = await _notificationsEnabled();
    return enabled ?? false;
  }

  /// Asks for POST_NOTIFICATIONS only when the system says notifications are off.
  /// The answer is always re-read from NotificationManager, never from the request result alone.
  Future<bool> ensurePermission() async {
    final already = await _notificationsEnabled();
    if (already == true) return true;
    try {
      await _android?.requestNotificationsPermission();
    } catch (_) {}
    final enabled = await _notificationsEnabled();
    return enabled ?? false;
  }

  Future<bool> exactAlarmAllowed() => _exactAlarm();

  Future<bool> showTestNotification() async {
    try {
      await _android?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          '保质期提醒',
          description: '食物到期前一个月提醒',
          importance: Importance.high,
        ),
      );
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          '保质期提醒',
          channelDescription: '食物到期前一个月提醒',
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          icon: 'ic_stat_baoxianji',
        ),
      );
      await _plugin.show(
        id: 900001,
        title: '保质期提醒',
        body: '这是一条测试提醒，说明通知是通的。',
        notificationDetails: details,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> openNotificationSettings() async {
    try {
      final opened = await _systemChannel.invokeMethod<bool>('openNotificationSettings');
      if (opened == true) return;
    } catch (_) {}
    try {
      await _plugin.openAppNotificationSettings();
    } catch (_) {}
  }

  Future<bool?> _notificationsEnabled() async {
    try {
      final native = await _systemChannel.invokeMethod<bool>('areNotificationsEnabled');
      if (native != null) return native;
    } catch (_) {}
    try {
      return await _android?.areNotificationsEnabled();
    } catch (_) {
      return null;
    }
  }

  Future<bool> _exactAlarm() async {
    try {
      return await _android?.canScheduleExactNotifications() ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> reconcile(
    List<FoodItem> items, {
    SoonFrequency frequency = SoonFrequency.once,
    bool replaceSkipped = false,
  }) async {
    for (final item in items) {
      if (!item.isActive) {
        await cancel(item.id);
        continue;
      }
      await sync(item, allowImmediate: false, frequency: frequency, replaceSkipped: replaceSkipped);
    }
  }

  Future<void> sync(
    FoodItem item, {
    required bool allowImmediate,
    SoonFrequency frequency = SoonFrequency.once,
    bool replaceSkipped = false,
  }) async {
    final id = item.id;
    if (!ready || id == null) return;
    if (!item.isActive) {
      await cancel(id);
      return;
    }
    final plan = planInApp(
      expiry: item.expiryDate,
      now: DateTime.now(),
      frequency: frequency,
      allowImmediate: allowImmediate,
      replaceSkipped: replaceSkipped,
      remindOn: item.remindOn,
    );
    if (plan.kind == InAppKind.leave) return;
    await cancel(id);
    final when = plan.at;
    if (plan.kind == InAppKind.cancel || when == null) return;
    await _schedule(
      id: id,
      body: notificationBody(item.name, daysRemaining(item.expiryDate, when)),
      when: when,
      daily: plan.kind == InAppKind.daily,
    );
  }

  Future<void> cancel(int? id) async {
    if (!ready || id == null) return;
    try {
      await _plugin.cancel(id: id);
    } catch (_) {}
  }

  Future<void> _schedule({
    required int id,
    required String body,
    required DateTime when,
    bool daily = false,
  }) async {
    final scheduled = tz.TZDateTime(
      tz.local,
      when.year,
      when.month,
      when.day,
      when.hour,
      when.minute,
      when.second,
    );
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        '保质期提醒',
        channelDescription: '食物到期前一个月提醒',
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        icon: 'ic_stat_baoxianji',
        largeIcon: const DrawableResourceAndroidBitmap('ic_notif_large'),
        styleInformation: BigTextStyleInformation(body),
        color: const Color(0xFFE36B43),
      ),
    );
    final mode = await _scheduleMode();
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: '保质期提醒',
        body: body,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: mode,
        payload: '$id',
        matchDateTimeComponents: daily ? DateTimeComponents.time : null,
      );
    } catch (_) {
      if (mode == AndroidScheduleMode.inexactAllowWhileIdle) return;
      await _plugin.zonedSchedule(
        id: id,
        title: '保质期提醒',
        body: body,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: '$id',
        matchDateTimeComponents: daily ? DateTimeComponents.time : null,
      );
    }
  }

  Future<AndroidScheduleMode> _scheduleMode() async {
    final canExact = await _android?.canScheduleExactNotifications() ?? false;
    if (canExact) return AndroidScheduleMode.exactAllowWhileIdle;
    return AndroidScheduleMode.inexactAllowWhileIdle;
  }
}

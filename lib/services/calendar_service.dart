import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/calendar_when.dart';
import '../logic/expiry.dart';
import '../logic/reminder_frequency.dart' show SoonFrequency, calendarEventDescription, planCalendarWrite, soonFrequencyFromStorage, soonFrequencyStorage;
import '../models/food_item.dart';

class CalendarWriteResult {
  const CalendarWriteResult({required this.ok, this.reason});

  final bool ok;
  final String? reason;

  bool get denied => reason == 'denied';
  bool get noCalendar => reason == 'no-calendar';

  static const failed = CalendarWriteResult(ok: false, reason: 'failed');
}

class ReminderTestResult {
  const ReminderTestResult({
    required this.notificationSent,
    required this.calendarWritten,
    required this.calendarDenied,
    required this.noCalendar,
    required this.calendarEnabled,
  });

  final bool notificationSent;
  final bool calendarWritten;
  final bool calendarDenied;
  final bool noCalendar;
  final bool calendarEnabled;
}

class CalendarToggleResult {
  const CalendarToggleResult({required this.on, this.message});

  final bool on;
  final String? message;
}

/// System calendar reminders. Only events this app created are updated or removed.
class CalendarService {
  CalendarService({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('com.baoxianji/system');

  static const _enabledKey = 'calendar_reminders_enabled';
  static const _frequencyKey = 'soon_reminder_frequency';
  static const testSyncId = '__test__';

  final MethodChannel _channel;

  Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_enabledKey) ?? true;
  }

  Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, value);
  }

  Future<SoonFrequency> frequency() async {
    final prefs = await SharedPreferences.getInstance();
    return soonFrequencyFromStorage(prefs.getString(_frequencyKey));
  }

  Future<void> setFrequency(SoonFrequency value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_frequencyKey, soonFrequencyStorage(value));
  }

  Future<bool> hasPermission() async {
    final status = await Permission.calendarFullAccess.status;
    return status.isGranted;
  }

  Future<bool> requestPermission() async {
    final status = await Permission.calendarFullAccess.request();
    return status.isGranted;
  }

  Future<void> openPermissionSettings() => openAppSettings();

  Future<CalendarWriteResult> upsertFood(FoodItem item, {required bool allowSoon}) async {
    if (!await isEnabled() || !await hasPermission()) return const CalendarWriteResult(ok: true);
    if (!item.isActive || item.syncId.isEmpty) {
      await deleteFood(item.syncId);
      return const CalendarWriteResult(ok: true);
    }
    final chosen = await frequency();
    final plan = planCalendarWrite(
      expiry: item.expiryDate,
      now: DateTime.now(),
      frequency: chosen,
      allowSoon: allowSoon,
      remindOn: item.remindOn,
    );
    if (plan.dropsSeries) {
      await _dropSeries(item.syncId);
      return const CalendarWriteResult(ok: true);
    }
    final start = plan.start;
    if (start == null) return const CalendarWriteResult(ok: true);
    return _upsert(
      syncId: item.syncId,
      title: calendarEventTitle(item.name),
      description: calendarEventDescription(
        expiryDay: formatYmd(item.expiryDate),
        location: item.location,
        frequency: chosen,
      ),
      start: start,
      repeatDays: plan.repeatDays,
    );
  }

  Future<void> _dropSeries(String syncId) async {
    if (!await hasPermission()) return;
    try {
      await _channel.invokeMethod<Object>('dropRepeatingCalendarEvent', {'syncId': syncId});
    } catch (_) {}
  }

  Future<void> deleteFood(String syncId) async {
    if (syncId.isEmpty || !await hasPermission()) return;
    try {
      await _channel.invokeMethod<Object>('deleteCalendarEvent', {'syncId': syncId});
    } catch (_) {}
  }

  Future<void> deleteAllOwned() async {
    if (!await hasPermission()) return;
    try {
      await _channel.invokeMethod<Object>('deleteAllCalendarEvents');
    } catch (_) {}
  }

  Future<void> deleteTest() async {
    if (!await hasPermission()) return;
    try {
      await _channel.invokeMethod<Object>('deleteCalendarEvent', {'syncId': testSyncId});
    } catch (_) {}
  }

  Future<void> deleteExpiredTests() async {
    if (!await hasPermission()) return;
    try {
      await _channel.invokeMethod<Object>('deleteExpiredCalendarTests');
    } catch (_) {}
  }

  Future<String?> reconcile(List<FoodItem> items, {required bool allowSoon, Set<int> soonIds = const {}}) async {
    if (!await isEnabled() || !await hasPermission()) return null;
    String? hint;
    for (final item in items) {
      if (item.syncId.isEmpty) continue;
      final soon = allowSoon || (item.id != null && soonIds.contains(item.id));
      final result = await upsertFood(item, allowSoon: soon);
      if (result.noCalendar) {
        hint = '系统不允许创建保鲜记自己的日历，这次没有写入。请先在系统里准备好一个可写日历后再试。不会改动你已有的其他日程。';
        break;
      }
    }
    await deleteExpiredTests();
    return hint;
  }

  Future<CalendarWriteResult> writeTest() async {
    if (!await isEnabled()) return const CalendarWriteResult(ok: false, reason: 'disabled');
    final granted = await hasPermission() || await requestPermission();
    if (!granted) return const CalendarWriteResult(ok: false, reason: 'denied');
    await deleteTest();
    return _upsert(
      syncId: testSyncId,
      title: '保鲜记：这是一条测试提醒',
      description: '用来确认系统日历的闹钟提醒能响。点完测试结果后，保鲜记会删掉这条日程。',
      start: DateTime.now().add(const Duration(minutes: 2)),
      repeatDays: 0,
    );
  }

  Future<CalendarWriteResult> _upsert({
    required String syncId,
    required String title,
    required String description,
    required DateTime start,
    int repeatDays = 0,
  }) async {
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>('upsertCalendarEvent', {
        'syncId': syncId,
        'title': title,
        'description': description,
        'startMillis': start.millisecondsSinceEpoch,
        'repeatDays': repeatDays,
      });
      final ok = raw?['ok'] == true;
      final reason = raw?['reason'] as String?;
      return CalendarWriteResult(ok: ok, reason: ok ? null : (reason ?? 'failed'));
    } catch (_) {
      return CalendarWriteResult.failed;
    }
  }
}

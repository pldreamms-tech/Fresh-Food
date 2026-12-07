import 'expiry.dart';

/// When a system-calendar reminder should start.
///
/// The planned time is 09:00 on the day 30 days before expiry.
/// If that moment is still ahead, use it.
/// If it has already passed and [allowSoon] is true, use today at 09:00 when
/// that is still at least two minutes away, otherwise about two minutes from now.
/// Opening the app later passes [allowSoon] false so a past reminder is not created again.
DateTime? calendarEventStart({
  required DateTime expiry,
  required DateTime now,
  required bool allowSoon,
  DateTime? remindOn,
}) {
  final planned = plannedReminderAt(expiry, remindOn: remindOn);
  if (planned.isAfter(now.add(const Duration(minutes: 1)))) return planned;
  if (!allowSoon) return null;
  final todayNine = DateTime(now.year, now.month, now.day, 9);
  if (todayNine.isAfter(now.add(const Duration(minutes: 2)))) return todayNine;
  return now.add(const Duration(minutes: 2));
}

String calendarEventTitle(String name) => '保鲜记：$name即将到期';

import 'calendar_when.dart';
import 'expiry.dart';

/// How often a food keeps reminding after it enters the 30-day window.
enum SoonFrequency { once, daily, every3 }

SoonFrequency soonFrequencyFromStorage(String? raw) => switch (raw) {
  'daily' => SoonFrequency.daily,
  'every3' => SoonFrequency.every3,
  _ => SoonFrequency.once,
};

String soonFrequencyStorage(SoonFrequency frequency) => switch (frequency) {
  SoonFrequency.once => 'once',
  SoonFrequency.daily => 'daily',
  SoonFrequency.every3 => 'every3',
};

int repeatIntervalDays(SoonFrequency frequency) => switch (frequency) {
  SoonFrequency.once => 0,
  SoonFrequency.daily => 1,
  SoonFrequency.every3 => 3,
};

/// The next 09:00 that has not started yet. Today at 09:00 if it is still ahead.
DateTime nextMorningNine(DateTime now) {
  final todayNine = DateTime(now.year, now.month, now.day, 9);
  if (todayNine.isAfter(now)) return todayNine;
  return DateTime(now.year, now.month, now.day + 1, 9);
}

enum CalendarAction { upsert, dropSeries }

class CalendarWritePlan {
  const CalendarWritePlan.upsert(this.start, this.repeatDays) : action = CalendarAction.upsert;

  const CalendarWritePlan.dropSeries() : action = CalendarAction.dropSeries, start = null, repeatDays = 0;

  final CalendarAction action;
  final DateTime? start;
  final int repeatDays;

  bool get dropsSeries => action == CalendarAction.dropSeries;
}

/// Foods still outside the 30-day window keep their first reminder at 09:00
/// thirty days before expiry. After that morning, or when the food is saved
/// already inside the window, [frequency] decides what happens next.
///
/// [SoonFrequency.once] matches the previous behavior: a single alarm, and
/// opening the app later does not create another one.
/// Daily and every-three-days start a calendar series at the planned morning,
/// or at the next 09:00 once that morning has passed, so the calendar rings
/// on its own.
CalendarWritePlan planCalendarWrite({
  required DateTime expiry,
  required DateTime now,
  required SoonFrequency frequency,
  required bool allowSoon,
  DateTime? remindOn,
}) {
  final planned = plannedReminderAt(expiry, remindOn: remindOn);
  final beforeWindow = planned.isAfter(now.add(const Duration(minutes: 1)));
  if (beforeWindow) {
    return CalendarWritePlan.upsert(planned, repeatIntervalDays(frequency));
  }
  if (frequency == SoonFrequency.once) {
    if (!allowSoon) return const CalendarWritePlan.dropSeries();
    final start = calendarEventStart(expiry: expiry, now: now, allowSoon: true, remindOn: remindOn);
    return CalendarWritePlan.upsert(start!, 0);
  }
  return CalendarWritePlan.upsert(nextMorningNine(now), repeatIntervalDays(frequency));
}

String calendarEventDescription({
  required String expiryDay,
  required String location,
  required SoonFrequency frequency,
}) {
  final place = location.trim().isEmpty ? '未填写' : location.trim();
  final rhythm = switch (frequency) {
    SoonFrequency.once => '这条提醒由保鲜记写入系统日历，并已打开闹钟提醒，到点由日历闹钟响。',
    SoonFrequency.daily => '进入临期后，每天上午 9 点由日历闹钟提醒，直到这条食物点了已吃完。闹钟已打开。',
    SoonFrequency.every3 => '进入临期后，每三天的上午 9 点由日历闹钟提醒，直到这条食物点了已吃完。闹钟已打开。',
  };
  return '到期日：$expiryDay。存放位置：$place。$rhythm';
}

enum InAppKind { leave, cancel, once, daily }

class InAppPlan {
  const InAppPlan(this.kind, [this.at]);

  final InAppKind kind;
  final DateTime? at;
}

/// In-app notifications follow the same moments when they can.
/// A daily repeat is only armed once the next ring is the coming 09:00,
/// because the system notification repeater cannot wait until a later start date.
/// Every three days schedules the next morning; the calendar series keeps going.
InAppPlan planInApp({
  required DateTime expiry,
  required DateTime now,
  required SoonFrequency frequency,
  required bool allowImmediate,
  required bool replaceSkipped,
  DateTime? remindOn,
}) {
  final calendar = planCalendarWrite(
    expiry: expiry,
    now: now,
    frequency: frequency,
    allowSoon: allowImmediate,
    remindOn: remindOn,
  );
  if (frequency == SoonFrequency.once) {
    final reminder = planReminder(expiry: expiry, now: now, allowImmediate: allowImmediate, remindOn: remindOn);
    if (reminder is ReminderFire) return InAppPlan(InAppKind.once, reminder.at);
    return InAppPlan(replaceSkipped ? InAppKind.cancel : InAppKind.leave);
  }
  final start = calendar.start!;
  if (frequency == SoonFrequency.daily && !start.isAfter(nextMorningNine(now))) {
    return InAppPlan(InAppKind.daily, start);
  }
  return InAppPlan(InAppKind.once, start);
}

import 'package:baoxianji/logic/calendar_when.dart';
import 'package:baoxianji/logic/reminder_frequency.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('calendar reminder is 09:00 thirty days before expiry', () {
    final start = calendarEventStart(
      expiry: DateTime(2027, 1, 2),
      now: DateTime(2026, 12, 1, 8),
      allowSoon: false,
    );
    expect(start, DateTime(2026, 12, 3, 9));
  });

  test('a save inside the window reminds soon, and later opens do not', () {
    final now = DateTime(2026, 12, 5, 15, 10);
    final soon = calendarEventStart(expiry: DateTime(2026, 12, 20), now: now, allowSoon: true);
    expect(soon, now.add(const Duration(minutes: 2)));

    final today = calendarEventStart(
      expiry: DateTime(2026, 12, 20),
      now: DateTime(2026, 12, 5, 8),
      allowSoon: true,
    );
    expect(today, DateTime(2026, 12, 5, 9));

    expect(
      calendarEventStart(expiry: DateTime(2026, 12, 20), now: now, allowSoon: false),
      isNull,
    );
  });

  test('calendar title names the food', () {
    expect(calendarEventTitle('纯牛奶'), '保鲜记：纯牛奶即将到期');
  });

  test('before the window, every frequency still starts thirty days early', () {
    final expiry = DateTime(2027, 1, 2);
    final now = DateTime(2026, 12, 1, 8);
    for (final frequency in SoonFrequency.values) {
      final plan = planCalendarWrite(expiry: expiry, now: now, frequency: frequency, allowSoon: false);
      expect(plan.start, DateTime(2026, 12, 3, 9));
      expect(plan.repeatDays, repeatIntervalDays(frequency));
    }
  });

  test('once inside the window does not write another alarm on a later open', () {
    final plan = planCalendarWrite(
      expiry: DateTime(2026, 12, 20),
      now: DateTime(2026, 12, 5, 15),
      frequency: SoonFrequency.once,
      allowSoon: false,
    );
    expect(plan.dropsSeries, isTrue);
    expect(plan.start, isNull);
  });

  test('daily and every three days continue from the next 09:00', () {
    final afternoon = DateTime(2026, 12, 5, 15, 10);
    final daily = planCalendarWrite(
      expiry: DateTime(2026, 12, 20),
      now: afternoon,
      frequency: SoonFrequency.daily,
      allowSoon: false,
    );
    expect(daily.start, DateTime(2026, 12, 6, 9));
    expect(daily.repeatDays, 1);

    final morning = planCalendarWrite(
      expiry: DateTime(2026, 12, 20),
      now: DateTime(2026, 12, 5, 8),
      frequency: SoonFrequency.every3,
      allowSoon: false,
    );
    expect(morning.start, DateTime(2026, 12, 5, 9));
    expect(morning.repeatDays, 3);
  });

  test('daily in-app repeat waits until the coming morning when the first ring is later', () {
    final early = planInApp(
      expiry: DateTime(2027, 1, 2),
      now: DateTime(2026, 12, 1, 8),
      frequency: SoonFrequency.daily,
      allowImmediate: false,
      replaceSkipped: false,
    );
    expect(early.kind, InAppKind.once);
    expect(early.at, DateTime(2026, 12, 3, 9));

    final repeating = planInApp(
      expiry: DateTime(2026, 12, 20),
      now: DateTime(2026, 12, 5, 15),
      frequency: SoonFrequency.daily,
      allowImmediate: false,
      replaceSkipped: false,
    );
    expect(repeating.kind, InAppKind.daily);
    expect(repeating.at, DateTime(2026, 12, 6, 9));
  });
}

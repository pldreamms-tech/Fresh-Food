import 'package:baoxianji/logic/expiry.dart';
import 'package:baoxianji/models/food_item.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 12, 5, 15);

  test('days remaining ignores the clock time', () {
    expect(daysRemaining(DateTime(2027, 1, 2, 23), today), 28);
    expect(daysRemaining(DateTime(2026, 12, 5, 1), today), 0);
    expect(daysRemaining(DateTime(2026, 12, 3), today), -2);
  });

  test('status uses a 30 day window', () {
    expect(foodStatus(DateTime(2027, 1, 19), today), FoodStatus.fresh);
    expect(foodStatus(DateTime(2027, 1, 4), today), FoodStatus.soon);
    expect(foodStatus(DateTime(2026, 12, 5), today), FoodStatus.soon);
    expect(foodStatus(DateTime(2026, 12, 3), today), FoodStatus.expired);
    expect(statusLabel(FoodStatus.fresh), '正常');
    expect(statusLabel(FoodStatus.soon), '即将到期');
    expect(statusLabel(FoodStatus.expired), '已过期');
  });

  test('reminder is 09:00 thirty days before expiry', () {
    final plan = planReminder(
      expiry: DateTime(2027, 1, 14),
      now: DateTime(2026, 12, 5, 8),
      allowImmediate: true,
    );
    expect(plan, isA<ReminderFire>());
    final fire = plan as ReminderFire;
    expect(fire.immediate, isFalse);
    expect(fire.at, DateTime(2026, 12, 15, 9));
    expect(fire.daysAtFire, 30);
    expect(notificationBody('纯牛奶', fire.daysAtFire), '纯牛奶还有 30 天到期，记得尽快食用。');
  });

  test('less than a month left reminds immediately only when just saved', () {
    final expiry = DateTime(2026, 12, 20);
    final now = DateTime(2026, 12, 5, 11);
    final immediate = planReminder(expiry: expiry, now: now, allowImmediate: true) as ReminderFire;
    expect(immediate.immediate, isTrue);
    expect(immediate.daysAtFire, 15);
    expect(immediate.at.difference(now), const Duration(seconds: 8));
    expect(planReminder(expiry: expiry, now: now, allowImmediate: false), isA<ReminderSkip>());
    expect(notificationBody('酸奶', 0), '酸奶今天到期，记得尽快食用。');
    expect(notificationBody('面包', -2), '面包已经过期 2 天，请先确认还能不能吃。');
  });

  test('opening the app does not sort eaten food ahead of active food', () {
    final fresh = FoodItem(
      name: '土鸡蛋',
      productionDate: today,
      expiryDate: DateTime(2027, 2, 1),
      method: StorageMethod.cold,
      location: '冰箱冷藏室',
      createdAt: today,
    );
    final soon = fresh.copyWith(name: '纯牛奶', expiryDate: DateTime(2026, 12, 20));
    expect(compareByUrgency(soon, fresh, today), lessThan(0));
  });
}

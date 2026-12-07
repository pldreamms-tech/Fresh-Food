import '../models/food_item.dart';

/// Remind this many days before the expiry date, at 09:00.
const reminderLeadDays = 30;

/// Kept for callers that still mean the default one-month lead.
const soonWithinDays = 30;

DateTime dateOnly(DateTime value) => DateTime(value.year, value.month, value.day);

int daysRemaining(DateTime expiry, DateTime today) {
  return dateOnly(expiry).difference(dateOnly(today)).inDays;
}

enum FoodStatus { fresh, soon, expired }

FoodStatus foodStatus(DateTime expiry, DateTime today, {DateTime? remindOn}) {
  final days = daysRemaining(expiry, today);
  if (days < 0) return FoodStatus.expired;
  final remind = dateOnly(remindOn ?? defaultRemindDay(expiry));
  if (!dateOnly(today).isBefore(remind)) return FoodStatus.soon;
  return FoodStatus.fresh;
}

String statusLabel(FoodStatus status) => switch (status) {
  FoodStatus.fresh => '正常',
  FoodStatus.soon => '即将到期',
  FoodStatus.expired => '已过期',
};

String daysLabel(int days) {
  if (days > 0) return '还剩 $days 天';
  if (days == 0) return '今天到期';
  return '已过期 ${-days} 天';
}

String formatYmd(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

String formatChineseDateTime(DateTime date) {
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '${date.year}年${date.month}月${date.day}日 $hour:$minute';
}

/// Default reminder morning is 30 days before expiry, which is the one-month lead.
DateTime defaultRemindDay(DateTime expiry) => dateOnly(expiry).subtract(const Duration(days: reminderLeadDays));

/// The morning the phone should speak: the food's own reminder day at 09:00.
/// A missing [remindOn] keeps the previous 30-day lead so older records stay put.
DateTime plannedReminderAt(DateTime expiry, {DateTime? remindOn}) {
  final day = dateOnly(remindOn ?? defaultRemindDay(expiry));
  return DateTime(day.year, day.month, day.day, 9);
}

sealed class ReminderPlan {
  const ReminderPlan();
}

class ReminderFire extends ReminderPlan {
  const ReminderFire(this.at, this.daysAtFire, {required this.immediate});

  final DateTime at;
  final int daysAtFire;

  /// True when the shelf life is already under 30 days, so we remind right away.
  final bool immediate;
}

class ReminderSkip extends ReminderPlan {
  const ReminderSkip();
}

/// [allowImmediate] is true for a brand-new save or an edited expiry date.
/// Opening the app later must not schedule another "right now" alert.
ReminderPlan planReminder({
  required DateTime expiry,
  required DateTime now,
  required bool allowImmediate,
  DateTime? remindOn,
  Duration immediateDelay = const Duration(seconds: 8),
  Duration lead = const Duration(seconds: 20),
}) {
  final planned = plannedReminderAt(expiry, remindOn: remindOn);
  if (planned.isAfter(now.add(lead))) {
    return ReminderFire(
      planned,
      daysRemaining(expiry, planned),
      immediate: false,
    );
  }
  if (allowImmediate) {
    return ReminderFire(
      now.add(immediateDelay),
      daysRemaining(expiry, now),
      immediate: true,
    );
  }
  return const ReminderSkip();
}

String notificationBody(String name, int days) {
  if (days > 0) return '$name还有 $days 天到期，记得尽快食用。';
  if (days == 0) return '$name今天到期，记得尽快食用。';
  return '$name已经过期 ${-days} 天，请先确认还能不能吃。';
}

String reminderWhenLabel(DateTime expiry, DateTime now) {
  final planned = plannedReminderAt(expiry);
  if (planned.isAfter(now)) {
    return '${formatChineseDateTime(planned)} 提醒';
  }
  final days = daysRemaining(expiry, now);
  if (days < 0) return '已经过期 ${-days} 天';
  if (days == 0) return '今天到期';
  return '已到提醒时间，还剩 $days 天';
}

String reminderRuleLabel(DateTime expiry, DateTime now) {
  if (plannedReminderAt(expiry).isAfter(now)) return '到期前1个月';
  return '不足一个月，立即提醒';
}

String saveConfirmation(
  String name,
  ReminderPlan plan, {
  required bool notificationsEnabled,
}) {
  if (!notificationsEnabled) {
    return '已记下「$name」。通知还没打开，手机暂时不会提醒。';
  }
  if (plan is ReminderFire && plan.immediate) {
    return '已记下。马上提醒你：${notificationBody(name, plan.daysAtFire)}';
  }
  if (plan is ReminderFire) {
    return '已记下「$name」。${formatChineseDateTime(plan.at)} 提醒。';
  }
  return '已记下「$name」。';
}

DateTime effectiveRemindDay(FoodItem item) => dateOnly(item.remindOn ?? defaultRemindDay(item.expiryDate));

int compareByUrgency(FoodItem a, FoodItem b, DateTime today) {
  final byDays = daysRemaining(a.expiryDate, today).compareTo(
    daysRemaining(b.expiryDate, today),
  );
  if (byDays != 0) return byDays;
  return a.createdAt.compareTo(b.createdAt);
}

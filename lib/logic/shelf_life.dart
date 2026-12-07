import 'expiry.dart';

/// A shelf life of several years, months, and days.
class ShelfLife {
  const ShelfLife({required this.years, required this.months, required this.days});

  final int years;
  final int months;
  final int days;

  bool get isEmptyNumbers => years == 0 && months == 0 && days == 0;
}

/// Adds years, then months, then days on the calendar.
///
/// Month-end clamps to the last real day of the target month, so 1 月 31 日
/// plus one month is 2 月 28 日 or 2 月 29 日, not a day in March.
DateTime addCalendarDuration(DateTime start, ShelfLife life) {
  final date = dateOnly(start);
  final monthIndex = date.month - 1 + life.months;
  final year = date.year + life.years + monthIndex ~/ 12;
  final month = monthIndex % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  final day = date.day > lastDay ? lastDay : date.day;
  return dateOnly(DateTime(year, month, day).add(Duration(days: life.days)));
}

/// Empty fields mean the family is not using a duration.
/// A blank next to a number counts as zero. Negative or non-numeric text is rejected.
ShelfLife? parseShelfLife(String yearsText, String monthsText, String daysText) {
  final yearsRaw = yearsText.trim();
  final monthsRaw = monthsText.trim();
  final daysRaw = daysText.trim();
  if (yearsRaw.isEmpty && monthsRaw.isEmpty && daysRaw.isEmpty) return null;

  final years = _nonNegative(yearsRaw);
  final months = _nonNegative(monthsRaw);
  final days = _nonNegative(daysRaw);
  if (years == null || months == null || days == null) {
    throw const FormatException('保质期时长请填 0 或正整数');
  }
  if (years > 50 || months > 600 || days > 20000) {
    throw const FormatException('时长太大了，请改小一点');
  }
  return ShelfLife(years: years, months: months, days: days);
}

int? _nonNegative(String raw) {
  if (raw.isEmpty) return 0;
  final value = int.tryParse(raw);
  if (value == null || value < 0) return null;
  return value;
}

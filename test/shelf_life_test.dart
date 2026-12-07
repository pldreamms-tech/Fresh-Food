import 'package:baoxianji/logic/shelf_life.dart';
import 'package:baoxianji/models/food_item.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('adds years, then months, then days on the calendar', () {
    expect(
      addCalendarDuration(DateTime(2026, 11, 20), const ShelfLife(years: 0, months: 1, days: 0)),
      DateTime(2026, 12, 20),
    );
    expect(
      addCalendarDuration(DateTime(2026, 1, 15), const ShelfLife(years: 1, months: 2, days: 10)),
      DateTime(2027, 3, 25),
    );
  });

  test('month-end and leap years clamp instead of spilling into the next month', () {
    expect(
      addCalendarDuration(DateTime(2024, 1, 31), const ShelfLife(years: 0, months: 1, days: 0)),
      DateTime(2024, 2, 29),
    );
    expect(
      addCalendarDuration(DateTime(2025, 1, 31), const ShelfLife(years: 0, months: 1, days: 0)),
      DateTime(2025, 2, 28),
    );
    expect(
      addCalendarDuration(DateTime(2024, 2, 29), const ShelfLife(years: 1, months: 0, days: 0)),
      DateTime(2025, 2, 28),
    );
    expect(
      addCalendarDuration(DateTime(2026, 1, 31), const ShelfLife(years: 0, months: 1, days: 1)),
      DateTime(2026, 3, 1),
    );
  });

  test('blank duration is not a duration, and bad text is rejected', () {
    expect(parseShelfLife('', '', ''), isNull);
    final life = parseShelfLife('1', '', '2');
    expect(life?.years, 1);
    expect(life?.months, 0);
    expect(life?.days, 2);
    expect(() => parseShelfLife('-1', '0', '0'), throwsFormatException);
    expect(() => parseShelfLife('一年', '', ''), throwsFormatException);
  });

  test('place names keep only what is already written on foods', () {
    final names = usedPlaceNames(const ['冰箱冷藏室', '冰箱', ' 阳台柜 ', '']);
    expect(names, ['冰箱', '冰箱冷藏室', '阳台柜']);
  });
}
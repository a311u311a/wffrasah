import 'package:flutter_test/flutter_test.dart';
import 'package:wffrhasah/services/home_data_service.dart';

void main() {
  final rows = [
    for (var i = 0; i < 24; i++) <String, dynamic>{'id': 'coupon-${i * 7919}'},
  ];
  String pick(List<Map<String, dynamic>> rows, DateTime now) =>
      HomeDataService.couponOfTheDay(rows, now)!['id'] as String;

  test('changes every day and stays the same within a day', () {
    final seen = <String>{};
    for (var d = 0; d < 60; d++) {
      // منتصف الليل في السعودية = 21:00 UTC
      final start = DateTime.utc(2026, 12, 4 + d, 21);
      final today = pick(rows, start);
      seen.add(today);
      expect(pick(rows.reversed.toList(), start.add(const Duration(hours: 23))),
          today);
      expect(pick(rows, start.add(const Duration(days: 1))), isNot(today));
    }
    expect(seen.length, greaterThan(10));
  });

  test('handles empty and single lists', () {
    expect(HomeDataService.couponOfTheDay([], DateTime.now()), isNull);
    expect(pick([rows.first], DateTime.now()), rows.first['id']);
  });
}

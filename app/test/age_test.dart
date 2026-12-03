import 'package:flutter_test/flutter_test.dart';
import 'package:lode/feed/age.dart';

void main() {
  test('an age shows in the largest unit it holds at least once', () {
    expect(ageIn(const Duration(seconds: 20)), (AgeUnit.minutes, 1));
    expect(ageIn(const Duration(minutes: 59)), (AgeUnit.minutes, 59));
    expect(ageIn(const Duration(hours: 23)), (AgeUnit.hours, 23));
    expect(ageIn(const Duration(days: 29)), (AgeUnit.days, 29));
    expect(ageIn(const Duration(days: 30)), (AgeUnit.months, 1));
    expect(ageIn(const Duration(days: 364)), (AgeUnit.months, 12));
    expect(ageIn(const Duration(days: 365)), (AgeUnit.years, 1));
    expect(ageIn(const Duration(days: 800)), (AgeUnit.years, 2));
  });

  test('a note dated in the future counts as a minute old', () {
    expect(ageIn(const Duration(minutes: -5)), (AgeUnit.minutes, 1));
  });
}

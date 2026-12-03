import 'dart:math';

enum AgeUnit { minutes, hours, days, months, years }

/// [age] in the largest unit it holds at least once.
(AgeUnit, int) ageIn(Duration age) {
  final days = age.inDays;
  if (age.inHours < 1) return (AgeUnit.minutes, max(age.inMinutes, 1));
  if (days < 1) return (AgeUnit.hours, age.inHours);
  if (days < 30) return (AgeUnit.days, days);
  if (days < 365) return (AgeUnit.months, days ~/ 30);
  return (AgeUnit.years, days ~/ 365);
}

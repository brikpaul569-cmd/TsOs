import 'package:flutter_test/flutter_test.dart';
import 'package:trasteos_express_frontend/core/utils/schedule_label.dart';

void main() {
  final now = DateTime(2026, 12, 25, 22);

  test('near days have a name and the others a date', () {
    expect(scheduleLabel(DateTime(2026, 12, 25, 23, 5), now: now), 'Hoy, 11:05 p. m.');
    expect(scheduleLabel(DateTime(2026, 12, 26, 0, 30), now: now), 'Mañana, 12:30 a. m.');
    expect(scheduleLabel(DateTime(2027, 1, 4, 12), now: now), 'Lun 4 ene, 12:00 p. m.');
  });
}

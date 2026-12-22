import 'package:flutter_test/flutter_test.dart';
import 'package:trasteos_express_frontend/core/utils/cargo_label.dart';

void main() {
  test('a floor is only mentioned when there is something to climb', () {
    expect(floorLabel(3, false), 'Piso 3 sin ascensor');
    expect(floorLabel(8, true), 'Piso 8 con ascensor');
    expect(floorLabel(1, false), isNull);
    expect(floorLabel(null, null), isNull);
  });

  test('large items show their quantity, and unexpected data is skipped', () {
    expect(
      largeItemLabels([
        {'type': 'Nevera', 'quantity': 1},
        {'type': 'Cama', 'quantity': 2},
        'x',
      ]),
      ['Nevera', 'Cama × 2'],
    );
    expect(largeItemLabels(null), isEmpty);
  });
}

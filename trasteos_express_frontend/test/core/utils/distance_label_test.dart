import 'package:flutter_test/flutter_test.dart';
import 'package:trasteos_express_frontend/core/utils/distance_label.dart';

void main() {
  test('distances and durations read naturally', () {
    expect([0.02, 0.78, 0.96, 3.24].map(distanceLabel), ['100 m', '800 m', '1.0 km', '3.2 km']);
    expect([20, 60, 65].map(durationLabel), ['20 min', '1 h', '1 h 5 min']);
  });
}

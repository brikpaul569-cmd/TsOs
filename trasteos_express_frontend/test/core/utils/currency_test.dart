import 'package:flutter_test/flutter_test.dart';
import 'package:trasteos_express_frontend/core/utils/currency.dart';

void main() {
  test('groups thousands the Colombian way', () {
    expect(formatCop(45000), '\$45.000');
    expect(formatCop(1250000), '\$1.250.000');
    expect(formatCop(null), '\$0');
  });
}

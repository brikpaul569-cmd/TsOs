import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trasteos_express_frontend/features/home/presentation/widgets/earnings_card.dart';
import 'package:trasteos_express_frontend/features/services/data/trip.dart';

void main() {
  Trip trip(num price, DateTime completedAt, [String status = 'COMPLETED']) => Trip.fromJson({
        '_id': 'x',
        'status': status,
        'origin': {'coordinates': [-74.08, 4.6]},
        'destination': {'coordinates': [-74.07, 4.7]},
        'totalPrice': price,
        'completedAt': completedAt.toIso8601String(),
      });

  testWidgets('adds up what was completed today and since Monday', (tester) async {
    // A Wednesday.
    final now = DateTime(2026, 12, 23, 15);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: EarningsCard(now: now, trips: [
          trip(100000, DateTime(2026, 12, 23, 0, 5)),
          trip(50000, DateTime(2026, 12, 22, 23, 55)),
          trip(20000, DateTime(2026, 12, 21)),
          trip(7000, DateTime(2026, 12, 20, 23, 59)),
          trip(3000, DateTime(2026, 12, 23, 9), 'CANCELLED'),
        ]),
      ),
    ));
    expect(find.text(r'$100.000'), findsOneWidget);
    expect(find.text('1 trasteo'), findsOneWidget);
    expect(find.text(r'$170.000'), findsOneWidget);
    expect(find.text('3 trasteos'), findsOneWidget);
  });
}

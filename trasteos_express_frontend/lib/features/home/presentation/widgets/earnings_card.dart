import 'package:flutter/material.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/enums/service_status.dart';
import '../../../../core/utils/currency.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../services/data/trip.dart';

typedef Earnings = ({num total, int moves});

/// What the moves completed from [start] on add up to.
Earnings earningsSince(DateTime start, List<Trip> trips) {
  final done = trips.where((t) =>
      t.status == ServiceStatus.completed && t.endedAt != null && !t.endedAt!.isBefore(start));
  return (total: done.fold<num>(0, (sum, t) => sum + t.totalPrice), moves: done.length);
}

/// What the driver made today and since Monday.
class EarningsCard extends StatelessWidget {
  final List<Trip> trips;
  final DateTime? now;

  const EarningsCard({super.key, required this.trips, this.now});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final time = now ?? DateTime.now();
    final today = earningsSince(DateTime(time.year, time.month, time.day), trips);
    final week = earningsSince(DateTime(time.year, time.month, time.day - (time.weekday - 1)), trips);

    Widget amount(String label, Earnings earnings) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: text.bodySmall),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(formatCop(earnings.total), style: text.headlineSmall),
              ),
              Text(
                switch (earnings.moves) { 0 => 'Sin trasteos', 1 => '1 trasteo', final n => '$n trasteos' },
                style: text.bodySmall,
              ),
            ],
          ),
        );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Tus ganancias', style: text.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              amount('Hoy', today),
              const SizedBox(width: AppSpacing.md),
              amount('Esta semana', week),
            ],
          ),
        ],
      ),
    );
  }
}

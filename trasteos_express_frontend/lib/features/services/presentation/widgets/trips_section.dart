import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/app_router.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/enums/service_status.dart';
import '../../../../core/utils/currency.dart';
import '../../../../core/utils/schedule_label.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/sketches.dart';
import '../../../socket/data/socket_service.dart';
import '../../data/services_remote_datasource.dart';
import '../../data/trip.dart';

/// Entry point back into running and scheduled trips, plus recent ones when [showHistory].
///
/// Without it, closing the app mid-trip left no way to return to the tracking screen.
class TripsSection extends StatefulWidget {
  final bool showHistory;

  /// Told after every successful load.
  final ValueChanged<List<Trip>>? onLoaded;

  const TripsSection({super.key, this.showHistory = false, this.onLoaded});

  @override
  State<TripsSection> createState() => _TripsSectionState();
}

class _TripsSectionState extends State<TripsSection> with RouteAware {
  static const _historyPage = 10;
  int _historyLength = _historyPage;

  /// Null until the first successful load.
  List<Trip>? _trips;
  bool _failed = false;
  StreamSubscription<dynamic>? _updates;

  @override
  void initState() {
    super.initState();
    _load();
    _updates = sl<SocketService>().serviceUpdatedStream.listen((_) => _load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) AppRouter.routeObserver.subscribe(this, route);
  }

  /// Back from another screen, where a trip may have started or ended.
  @override
  void didPopNext() => _load();

  @override
  void dispose() {
    AppRouter.routeObserver.unsubscribe(this);
    _updates?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final trips = await sl<ServicesRemoteDatasource>().list();
      if (mounted) {
        setState(() {
          _trips = trips;
          _failed = false;
        });
        widget.onLoaded?.call(trips);
      }
    } catch (_) {
      // Keeps whatever is on screen.
      if (mounted) setState(() => _failed = true);
    }
  }

  void _open(Trip trip) => context.push('/tracking/${trip.id}');

  @override
  Widget build(BuildContext context) {
    final trips = _trips;
    if (trips == null) {
      if (!_failed) return const SizedBox.shrink();
      return Card(
        child: ListTile(
          leading: const Icon(Icons.wifi_off),
          title: const Text('No pudimos cargar tus viajes'),
          trailing: TextButton(onPressed: _load, child: const Text('Reintentar')),
        ),
      );
    }

    final active = trips.where((t) => t.status.isActive).toList();
    final upcoming = trips.where((t) => t.status.isUpcoming && t.scheduledAt != null).toList()
      ..sort((a, b) => a.scheduledAt!.compareTo(b.scheduledAt!));
    final history = widget.showHistory ? trips.where((t) => t.status.isTerminal).toList() : const <Trip>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final trip in active) _TripTile(trip: trip, highlighted: true, onTap: () => _open(trip)),
        for (final trip in upcoming) _TripTile(trip: trip, onTap: () => _open(trip)),
        if (widget.showHistory) ...[
          if (active.isNotEmpty || upcoming.isNotEmpty) const SizedBox(height: AppSpacing.sm),
          Text('Historial', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          if (history.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: Column(
                children: [
                  BoxesSketch(),
                  SizedBox(height: AppSpacing.md),
                  Text('Aún no has completado ningún servicio.', textAlign: TextAlign.center),
                ],
              ),
            ),
          for (final trip in history.take(_historyLength)) _TripTile(trip: trip, onTap: () => _open(trip)),
          if (history.length > _historyLength)
            TextButton(
              onPressed: () => setState(() => _historyLength += _historyPage),
              child: const Text('Ver más'),
            ),
        ],
      ],
    );
  }
}

class _TripTile extends StatelessWidget {
  final Trip trip;
  final bool highlighted;
  final VoidCallback onTap;

  const _TripTile({required this.trip, required this.onTap, this.highlighted = false});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final date = trip.status.isUpcoming ? trip.scheduledAt : null;
    final foreground = highlighted ? Colors.white : AppColors.textPrimary;
    return Card(
      color: highlighted ? AppColors.primary : AppColors.surface,
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
        leading: AppBadge.icon(date != null ? Icons.event_outlined : Icons.local_shipping_outlined),
        title: Text(
          date != null
              ? scheduleLabel(date)
              : highlighted ? 'En curso: ${trip.status.displayLabel}' : [trip.status.displayLabel, if (trip.endedAt != null) dateLabel(trip.endedAt!)].join(' · '),
          style: text.titleSmall?.copyWith(color: foreground),
        ),
        subtitle: Text(
          date != null
              ? '${trip.status == ServiceStatus.booked ? 'Con conductor' : 'Sin conductor aún'} · ${trip.destinationAddress}'
              : '${formatCop(trip.totalPrice)} · ${trip.destinationAddress}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.bodySmall?.copyWith(color: highlighted ? AppColors.accent : null),
        ),
        trailing: Icon(Icons.chevron_right, color: foreground),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/utils/currency.dart';
import '../../../../core/utils/schedule_label.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/cargo_pills.dart';
import '../../../../core/widgets/route_points.dart';
import '../../../../core/widgets/sketches.dart';
import '../../data/open_move.dart';
import '../../data/services_remote_datasource.dart';

/// Moves for later dates that a driver can commit to.
class OpenMovesScreen extends StatefulWidget {
  const OpenMovesScreen({super.key});

  @override
  State<OpenMovesScreen> createState() => _OpenMovesScreenState();
}

class _OpenMovesScreenState extends State<OpenMovesScreen> {
  /// Null until the first load ends.
  List<OpenMove>? _moves;
  String? _error;
  String? _booking;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final moves = await sl<ServicesRemoteDatasource>().listOpen();
      if (mounted) {
        setState(() {
          _moves = moves;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    }
  }

  Future<void> _book(OpenMove move) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Reservar este trasteo?'),
        content: Text('Te comprometes a hacerlo: ${scheduleLabel(move.scheduledAt)}. El cliente verá tus datos.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Ahora no')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Reservar')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _booking = move.serviceId);
    try {
      await sl<ServicesRemoteDatasource>().book(move.serviceId);
      if (mounted) context.pushReplacement('/tracking/${move.serviceId}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _booking = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiErrorMessage(e)), backgroundColor: AppColors.error),
      );
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trasteos programados')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.md),
          children: _content(),
        ),
      ),
    );
  }

  List<Widget> _content() {
    final moves = _moves;
    if (_error != null) {
      return [
        const SizedBox(height: AppSpacing.xl),
        Text(_error!, textAlign: TextAlign.center),
        const SizedBox(height: AppSpacing.md),
        AppButton.secondary(label: 'Reintentar', onPressed: _load),
      ];
    }
    if (moves == null) {
      return const [
        SizedBox(height: AppSpacing.xl),
        Center(child: CircularProgressIndicator(color: AppColors.primary)),
      ];
    }
    if (moves.isEmpty) {
      return const [
        SizedBox(height: AppSpacing.xl),
        BoxesSketch(),
        SizedBox(height: AppSpacing.md),
        Text('No hay trasteos programados para tu vehículo. Desliza hacia abajo para actualizar.',
            textAlign: TextAlign.center),
      ];
    }
    return [
      for (final move in moves)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: _MoveCard(
            move: move,
            isBooking: _booking == move.serviceId,
            onBook: _booking == null ? () => _book(move) : null,
          ),
        ),
    ];
  }
}

class _MoveCard extends StatelessWidget {
  final OpenMove move;
  final bool isBooking;
  final VoidCallback? onBook;

  const _MoveCard({required this.move, required this.isBooking, required this.onBook});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(scheduleLabel(move.scheduledAt), style: text.titleLarge),
          Text(formatCop(move.totalPrice), style: text.headlineSmall),
          const SizedBox(height: AppSpacing.md),
          RoutePoints(origin: move.originArea, destination: move.destinationArea),
          const SizedBox(height: AppSpacing.md),
          if (move.distanceInKm != null) ...[
            DistancePills(km: move.distanceInKm, minutes: move.estimatedMinutes),
            const SizedBox(height: AppSpacing.sm),
          ],
          CargoPills(
            vehicleType: move.vehicleType,
            helpersCount: move.helpersCount,
            paymentMethod: move.paymentMethod,
            cargo: move.inventory,
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton(label: 'Reservar', isLoading: isBooking, onPressed: onBook),
        ],
      ),
    );
  }
}

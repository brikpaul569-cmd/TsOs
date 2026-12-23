import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/enums/driver_cancel_reason.dart';
import '../../../../core/enums/payment_method.dart';
import '../../../../core/enums/service_status.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/step_progress.dart';
import '../../../../core/utils/cargo_label.dart';
import '../../../../core/utils/currency.dart';
import '../../../../core/utils/distance_label.dart';
import '../../../../core/utils/pick_move_time.dart';
import '../../../../core/utils/schedule_label.dart';
import '../../../socket/presentation/cubit/socket_cubit.dart';
import '../../../photos/driver_avatar.dart';
import '../../../photos/trip_photo.dart';
import '../../../photos/trip_photos_screen.dart';
import '../../../reports/report_sheet.dart';
import '../../../services/data/trip.dart';
import '../../../services/presentation/cubit/trip_cubit.dart';
import '../../../services/presentation/widgets/rating_sheet.dart';
import '../widgets/tracking_map_widget.dart';

class TrackingMapScreen extends StatefulWidget {
  final String serviceId;

  const TrackingMapScreen({
    super.key,
    required this.serviceId,
  });

  @override
  State<TrackingMapScreen> createState() => _TrackingMapScreenState();
}

class _TrackingMapScreenState extends State<TrackingMapScreen> {
  bool _panelExpanded = false;

  /// What the last change of the trip was, for the listener.
  bool _driverLeft = false;
  bool _justClosed = false;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => sl<TripCubit>(param1: widget.serviceId)..load()),
        BlocProvider(create: (_) => sl<SocketCubit>()..connectAndJoin(widget.serviceId)),
      ],
      child: Scaffold(
        body: BlocConsumer<TripCubit, TripState>(
          listenWhen: (previous, current) {
            final before = previous.trip;
            final now = current.trip;
            _driverLeft = false;
            _justClosed = false;
            if (now == null) return false;
            if (before != null) {
              _driverLeft = !previous.isDriver && before.driverId != null && now.driverId == null;
              _justClosed = _isClosed(now, current.isDriver) && !_isClosed(before, previous.isDriver);
            }
            // Another screen above, such as the photos, shows its own errors.
            if (!(ModalRoute.of(context)?.isCurrent ?? true)) return _driverLeft || _justClosed;
            return current.error != null || _driverLeft || _justClosed;
          },
          listener: (context, state) {
            final messenger = ScaffoldMessenger.of(context);
            if (state.error != null) {
              messenger.showSnackBar(SnackBar(content: Text(state.error!), backgroundColor: AppColors.error));
            } else if (_driverLeft) {
              messenger.showSnackBar(SnackBar(
                content: Text(state.trip!.status == ServiceStatus.scheduled
                    ? 'Tu conductor no podrá ir. Otro conductor podrá reservar tu trasteo.'
                    : 'Tu conductor no pudo seguir. Ya estamos buscando otro.'),
              ));
            } else if (state.trip!.myRating == null && !state.isAdmin) {
              _askRating(context);
            }
          },
          builder: (context, state) {
            final trip = state.trip;
            if (trip == null) {
              return Stack(
                children: [
                  _LoadingOrError(error: state.error, onRetry: context.read<TripCubit>().load),
                  const _BackButton(),
                ],
              );
            }
            return Stack(
              children: [
                Positioned.fill(
                  child: TrackingMapWidget(
                    origin: trip.origin,
                    destination: trip.destination,
                    driverLocation: state.driverLocation,
                  ),
                ),
                const _BackButton(),
                // There is someone to report once a driver took it.
                if (trip.driverId != null && !state.isAdmin)
                  Positioned(
                    top: MediaQuery.paddingOf(context).top + AppSpacing.sm,
                    left: AppSpacing.md + 48 + AppSpacing.sm,
                    child: _ReportButton(reported: trip.reported, onPressed: () => _report(context)),
                  ),
                Positioned(
                  top: MediaQuery.paddingOf(context).top + 18,
                  right: AppSpacing.md,
                  child: BlocBuilder<SocketCubit, SocketState>(
                    builder: (_, socketState) => _ConnectionBadge(state: socketState),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: _StatusPanel(
                    currentStatus: trip.status,
                    title: trip.status == ServiceStatus.completed
                        ? '¡Trasteo completado!'
                        : state.isDriver
                            ? trip.status.driverLabel
                            : trip.status.displayLabel,
                    description: _descriptionOf(trip, isDriver: state.isDriver, arrivesAt: state.arrivesAt),
                    payment: trip.status == ServiceStatus.completed
                        ? _PaymentSummary(trip: trip, isDriver: state.isDriver)
                        : null,
                    price: trip.totalPrice,
                    scheduledAt: trip.status.isUpcoming ? trip.scheduledAt : null,
                    contact: _contactOf(trip, isDriver: state.isDriver),
                    nextStop: state.isDriver && _driverIsCommitted(trip.status) ? _NextStop(trip: trip) : null,
                    photos: trip.photos.isNotEmpty || state.canAddPhoto
                        ? _PhotosTile(state: state, onTap: () => _openPhotos(context))
                        : null,
                    details: state.isDriver ? _CargoDetails(trip: trip) : null,
                    action: state.isDriver && trip.status.nextForDriver != null
                        ? _PanelAction(
                            label: trip.status.driverActionLabel!,
                            isLoading: state.isUpdating,
                            onPressed: context.read<TripCubit>().advance,
                            alternative: trip.status == ServiceStatus.booked
                                ? ('No puedo hacerlo', () => _confirmGiveBack(context))
                                : trip.status.driverCanCancel
                                    ? ('No puedo hacerlo', () => _confirmDriverCancel(context, trip.status))
                                    : null,
                          )
                        : trip.status.isTerminal
                            ? _closingAction(context, state)
                            : !state.isDriver && trip.status.clientCanCancel
                                ? _PanelAction(
                                    label: 'Cancelar trasteo',
                                    secondary: true,
                                    isLoading: state.isUpdating,
                                    onPressed: () => _confirmCancel(context, trip.status),
                                  )
                                : null,
                    expanded: _panelExpanded,
                    onExpand: (expanded) => setState(() => _panelExpanded = expanded),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Nothing is left to do on the trip itself: the driver has also been paid.
bool _isClosed(Trip trip, bool isDriver) =>
    trip.status == ServiceStatus.completed && (!isDriver || trip.isPaid);

String _descriptionOf(Trip trip, {required bool isDriver, DateTime? arrivesAt}) {
  if (trip.status == ServiceStatus.completed) {
    return switch ((isDriver, trip.isPaid, trip.myRating != null)) {
      (true, false, _) => 'Cobra y confirma que recibiste el pago',
      (false, false, false) => 'Solo falta pagar y calificar',
      (_, _, false) => 'Cuéntanos cómo te fue',
      _ => 'Gracias por usar Trasteos Express',
    };
  }
  if (isDriver) return trip.status.driverDescription;
  if (arrivesAt != null) return arrivalLabel(arrivesAt);
  if (trip.canSearchAgain) return 'Inténtalo otra vez o elige otra hora';
  return trip.cancelReason?.clientExplanation ?? trip.status.description;
}

/// The time of day stays true even if the driver's position stops arriving.
String arrivalLabel(DateTime at, {DateTime? now}) {
  final minutes = (at.difference(now ?? DateTime.now()).inSeconds / 60).ceil();
  return minutes < 2 ? 'Está por llegar' : 'Llega en unos ${durationLabel(minutes)} (${timeLabel(at)})';
}

/// What is left once the trip ended: collect, rate and leave.
_PanelAction _closingAction(BuildContext context, TripState state) {
  final trip = state.trip!;
  final leave = ('Volver al inicio', () => _leave(context));
  if (trip.status == ServiceStatus.completed) {
    if (state.isDriver && !trip.isPaid) {
      return _PanelAction(
        label: 'Ya recibí el pago',
        isLoading: state.isUpdating,
        onPressed: context.read<TripCubit>().confirmPayment,
        alternative: leave,
      );
    }
    if (trip.myRating == null && !state.isAdmin) {
      return _PanelAction(
        label: state.isDriver ? 'Calificar al cliente' : 'Calificar al conductor',
        isLoading: state.isUpdating,
        onPressed: () => _askRating(context),
        alternative: leave,
      );
    }
  }
  if (trip.canSearchAgain && !state.isDriver && !state.isAdmin) {
    return _PanelAction(
      label: 'Buscar de nuevo',
      isLoading: state.isUpdating,
      onPressed: context.read<TripCubit>().searchAgain,
      alternative: ('Programarlo para otra hora', () => _schedule(context)),
    );
  }
  return _PanelAction(label: leave.$1, isLoading: false, onPressed: leave.$2);
}

Future<void> _schedule(BuildContext context) async {
  final cubit = context.read<TripCubit>();
  final messenger = ScaffoldMessenger.of(context);
  final at = await pickMoveTime(context);
  if (at == null || cubit.isClosed) return;
  if (isMoveTimeTooSoon(at)) {
    messenger.showSnackBar(const SnackBar(content: Text(moveTimeTooSoon)));
    return;
  }
  await cubit.searchAgain(at: at);
}

Future<void> _askRating(BuildContext context) async {
  final cubit = context.read<TripCubit>();
  final isDriver = cubit.state.isDriver;
  final draft = await showRatingSheet(
    context,
    isDriver: isDriver,
    name: isDriver ? null : cubit.state.trip?.driver?['name']?.toString(),
  );
  if (draft == null || cubit.isClosed) return;
  // The panel gives the thanks: a message here would cover its button.
  await cubit.rate(stars: draft.stars, tags: draft.tags, comment: draft.comment);
}

void _openPhotos(BuildContext context) {
  final cubit = context.read<TripCubit>();
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => BlocProvider.value(value: cubit, child: const TripPhotosScreen()),
  ));
}

Future<void> _report(BuildContext context) async {
  final cubit = context.read<TripCubit>();
  final draft = await showReportSheet(
    context,
    isDriver: cubit.state.isDriver,
    alreadyReported: cubit.state.trip?.reported ?? false,
  );
  if (draft == null || cubit.isClosed) return;
  if (!await cubit.report(draft.reason, draft.details) || !context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Recibimos tu reporte'),
      content: const Text('El administrador lo revisará. Si necesita algo más, te llamará al teléfono de tu perfil.'),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Entendido'))],
    ),
  );
}

/// Trips open above the home screen; without it below, go there.
void _leave(BuildContext context) {
  final navigator = Navigator.of(context);
  navigator.canPop() ? navigator.pop() : context.go('/home');
}

bool _driverIsCommitted(ServiceStatus status) => status.isActive || status == ServiceStatus.booked;

/// The other side of the trip: the driver for the client, the client for the driver.
Widget? _contactOf(Trip trip, {required bool isDriver}) {
  if (isDriver) {
    final client = trip.client;
    if (client == null || !_driverIsCommitted(trip.status)) return null;
    return _ContactRow(
      name: client['name']?.toString() ?? 'Cliente',
      rating: client['rating'] as num?,
      phone: client['phone']?.toString(),
      callTooltip: 'Llamar al cliente',
    );
  }
  final driver = trip.driver;
  if (driver == null) return null;
  final vehicle = driver['vehicle'] as Map?;
  return _ContactRow(
    name: driver['name']?.toString() ?? 'Conductor asignado',
    avatar: DriverAvatar(
      serviceId: trip.id,
      name: driver['name']?.toString() ?? '',
      photoAt: driver['photoAt']?.toString(),
    ),
    rating: driver['rating'] as num?,
    plate: (vehicle?['plate'] ?? driver['vehiclePlate'])?.toString(),
    vehicle: [vehicle?['brand'] ?? driver['vehicleBrand'], vehicle?['model']].nonNulls.join(' '),
    phone: driver['phone']?.toString(),
    callTooltip: 'Llamar al conductor',
  );
}

Future<void> _confirmDriverCancel(BuildContext context, ServiceStatus status) async {
  final cubit = context.read<TripCubit>();
  final messenger = ScaffoldMessenger.of(context);
  final reason = await showModalBottomSheet<DriverCancelReason>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('¿Por qué no puedes hacerlo?', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.xs),
          const Text('Dejarás el viaje al elegir un motivo.'),
          const SizedBox(height: AppSpacing.sm),
          for (final reason in DriverCancelReason.values)
            // The server only accepts it from a driver who has arrived.
            if (reason != DriverCancelReason.clientNoShow || status == ServiceStatus.driverArrived)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(reason.label),
                subtitle: Text(reason.endsTrip ? 'El trasteo se cancelará' : 'Buscaremos otro conductor'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).pop(reason),
              ),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Seguir con el viaje')),
        ],
      ),
    ),
  );
  if (reason == null || cubit.isClosed) return;
  if (await cubit.cancelAsDriver(reason) && context.mounted) {
    messenger.showSnackBar(SnackBar(
      content: Text(reason.endsTrip ? 'Cancelaste el trasteo' : 'Dejaste el viaje. Buscaremos otro conductor.'),
    ));
    _leave(context);
  }
}

Future<void> _confirmGiveBack(BuildContext context) async {
  final cubit = context.read<TripCubit>();
  final messenger = ScaffoldMessenger.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('¿Devolver este trasteo?'),
      content: const Text('Otro conductor podrá reservarlo y tú no podrás volver a tomarlo.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(foregroundColor: AppColors.error),
          child: const Text('Sí, devolver'),
        ),
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('No, lo haré')),
      ],
    ),
  );
  if (confirmed != true || cubit.isClosed) return;
  if (await cubit.giveBack() && context.mounted) {
    messenger.showSnackBar(const SnackBar(content: Text('Devolviste el trasteo')));
    _leave(context);
  }
}

Future<void> _confirmCancel(BuildContext context, ServiceStatus status) async {
  final cubit = context.read<TripCubit>();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('¿Cancelar el trasteo?'),
      content: Text(switch (status) {
        _ when cubit.state.isAdmin => 'El cliente verá el trasteo como cancelado. No se puede deshacer.',
        ServiceStatus.driverAccepted => 'Tu conductor ya va en camino. Le avisaremos que cancelaste.',
        ServiceStatus.driverArrived => 'Tu conductor ya llegó. Le avisaremos que cancelaste.',
        ServiceStatus.scheduled => 'Dejará de estar disponible para los conductores.',
        ServiceStatus.booked || ServiceStatus.driverAssigned => 'Le avisaremos a tu conductor que cancelaste.',
        _ => 'Dejaremos de buscar conductor.',
      }),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(foregroundColor: AppColors.error),
          child: const Text('Sí, cancelar'),
        ),
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('No, continuar')),
      ],
    ),
  );
  if (confirmed == true && !cubit.isClosed) await cubit.cancel();
}

/// Turn-by-turn directions to the place the driver goes to now.
Uri directionsUri(Trip trip) {
  final point = trip.status.isDelivering ? trip.destination : trip.origin;
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': '${point.latitude},${point.longitude}',
  });
}

class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: MediaQuery.paddingOf(context).top + AppSpacing.sm,
      left: AppSpacing.md,
      child: Material(
        color: AppColors.surface,
        elevation: 4,
        shadowColor: Colors.black38,
        shape: const CircleBorder(),
        child: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Volver',
          onPressed: () => _leave(context),
        ),
      ),
    );
  }
}

class _ReportButton extends StatelessWidget {
  final bool reported;
  final VoidCallback onPressed;

  const _ReportButton({required this.reported, required this.onPressed});

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.textPrimary,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          elevation: 4,
          shadowColor: Colors.black38,
        ),
        onPressed: onPressed,
        icon: Icon(reported ? Icons.flag : Icons.flag_outlined, size: 20),
        label: Text(reported ? 'Reportado' : 'Reportar'),
      );
}

class _LoadingOrError extends StatelessWidget {
  final String? error;
  final VoidCallback onRetry;

  const _LoadingOrError({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: error == null
          ? const CircularProgressIndicator(color: AppColors.primary)
          : Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(error!, textAlign: TextAlign.center),
                  const SizedBox(height: AppSpacing.md),
                  ElevatedButton(onPressed: onRetry, child: const Text('Reintentar')),
                ],
              ),
            ),
    );
  }
}

class _PanelAction extends StatelessWidget {
  final String label;
  final bool isLoading;
  final VoidCallback onPressed;
  final bool secondary;

  /// Label and action of a second, less prominent button.
  final (String, VoidCallback)? alternative;

  const _PanelAction({
    required this.label,
    required this.isLoading,
    required this.onPressed,
    this.secondary = false,
    this.alternative,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          secondary
              ? AppButton.secondary(label: label, isLoading: isLoading, onPressed: onPressed)
              : AppButton(label: label, isLoading: isLoading, onPressed: onPressed),
          if (alternative case (final other, final action)) ...[
            const SizedBox(height: AppSpacing.sm),
            AppButton.secondary(label: other, onPressed: isLoading ? null : action),
          ],
        ],
      ),
    );
  }
}

// ─── Badge de conexión ────────────────────────────────────────────────────────

class _ConnectionBadge extends StatelessWidget {
  final SocketState state;
  const _ConnectionBadge({required this.state});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (state) {
      SocketConnected() => ('En vivo', AppColors.success),
      SocketConnecting() => ('Conectando…', AppColors.warning),
      _ => ('Desconectado', AppColors.error),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PulsingDot(color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 400.ms);
  }
}

class _PulsingDot extends StatelessWidget {
  final Color color;
  const _PulsingDot({required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 10,
      height: 10,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.25),
              shape: BoxShape.circle,
            ),
          )
              .animate(onPlay: (c) => c.repeat())
              .scale(begin: const Offset(1, 1), end: const Offset(1.6, 1.6), duration: 900.ms)
              .fadeOut(duration: 900.ms),
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ],
      ),
    );
  }
}

// ─── Panel de estado ──────────────────────────────────────────────────────────

class _StatusPanel extends StatelessWidget {
  final ServiceStatus currentStatus;
  final String title;
  final String description;
  final num price;
  final DateTime? scheduledAt;
  final Widget? contact;
  final Widget? nextStop;
  final Widget? payment;
  final Widget? photos;

  /// Only shown when expanded.
  final Widget? details;
  final Widget? action;
  final bool expanded;
  final ValueChanged<bool> onExpand;

  const _StatusPanel({
    required this.currentStatus,
    required this.title,
    required this.description,
    required this.price,
    this.scheduledAt,
    this.contact,
    this.nextStop,
    this.payment,
    this.photos,
    this.details,
    this.action,
    required this.expanded,
    required this.onExpand,
  });

  @override
  Widget build(BuildContext context) {
    final step = _ServiceStepper.stepOf(currentStatus);
    // Once it ended there is no progress to follow, only the payment and the rating.
    final done = currentStatus == ServiceStatus.completed;
    final expanded = this.expanded && !done;
    var dragged = 0.0;
    return Container(
      // Leaves part of the map in sight; the content scrolls inside.
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusXl)),
        boxShadow: [
          BoxShadow(color: Color(0x1A000000), blurRadius: 20, offset: Offset(0, -4)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle + header ────────────────────────────────────────────────
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: done ? null : () => onExpand(!expanded),
            // Uses the distance, so slow drags count as much as quick ones.
            onVerticalDragStart: (_) => dragged = 0,
            onVerticalDragUpdate: (drag) => dragged += drag.delta.dy,
            onVerticalDragEnd: (_) {
              if (dragged.abs() > 12) onExpand(dragged < 0);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.sm),
              child: Column(
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: done ? Colors.transparent : AppColors.border,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      _StatusIcon(status: currentStatus),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text(
                              description,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (!done)
                        Icon(
                          expanded
                              ? Icons.keyboard_arrow_down
                              : Icons.keyboard_arrow_up,
                          color: AppColors.textTertiary,
                          semanticLabel: expanded ? 'Ocultar los pasos' : 'Ver los pasos',
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                if (!done) Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(width: double.infinity),
                      if (step >= 0) ...[
                        StepProgress(current: step, total: _ServiceStepper._steps.length),
                        const SizedBox(height: 12),
                      ],
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          if (scheduledAt != null)
                            AppPill(icon: Icons.event_outlined, label: scheduleLabel(scheduledAt!)),
                          AppPill(icon: Icons.payments_outlined, label: formatCop(price)),
                          if (step >= 0)
                            AppPill(
                              icon: Icons.flag_outlined,
                              label: 'Paso ${step + 1} de ${_ServiceStepper._steps.length}',
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                  if (payment != null) payment!,
                  if (contact != null) contact!.animate().fadeIn(duration: 300.ms),
                  if (nextStop != null) nextStop!,
                  if (photos != null) photos!,
                  if (expanded && details != null) details!,
                  AnimatedSize(
                    duration: 350.ms,
                    curve: Curves.easeInOutCubic,
                    alignment: Alignment.topCenter,
                    child: expanded
                        ? _ServiceStepper(currentStatus: currentStatus).animate().fadeIn(duration: 250.ms)
                        : const SizedBox(width: double.infinity),
                  ),
                ],
              ),
            ),
          ),

          // Stays in sight whatever the content above needs.
          if (action != null) action!,

          SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
        ],
      ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  final ServiceStatus status;
  const _StatusIcon({required this.status});

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _iconData(status);
    return AppBadge.icon(icon, color: color);
  }

  (IconData, Color?) _iconData(ServiceStatus s) => switch (s) {
        ServiceStatus.created => (Icons.add_circle_outline, AppColors.info),
        ServiceStatus.searchingDriver => (Icons.search, AppColors.warning),
        ServiceStatus.driverAssigned => (Icons.person_pin_circle_outlined, null),
        ServiceStatus.driverAccepted => (Icons.directions_car_outlined, null),
        ServiceStatus.driverArrived => (Icons.location_on_outlined, AppColors.warning),
        ServiceStatus.loading => (Icons.inventory_2_outlined, AppColors.info),
        ServiceStatus.inTransit => (Icons.local_shipping_outlined, null),
        ServiceStatus.unloading => (Icons.unarchive_outlined, AppColors.info),
        ServiceStatus.completed => (Icons.check_circle_outline, AppColors.success),
        ServiceStatus.cancelled => (Icons.cancel_outlined, AppColors.error),
        ServiceStatus.noDriversAvailable => (Icons.search_off, AppColors.error),
        ServiceStatus.canceledByTimeout => (Icons.timer_off_outlined, AppColors.error),
        ServiceStatus.scheduled => (Icons.event_outlined, AppColors.info),
        ServiceStatus.booked => (Icons.event_available_outlined, null),
      };
}

class _PhotosTile extends StatelessWidget {
  final TripState state;
  final VoidCallback onTap;
  const _PhotosTile({required this.state, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final count = state.trip!.photos.length;
    final stage = state.canAddPhoto ? state.trip!.photoStage : null;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
      color: AppColors.background,
      child: ListTile(
        onTap: onTap,
        leading: const Icon(Icons.photo_camera_outlined),
        title: Text(count == 0 ? 'Fotos de la carga' : 'Fotos de la carga ($count)'),
        subtitle: switch (stage) {
          PhotoStage.before => const Text('Tómalas antes de cargar, por si algo llega dañado'),
          PhotoStage.after => const Text('Toma cómo llegaron las cosas'),
          null => null,
        },
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}

/// How much changes hands at the end, and how.
class _PaymentSummary extends StatelessWidget {
  final Trip trip;
  final bool isDriver;
  const _PaymentSummary({required this.trip, required this.isDriver});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final method = trip.paymentMethod;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            trip.isPaid
                ? 'Pago recibido'
                : isDriver
                    ? 'Cobra al cliente'
                    : 'Paga a tu conductor',
            style: text.titleSmall,
          ),
          FittedBox(fit: BoxFit.scaleDown, child: Text(formatCop(trip.totalPrice), style: text.displaySmall)),
          Row(
            children: [
              Icon(method.icon, size: 18, color: AppColors.primary),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  !trip.isPaid && !isDriver && method != PaymentMethod.cash
                      ? '${method.label}: confirma el número con tu conductor'
                      : method.label,
                  style: text.bodyMedium?.copyWith(color: AppColors.primary),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// What the driver has to carry, and what the client wants them to know.
class _CargoDetails extends StatelessWidget {
  final Trip trip;
  const _CargoDetails({required this.trip});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cargo = trip.inventory;
    final rooms = cargo['rooms'];
    final boxes = cargo['boxesEstimated'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.md),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (trip.notes?.isNotEmpty ?? false) ...[
              Text('Notas del cliente', style: text.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              Text(trip.notes!, style: text.bodyMedium),
              const SizedBox(height: AppSpacing.md),
            ],
            Text('Qué vas a llevar', style: text.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                if (rooms != null) AppPill(icon: Icons.bed_outlined, label: 'Habitaciones: $rooms'),
                if (boxes != null) AppPill(icon: Icons.inventory_2_outlined, label: 'Cajas: $boxes'),
                for (final item in largeItemLabels(cargo['largeItems']))
                  AppPill(icon: Icons.chair_outlined, label: item),
                if (cargo['hasFragileItems'] == true)
                  const AppPill(icon: Icons.wine_bar_outlined, label: 'Objetos frágiles'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Where the driver has to go now, with turn-by-turn directions in the maps app.
class _NextStop extends StatelessWidget {
  final Trip trip;
  const _NextStop({required this.trip});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final delivering = trip.status.isDelivering;
    final address = delivering ? trip.destinationAddress : trip.originAddress;
    final floor = delivering
        ? floorLabel(trip.inventory['floorDestination'], trip.inventory['elevatorDestination'])
        : floorLabel(trip.inventory['floorOrigin'], trip.inventory['elevatorOrigin']);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      ),
      child: Row(
        children: [
          AppBadge.icon(delivering ? Icons.flag_outlined : Icons.inventory_2_outlined),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(delivering ? 'Entrega' : 'Recogida', style: text.bodySmall?.copyWith(color: AppColors.accent)),
                Text(
                  address,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall?.copyWith(color: Colors.white),
                ),
                if (floor != null) Text(floor, style: text.bodySmall?.copyWith(color: AppColors.accent)),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          IconButton(
            style: IconButton.styleFrom(backgroundColor: AppColors.accent, foregroundColor: AppColors.primary),
            icon: const Icon(Icons.navigation_outlined),
            tooltip: 'Navegar con el mapa',
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final opened = await launchUrl(
                directionsUri(trip),
                mode: LaunchMode.externalApplication,
              ).catchError((Object _) => false);
              if (!opened) {
                messenger.showSnackBar(const SnackBar(content: Text('No pudimos abrir el mapa')));
              }
            },
          ),
        ],
      ),
    );
  }
}

/// Name and phone of the other side of the trip, with a button to call.
class _ContactRow extends StatelessWidget {
  final String name;
  final Widget? avatar;
  final num? rating;
  final String? plate;
  final String vehicle;
  final String? phone;
  final String callTooltip;

  const _ContactRow({
    required this.name,
    required this.phone,
    required this.callTooltip,
    this.avatar,
    this.rating,
    this.plate,
    this.vehicle = '',
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      ),
      child: Row(
        children: [
          avatar ?? AppBadge.initial(name),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall?.copyWith(color: Colors.white),
                      ),
                    ),
                    if (rating != null)
                      Semantics(
                        label: 'Calificación ${rating!.toStringAsFixed(1)} de 5',
                        excludeSemantics: true,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(width: AppSpacing.sm),
                            const Icon(Icons.star_rounded, color: AppColors.accent, size: 16),
                            const SizedBox(width: 2),
                            Text(rating!.toStringAsFixed(1), style: text.bodySmall?.copyWith(color: AppColors.accent)),
                          ],
                        ),
                      ),
                  ],
                ),
                if (phone != null)
                  Text(phone!, maxLines: 1, style: text.bodySmall?.copyWith(color: AppColors.accent)),
                // What the client looks for in the street.
                if (plate != null || vehicle.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (plate != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
                          child: Text(
                            plate!,
                            semanticsLabel: 'Placa $plate',
                            style: text.titleMedium?.copyWith(color: AppColors.primary, letterSpacing: 1.5),
                          ),
                        ),
                      if (vehicle.isNotEmpty) Text(vehicle, style: text.bodySmall?.copyWith(color: Colors.white)),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (phone != null)
            Container(
              decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
              child: IconButton(
                icon: const Icon(Icons.call_outlined,
                    color: AppColors.primary, size: 20),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final opened = await launchUrl(Uri(scheme: 'tel', path: phone))
                      .catchError((Object _) => false);
                  if (!opened) {
                    messenger.showSnackBar(SnackBar(content: Text('Llama al $phone')));
                  }
                },
                tooltip: callTooltip,
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Stepper de estados ───────────────────────────────────────────────────────

class _ServiceStepper extends StatelessWidget {
  final ServiceStatus currentStatus;
  const _ServiceStepper({required this.currentStatus});

  static const _steps = [
    ('Buscar conductor', Icons.search),
    ('Ir a la recogida', Icons.directions_car_outlined),
    ('Cargar', Icons.inventory_2_outlined),
    ('Llevar y entregar', Icons.local_shipping_outlined),
  ];

  /// Negative when there is no progress to show.
  static int stepOf(ServiceStatus status) => switch (status) {
        ServiceStatus.created || ServiceStatus.searchingDriver => 0,
        ServiceStatus.driverAssigned || ServiceStatus.driverAccepted || ServiceStatus.driverArrived => 1,
        ServiceStatus.loading => 2,
        ServiceStatus.inTransit || ServiceStatus.unloading || ServiceStatus.completed => 3,
        _ => -1,
      };

  @override
  Widget build(BuildContext context) {
    if (currentStatus.isUpcoming) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.md),
        child: Text('Los pasos del trasteo empiezan cuando el conductor salga hacia la recogida.'),
      );
    }

    // Si es un estado de excepción terminal, mostramos un banner en lugar del stepper
    if (currentStatus == ServiceStatus.noDriversAvailable || 
        currentStatus == ServiceStatus.canceledByTimeout || 
        currentStatus == ServiceStatus.cancelled) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.error.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              const Icon(Icons.error_outline, color: AppColors.error, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      currentStatus.displayLabel,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(color: AppColors.error),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      currentStatus == ServiceStatus.cancelled
                          ? 'Este trasteo no continuará.'
                          : 'Nadie pudo tomarlo esta vez. Con más tiempo es más fácil encontrar conductor.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final currentIndex = stepOf(currentStatus);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.md),
      child: Column(
        children: List.generate(_steps.length, (i) {
          final step = _steps[i];
          final isDone = i < currentIndex || currentStatus == ServiceStatus.completed;
          final isActive = i == currentIndex;
          final isLast = i == _steps.length - 1;

          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Línea + círculo ──────────────────────────────────────
                SizedBox(
                  width: 28,
                  child: Column(
                    children: [
                      AnimatedContainer(
                        duration: (300 + i * 50).ms,
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDone
                              ? AppColors.success
                              : isActive
                                  ? AppColors.primary
                                  : AppColors.surfaceVariant,
                          border: isActive
                              ? Border.all(
                                  color: AppColors.primary.withValues(alpha: 0.3),
                                  width: 3)
                              : null,
                          boxShadow: isActive
                              ? [
                                  BoxShadow(
                                    color: AppColors.primary.withValues(alpha: 0.3),
                                    blurRadius: 8,
                                  ),
                                ]
                              : null,
                        ),
                        child: Icon(
                          isDone ? Icons.check : step.$2,
                          size: 14,
                          color: isDone || isActive
                              ? Colors.white
                              : AppColors.textTertiary,
                        ),
                      ).animate(delay: (i * 60).ms).scale(curve: Curves.elasticOut),
                      if (!isLast)
                        Expanded(
                          child: AnimatedContainer(
                            duration: (400 + i * 50).ms,
                            width: 2,
                            margin: const EdgeInsets.symmetric(vertical: 2),
                            color: isDone ? AppColors.success : AppColors.border,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),

                // ── Texto ─────────────────────────────────────────────────
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16, top: 4),
                    child: Text(
                      step.$1,
                      style: isActive
                          ? Theme.of(context).textTheme.titleSmall
                          : Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: isDone ? AppColors.success : AppColors.textTertiary,
                              ),
                    ),
                  ),
                ),

                // ── Check/Spinner ────────────────────────────────────────
                if (isActive)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primary.withValues(alpha: 0.6),
                      ),
                    ).animate(onPlay: (c) => c.repeat()).rotate(duration: 1200.ms),
                  ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

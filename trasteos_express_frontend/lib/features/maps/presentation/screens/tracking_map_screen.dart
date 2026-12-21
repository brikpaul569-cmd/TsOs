import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/enums/service_status.dart';
import '../../../socket/presentation/cubit/socket_cubit.dart';
import '../../../services/presentation/cubit/trip_cubit.dart';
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

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => sl<TripCubit>(param1: widget.serviceId)..load()),
        BlocProvider(create: (_) => sl<SocketCubit>()..connectAndJoin(widget.serviceId)),
      ],
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.white.withValues(alpha: 0.95),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: AppColors.textPrimary),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Column(
            children: [
              const Text(
                'Seguimiento en vivo',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                '#${widget.serviceId.length > 8 ? widget.serviceId.substring(0, 8) : widget.serviceId}',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
          centerTitle: true,
        ),
        body: BlocConsumer<TripCubit, TripState>(
          listenWhen: (previous, current) => current.error != null && current.trip != null,
          listener: (context, state) => ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(state.error!), backgroundColor: AppColors.error),
          ),
          builder: (context, state) {
            final trip = state.trip;
            if (trip == null) {
              return _LoadingOrError(error: state.error, onRetry: context.read<TripCubit>().load);
            }
            return Stack(
              children: [
                TrackingMapWidget(
                  origin: trip.origin,
                  destination: trip.destination,
                  driverLocation: state.driverLocation,
                ),
                Positioned(
                  top: kToolbarHeight + MediaQuery.of(context).padding.top + 8,
                  right: 16,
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
                    // Drivers do not need their own contact card.
                    driverInfo: state.isDriver ? null : trip.driver,
                    action: state.isDriver && trip.status.nextForDriver != null
                        ? _DriverAction(
                            label: trip.status.driverActionLabel!,
                            isLoading: state.isUpdating,
                            onPressed: context.read<TripCubit>().advance,
                          )
                        : null,
                    expanded: _panelExpanded,
                    onToggle: () => setState(() => _panelExpanded = !_panelExpanded),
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

class _DriverAction extends StatelessWidget {
  final String label;
  final bool isLoading;
  final VoidCallback onPressed;

  const _DriverAction({required this.label, required this.isLoading, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: isLoading ? null : onPressed,
          child: Text(isLoading ? 'Actualizando…' : label),
        ),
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
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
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
  final Map<String, dynamic>? driverInfo;
  final Widget? action;
  final bool expanded;
  final VoidCallback onToggle;

  const _StatusPanel({
    required this.currentStatus,
    required this.driverInfo,
    this.action,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: 350.ms,
      curve: Curves.easeInOutCubic,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(color: Color(0x1A000000), blurRadius: 20, offset: Offset(0, -4)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle + header ────────────────────────────────────────────────
          GestureDetector(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.sm),
              child: Column(
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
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
                              currentStatus.displayLabel,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              _statusDescription(currentStatus),
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        expanded
                            ? Icons.keyboard_arrow_down
                            : Icons.keyboard_arrow_up,
                        color: AppColors.textTertiary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Divider
          const Divider(height: 1),

          // Info conductor (si aplica) ────────────────────────────────────
          if (driverInfo != null)
            _DriverInfoRow(info: driverInfo!)
                .animate()
                .fadeIn(duration: 300.ms),

          if (action != null) action!,

          // Stepper expandido ──────────────────────────────────────────────
          AnimatedSize(
            duration: 350.ms,
            curve: Curves.easeInOutCubic,
            child: expanded
                ? _ServiceStepper(currentStatus: currentStatus)
                    .animate()
                    .fadeIn(duration: 250.ms)
                : const SizedBox.shrink(),
          ),

          SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
        ],
      ),
    );
  }

  String _statusDescription(ServiceStatus s) => switch (s) {
        ServiceStatus.created => 'Tu servicio ha sido registrado',
        ServiceStatus.searchingDriver => 'Buscando el conductor más cercano…',
        ServiceStatus.driverAssigned => 'Un conductor ha sido asignado',
        ServiceStatus.driverAccepted => 'El conductor va hacia tu ubicación',
        ServiceStatus.driverArrived => 'El conductor está en tu puerta',
        ServiceStatus.loading => 'Cargando tus pertenencias',
        ServiceStatus.inTransit => 'Tus cosas están en camino',
        ServiceStatus.unloading => 'Descargando en el destino',
        ServiceStatus.completed => '¡Trasteo completado! 🎉',
        ServiceStatus.cancelled => 'El servicio fue cancelado',
        ServiceStatus.noDriversAvailable => 'No hay conductores disponibles',
        ServiceStatus.canceledByTimeout => 'Cancelado por tiempo de espera',
      };
}

class _StatusIcon extends StatelessWidget {
  final ServiceStatus status;
  const _StatusIcon({required this.status});

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _iconData(status);
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: color, size: 22),
    );
  }

  (IconData, Color) _iconData(ServiceStatus s) => switch (s) {
        ServiceStatus.created => (Icons.add_circle_outline, AppColors.info),
        ServiceStatus.searchingDriver => (Icons.search, AppColors.warning),
        ServiceStatus.driverAssigned => (Icons.person_pin_circle_outlined, AppColors.primary),
        ServiceStatus.driverAccepted => (Icons.directions_car_outlined, AppColors.primary),
        ServiceStatus.driverArrived => (Icons.location_on_outlined, AppColors.warning),
        ServiceStatus.loading => (Icons.inventory_2_outlined, AppColors.info),
        ServiceStatus.inTransit => (Icons.local_shipping_outlined, AppColors.primary),
        ServiceStatus.unloading => (Icons.unarchive_outlined, AppColors.info),
        ServiceStatus.completed => (Icons.check_circle_outline, AppColors.success),
        ServiceStatus.cancelled => (Icons.cancel_outlined, AppColors.error),
        ServiceStatus.noDriversAvailable => (Icons.search_off, AppColors.error),
        ServiceStatus.canceledByTimeout => (Icons.timer_off_outlined, AppColors.error),
      };
}

class _DriverInfoRow extends StatelessWidget {
  final Map<String, dynamic> info;
  const _DriverInfoRow({required this.info});

  @override
  Widget build(BuildContext context) {
    final name = info['name']?.toString() ?? 'Conductor asignado';
    final phone = info['phone']?.toString();
    final vehicle = info['vehicle'] as Map?;
    final plate = vehicle?['plate']?.toString() ?? info['vehiclePlate']?.toString();

    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                name.isNotEmpty ? name[0].toUpperCase() : '?',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                  fontSize: 18,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14)),
                if (plate != null || phone != null)
                  Text(
                    [if (plate != null) 'Placa: $plate', if (phone != null) phone]
                        .join(' · '),
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textTertiary),
                  ),
              ],
            ),
          ),
          if (phone != null)
            Container(
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: IconButton(
                icon: const Icon(Icons.call_outlined,
                    color: AppColors.success, size: 20),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final opened = await launchUrl(Uri(scheme: 'tel', path: phone))
                      .catchError((Object _) => false);
                  if (!opened) {
                    messenger.showSnackBar(SnackBar(content: Text('Llama al $phone')));
                  }
                },
                tooltip: 'Llamar al conductor',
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
    (ServiceStatus.created, 'Servicio creado', Icons.add_circle_outline),
    (ServiceStatus.searchingDriver, 'Buscando conductor', Icons.search),
    (ServiceStatus.driverAssigned, 'Conductor asignado', Icons.person_pin_circle_outlined),
    (ServiceStatus.driverAccepted, 'Conductor en camino', Icons.directions_car_outlined),
    (ServiceStatus.driverArrived, 'Conductor llegó', Icons.location_on_outlined),
    (ServiceStatus.loading, 'Cargando muebles', Icons.inventory_2_outlined),
    (ServiceStatus.inTransit, 'En tránsito', Icons.local_shipping_outlined),
    (ServiceStatus.unloading, 'Descargando', Icons.unarchive_outlined),
    (ServiceStatus.completed, 'Completado', Icons.check_circle_outline),
  ];

  @override
  Widget build(BuildContext context) {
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
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.error,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'El proceso se ha detenido. Por favor intenta solicitar un nuevo servicio más tarde.',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final currentIndex = _steps.indexWhere((s) => s.$1 == currentStatus);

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
                          isDone ? Icons.check : step.$3,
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
                      step.$2,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            isActive ? FontWeight.w700 : FontWeight.w400,
                        color: isDone
                            ? AppColors.success
                            : isActive
                                ? AppColors.textPrimary
                                : AppColors.textTertiary,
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

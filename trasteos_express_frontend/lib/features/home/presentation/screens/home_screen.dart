import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/enums/user_role.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/utils/vehicle_label.dart';
import '../../../socket/presentation/cubit/socket_cubit.dart';
import '../../../admin/presentation/admin_home.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';
import '../../../maps/presentation/cubit/map_cubit.dart';
import '../../../maps/presentation/widgets/home_map_widget.dart';
import '../../../maps/presentation/widgets/search_bar_widget.dart';
import '../../../auth/domain/entities/user_entity.dart';
import '../../../location/driver_location_publisher.dart';
import '../../../places/places_cubit.dart';
import '../../../services/data/trip.dart';
import '../../../services/presentation/widgets/trips_section.dart';
import '../widgets/earnings_card.dart';
import '../widgets/home_shell.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (context) => sl<AuthCubit>()..checkAuth()),
        BlocProvider(create: (context) => sl<SocketCubit>()),
      ],
      child: BlocListener<AuthCubit, AuthState>(
        listener: (context, state) {
          if (state is Unauthenticated) {
            endLiveSession();
            context.go('/login');
          }
        },
        child: BlocBuilder<AuthCubit, AuthState>(
          builder: (context, state) {
            if (state is AuthLoading || state is AuthInitial) {
              return const Scaffold(
                body: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              );
            }

            if (state is! Authenticated) {
              return const SizedBox.shrink();
            }

            final user = state.user;
            final isDriver = user.isDriver;

            return MultiBlocListener(
              listeners: [
                BlocListener<SocketCubit, SocketState>(
                  // The last offer stays in the state: react only when it changes, or any
                  // later socket event would open the same offer again.
                  listenWhen: (previous, current) =>
                      current is SocketConnected &&
                      current.lastDriverOffer !=
                          (previous is SocketConnected ? previous.lastDriverOffer : null),
                  listener: (context, socketState) {
                    if (socketState is SocketConnected &&
                        socketState.lastDriverOffer != null) {
                      final offer = socketState.lastDriverOffer!;
                      if (offer['event'] == 'driver:offerReceived') {
                        context.push('/driver-offer', extra: offer);
                      }
                    }
                  },
                ),
                if (isDriver)
                  BlocListener<SocketCubit, SocketState>(
                    listenWhen: (previous, current) =>
                        current is SocketConnected &&
                        current.lastServiceUpdate?['event'] == 'cancelledByClient' &&
                        current.lastServiceUpdate !=
                            (previous is SocketConnected ? previous.lastServiceUpdate : null),
                    listener: (context, _) => _showCancelledByClient(context),
                  ),
              ],
              child: HomeShell(
                user: user,
                home: switch (user.role) {
                  UserRole.admin => const AdminHome(),
                  UserRole.driver => _DriverHomeScaffold(user: user),
                  UserRole.user => MultiBlocProvider(
                      providers: [
                        BlocProvider(create: (_) => sl<MapCubit>()),
                        BlocProvider(create: (_) => sl<PlacesCubit>()..load()),
                      ],
                      child: _ClientHomeScaffold(user: user),
                    ),
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A dialog, not a passing message: the driver may be looking at the road or at another app.
void _showCancelledByClient(BuildContext context) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('El cliente canceló el trasteo'),
        content: const Text('Ya no tienes que hacer este viaje.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Entendido')),
        ],
      ),
    );

class _DriverHomeScaffold extends StatelessWidget {
  final UserEntity user;
  const _DriverHomeScaffold({required this.user});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: Row(
          children: [
            AppBadge.initial(user.name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Hola, ${user.name.split(' ').first}', overflow: TextOverflow.ellipsis),
                  Text('Conductor', style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: _DriverContent(user: user),
      ),
    );
  }
}

class _ClientHomeScaffold extends StatelessWidget {
  final UserEntity user;
  const _ClientHomeScaffold({required this.user});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        // Every child is positioned: a loose one would shrink the whole screen to its size.
        children: [
          const Positioned.fill(child: HomeMapWidget()),
          Positioned(
            top: MediaQuery.paddingOf(context).top + AppSpacing.sm,
            left: AppSpacing.md,
            child: AppCard(
              floating: true,
              padding: const EdgeInsets.fromLTRB(6, 6, AppSpacing.md, 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppBadge.initial(user.name, size: 36),
                  const SizedBox(width: AppSpacing.sm),
                  Text('Hola, ${user.name.split(' ').first}', style: Theme.of(context).textTheme.titleSmall),
                ],
              ),
            ),
          ),
          Positioned(
            left: AppSpacing.md,
            right: AppSpacing.md,
            bottom: AppSpacing.sm,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // The keyboard leaves no room for both.
                if (MediaQuery.viewInsetsOf(context).bottom == 0)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 170),
                    child: SingleChildScrollView(child: TripsSection(onLoaded: context.read<PlacesCubit>().useTrips)),
                  ),
                _ClientFloatingCard(user: user),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ClientFloatingCard extends StatelessWidget {
  final UserEntity user;
  const _ClientFloatingCard({required this.user});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      floating: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('¿A dónde vamos?', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          const MapSearchBar(hintText: 'Dirección de recogida', isOrigin: true),
          const SizedBox(height: AppSpacing.sm),
          const MapSearchBar(hintText: 'Dirección de entrega', isOrigin: false),
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: 'Solicitar trasteo',
            icon: Icons.local_shipping_outlined,
            onPressed: () {
              final mapState = context.read<MapCubit>().state;
              context.push('/request-service', extra: {
                'origin': mapState.origin,
                'destination': mapState.destination,
                'originAddress': mapState.originAddress,
                'destinationAddress': mapState.destinationAddress,
              });
            },
          ),
        ],
      ),
    ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.15);
  }
}

// ─── Contenido para CONDUCTOR ─────────────────────────────────────────────────

class _DriverContent extends StatefulWidget {
  final UserEntity user;
  const _DriverContent({required this.user});

  @override
  State<_DriverContent> createState() => _DriverContentState();
}

class _DriverContentState extends State<_DriverContent> {
  bool _isUpdatingAvailability = false;
  bool _onTrip = false;

  /// Null until the first successful load.
  List<Trip>? _trips;
  final _location = sl<DriverLocationPublisher>();
  @override
  void initState() {
    super.initState();
    // Also when unavailable: a driver on a trip must hear that it was cancelled.
    context.read<SocketCubit>().connectAndJoinDriver(widget.user.id);
    if (widget.user.available == true) _startPublishing();
    // They may have been approved since the last time.
    if (!widget.user.isApproved) context.read<AuthCubit>().refreshUser();
  }

  /// Without a position the backend never offers trips, so say so instead of failing silently.
  Future<void> _startPublishing() async {
    final problem = await _location.ensurePermission();
    if (!mounted) return;
    // They may have gone offline while the permission dialog was open.
    final auth = context.read<AuthCubit>().state;
    if (auth is! Authenticated || (auth.user.available != true && !_onTrip)) return;
    if (problem == null) {
      _location.start();
    } else {
      _showMessage(problem);
    }
  }

  /// The client follows the driver on the map during the whole trip, also if the app was closed meanwhile.
  Future<void> _onTrips(List<Trip> trips) async {
    if (!mounted) return;
    setState(() => _trips = trips);
    final wasOnTrip = _onTrip;
    _onTrip = trips.any((trip) => trip.status.isActive);
    if (_onTrip == wasOnTrip) return;
    if (_onTrip) return _startPublishing();

    // The server makes them available again when a trip ends.
    final auth = context.read<AuthCubit>();
    await auth.refreshUser();
    final state = auth.state;
    if (mounted && !_onTrip && state is Authenticated && state.user.available != true) _location.stop();
  }

  void _showMessage(String message) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );

  Future<void> _toggleAvailability(bool nextValue) async {
    if (_isUpdatingAvailability) return;
    setState(() => _isUpdatingAvailability = true);
    final authCubit = context.read<AuthCubit>();
    final error = (nextValue ? await _location.ensurePermission() : null) ??
        await authCubit.updateDriverAvailability(nextValue);

    if (!mounted) return;
    setState(() => _isUpdatingAvailability = false);

    if (error != null) {
      _showMessage(error);
      return;
    }

    final userId = (context.read<AuthCubit>().state as Authenticated).user.id;
    if (nextValue) {
      context.read<SocketCubit>().connectAndJoinDriver(userId);
      _location.start();
    } else if (!_onTrip) {
      _location.stop();
    }
  }

  Future<void> _openDocuments() async {
    final auth = context.read<AuthCubit>();
    await context.push('/documents');
    if (!auth.isClosed) await auth.refreshUser();
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthCubit>().state;
    final user = authState is Authenticated ? authState.user : widget.user;
    final isActive = user.available ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Nobody can be available before being approved.
        if (user.isApproved) ...[
          if (user.documentsToResend > 0) ...[
            AppCard(
              color: AppColors.accent,
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('Envía otra vez un documento'),
                subtitle: const Text('Mira cuál y por qué en Mis documentos.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _openDocuments,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          _AvailabilityCard(
            isActive: isActive,
            isLoading: _isUpdatingAvailability,
            onChanged: _toggleAvailability,
          ),
        ] else
          AppCard(
            color: AppColors.accent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Tu cuenta está en revisión', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: AppSpacing.xs),
                Text(user.documentsToResend > 0
                    ? 'Debes enviar otra vez algún documento. Mira cuál y por qué en Mis documentos.'
                    : 'Envía una foto de tu licencia, tu tarjeta de propiedad, tu SOAT y tu cara. '
                        'Cuando te aprobemos podrás recibir viajes.'),
                const SizedBox(height: AppSpacing.md),
                AppButton(
                  label: 'Mis documentos',
                  onPressed: _openDocuments,
                ),
              ],
            ),
          ),

        ValueListenableBuilder<bool>(
          valueListenable: _location.isFailing,
          builder: (_, failing, _) => failing
              ? const Padding(
                  padding: EdgeInsets.only(top: AppSpacing.md),
                  child: Card(
                    child: ListTile(
                      leading: Icon(Icons.location_off, color: AppColors.error),
                      title: Text('No estamos recibiendo tu ubicación'),
                      subtitle: Text('Revisa el GPS y tu conexión para seguir recibiendo solicitudes.'),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),

        // A new driver has nothing to add up yet.
        if (_trips != null && user.isApproved) ...[
          const SizedBox(height: AppSpacing.md),
          EarningsCard(trips: _trips!),
        ],
        const SizedBox(height: AppSpacing.md),
        _VehicleCard(user: user),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          padding: EdgeInsets.zero,
          child: ListTile(
            onTap: () => context.push('/open-moves'),
            contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
            leading: const AppBadge.icon(Icons.event_available_outlined),
            title: Text('Trasteos programados', style: Theme.of(context).textTheme.titleMedium),
            subtitle: const Text('Reserva trabajo para los próximos días'),
            trailing: const Icon(Icons.chevron_right),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TripsSection(onLoaded: _onTrips),
      ],
    );
  }
}

// ─── Tarjetas del conductor ───────────────────────────────────────────────────

class _AvailabilityCard extends StatelessWidget {
  final bool isActive;
  final bool isLoading;
  final ValueChanged<bool> onChanged;

  const _AvailabilityCard({
    required this.isActive,
    required this.onChanged,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AppCard(
      color: isActive ? AppColors.accent : AppColors.surface,
      padding: EdgeInsets.zero,
      child: SwitchListTile(
        value: isActive,
        onChanged: isLoading ? null : onChanged,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
        title: Text(isActive ? 'Disponible' : 'No disponible', style: text.titleLarge),
        subtitle: Text(
          isActive ? 'Estás recibiendo solicitudes' : 'Actívate para recibir servicios',
          style: text.bodyMedium,
        ),
      ),
    );
  }
}

class _VehicleCard extends StatelessWidget {
  final UserEntity user;
  const _VehicleCard({required this.user});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = [user.vehicle?.brand ?? user.vehicleBrand, user.vehicle?.model].nonNulls.join(' ');
    final plate = user.vehicle?.plate ?? user.vehiclePlate;
    final rating = user.rating ?? 0;

    return AppCard(
      child: Row(
        children: [
          const AppBadge.icon(Icons.local_shipping_outlined),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Tu vehículo' : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleMedium,
                ),
                Text([plate, vehicleLabel(user.vehicleType)].nonNulls.join(' · '), style: text.bodySmall),
              ],
            ),
          ),
          if (rating > 0)
            Semantics(
              label: 'Calificación ${rating.toStringAsFixed(1)}',
              excludeSemantics: true,
              child: Row(
                children: [
                  const Icon(Icons.star_rounded, color: AppColors.warning, size: 20),
                  const SizedBox(width: AppSpacing.xs),
                  Text(rating.toStringAsFixed(1), style: text.titleMedium),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

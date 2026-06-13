import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
import '../../../socket/presentation/cubit/socket_cubit.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';
import '../../../maps/presentation/cubit/map_cubit.dart';
import '../../../maps/presentation/widgets/home_map_widget.dart';
import '../../../maps/presentation/widgets/search_bar_widget.dart';
import '../../../auth/domain/entities/user_entity.dart';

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
          if (state is Unauthenticated) context.go('/login');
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
              ],
              child: isDriver
                  ? _DriverHomeScaffold(user: user)
                  : BlocProvider(
                      create: (_) => sl<MapCubit>(),
                      child: _ClientHomeScaffold(user: user),
                    ),
            );
          },
        ),
      ),
    );
  }
}

class _DriverHomeScaffold extends StatelessWidget {
  final UserEntity user;
  const _DriverHomeScaffold({required this.user});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 220,
            pinned: true,
            backgroundColor: AppColors.primary,
            actions: [
              IconButton(
                icon: const Icon(Icons.logout, color: Colors.white),
                tooltip: 'Cerrar sesión',
                onPressed: () => context.read<AuthCubit>().logout(),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: _HeaderBackground(user: user),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                _DriverContent(user: user),
              ]),
            ),
          ),
        ],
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
        children: [
          const Positioned.fill(child: HomeMapWidget()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Hola, ${user.name.split(' ').first}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        shadows: [Shadow(color: Colors.black45, blurRadius: 8)],
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.logout, color: Colors.white),
                    tooltip: 'Cerrar sesión',
                    onPressed: () => context.read<AuthCubit>().logout(),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: AppSpacing.md,
            right: AppSpacing.md,
            bottom: AppSpacing.lg,
            child: _ClientFloatingCard(user: user),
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
    return Material(
      elevation: 12,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '¿A dónde vamos?',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            const MapSearchBar(
              hintText: 'Dirección de recogida',
              isOrigin: true,
            ),
            const SizedBox(height: AppSpacing.xs),
            const MapSearchBar(
              hintText: 'Dirección de entrega',
              isOrigin: false,
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: () {
                final mapState = context.read<MapCubit>().state;
                context.push('/request-service', extra: {
                  'origin': mapState.origin,
                  'destination': mapState.destination,
                  'originAddress': mapState.originAddress,
                  'destinationAddress': mapState.destinationAddress,
                });
              },
              icon: const Icon(Icons.local_shipping_outlined),
              label: const Text('Solicitar trasteo'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
              ),
            ),
          ],
        ),
      ),
    ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.15);
  }
}

// ─── Header ───────────────────────────────────────────────────────────────────

class _HeaderBackground extends StatelessWidget {
  final UserEntity user;
  const _HeaderBackground({required this.user});

  @override
  Widget build(BuildContext context) {
    final initial = user.name.isNotEmpty ? user.name[0].toUpperCase() : '?';
    final isDriver = user.isDriver;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryDark, AppColors.primary, AppColors.primaryLight],
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg, vertical: AppSpacing.md),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // Avatar
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.25),
                      shape: BoxShape.circle,
                      border:
                          Border.all(color: Colors.white.withOpacity(0.5), width: 2),
                    ),
                    child: Center(
                      child: Text(
                        initial,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ).animate().scale(duration: 400.ms, curve: Curves.elasticOut),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hola, ${user.name.split(' ').first}!',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ).animate().slideX(begin: 0.2, duration: 350.ms),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusFull),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isDriver
                                    ? Icons.local_shipping_outlined
                                    : Icons.person_outline,
                                color: Colors.white,
                                size: 13,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isDriver ? 'Conductor' : 'Cliente',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ).animate().fadeIn(delay: 200.ms),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Contenido para CLIENTE ───────────────────────────────────────────────────

class _UserContent extends StatelessWidget {
  final UserEntity user;
  const _UserContent({required this.user});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Stats rápidas
        Row(
          children: [
            _StatCard(
              icon: Icons.history_outlined,
              label: 'Servicios',
              value: '0',
              color: AppColors.info,
            ),
            const SizedBox(width: AppSpacing.sm),
            _StatCard(
              icon: Icons.star_outline_rounded,
              label: 'Valoración',
              value: '—',
              color: AppColors.warning,
            ),
          ],
        ).animate().fadeIn(delay: 100.ms),

        const SizedBox(height: AppSpacing.lg),

        // Acción principal
        _ActionCard(
          icon: Icons.add_location_alt_outlined,
          title: 'Solicitar trasteo',
          subtitle: 'Consigue un conductor para tu mudanza ahora',
          color: AppColors.primary,
          onTap: () {
            context.push('/request-service');
          },
        ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.1),

        const SizedBox(height: AppSpacing.sm),

        _ActionCard(
          icon: Icons.map_outlined,
          title: 'Ver seguimiento de prueba',
          subtitle: 'Simula el estado de un servicio en vivo',
          color: AppColors.info,
          onTap: () => context.push('/tracking/dummy-service-123'),
        ).animate().fadeIn(delay: 300.ms).slideY(begin: 0.1),

        const SizedBox(height: AppSpacing.lg),

        _SectionTitle(label: 'Servicios recientes'),
        const SizedBox(height: AppSpacing.sm),

        _EmptyState(
          icon: Icons.history_toggle_off_outlined,
          message: 'Aún no tienes servicios.\n¡Solicita tu primer trasteo!',
        ).animate().fadeIn(delay: 400.ms),
      ],
    );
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

  @override
  void initState() {
    super.initState();
    if (widget.user.available == true) {
      context.read<SocketCubit>().connectAndJoinDriver(widget.user.id);
    }
  }

  Future<void> _toggleAvailability(bool nextValue) async {
    if (_isUpdatingAvailability) return;
    setState(() => _isUpdatingAvailability = true);

    final error = await context.read<AuthCubit>().updateDriverAvailability(nextValue);

    if (!mounted) return;
    setState(() => _isUpdatingAvailability = false);

    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), behavior: SnackBarBehavior.floating),
      );
      return;
    }

    final userId = (context.read<AuthCubit>().state as Authenticated).user.id;
    if (nextValue) {
      context.read<SocketCubit>().connectAndJoinDriver(userId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthCubit>().state;
    final user = authState is Authenticated ? authState.user : widget.user;
    final rating = user.rating ?? 0.0;
    final isActive = user.available ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _StatCard(
              icon: Icons.star_rounded,
              label: 'Calificación',
              value: rating > 0 ? rating.toStringAsFixed(1) : '—',
              color: AppColors.warning,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _StatCard(
                icon: Icons.local_shipping_outlined,
                label: 'Vehículo',
                value: user.vehicleType ?? '—',
                color: AppColors.info,
              ),
            ),
          ],
        ).animate().fadeIn(delay: 100.ms),

        const SizedBox(height: AppSpacing.lg),

        _AvailabilityCard(
          isActive: isActive,
          isLoading: _isUpdatingAvailability,
          onChanged: _toggleAvailability,
        ),

        const SizedBox(height: AppSpacing.sm),

        // Info del vehículo
        if (user.vehicle != null || user.vehiclePlate != null)
          _VehicleCard(user: user).animate().fadeIn(delay: 250.ms),

        const SizedBox(height: AppSpacing.sm),

        _ActionCard(
          icon: Icons.map_outlined,
          title: 'Ver seguimiento de prueba',
          subtitle: 'Visualiza el panel de estados del servicio',
          color: AppColors.info,
          onTap: () => context.push('/tracking/dummy-service-123'),
        ).animate().fadeIn(delay: 300.ms),

        const SizedBox(height: AppSpacing.lg),

        _SectionTitle(label: 'Servicios recientes'),
        const SizedBox(height: AppSpacing.sm),

        _EmptyState(
          icon: Icons.directions_car_outlined,
          message: 'Aún no has completado ningún servicio.',
        ).animate().fadeIn(delay: 400.ms),
      ],
    );
  }
}

// ─── Widgets compartidos ──────────────────────────────────────────────────────

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          border: Border.all(color: color.withOpacity(0.15)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [color.withOpacity(0.8), color],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Icon(icon, color: Colors.white, size: 24),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.textTertiary),
          ],
        ),
      ),
    );
  }
}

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
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isActive
              ? [const Color(0xFF2B8A3E), const Color(0xFF37B24D)]
              : [AppColors.surfaceVariant, AppColors.surfaceVariant],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        boxShadow: [
          BoxShadow(
            color: (isActive ? AppColors.success : Colors.black).withOpacity(0.1),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          AnimatedContainer(
            duration: 300.ms,
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isActive ? Colors.white : AppColors.textTertiary,
              boxShadow: isActive
                  ? [BoxShadow(color: Colors.white.withOpacity(0.6), blurRadius: 6)]
                  : [],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isActive ? 'Disponible' : 'No disponible',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: isActive ? Colors.white : AppColors.textSecondary,
                  ),
                ),
                Text(
                  isActive
                      ? 'Estás recibiendo solicitudes'
                      : 'Actívate para recibir servicios',
                  style: TextStyle(
                    fontSize: 12,
                    color: isActive
                        ? Colors.white.withOpacity(0.8)
                        : AppColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: isActive,
            activeColor: Colors.white,
            activeTrackColor: Colors.white.withOpacity(0.3),
            inactiveThumbColor: AppColors.textTertiary,
            inactiveTrackColor: AppColors.border,
            onChanged: isLoading ? null : onChanged,
          ),
        ],
      ),
    ).animate().fadeIn(delay: 150.ms).slideY(begin: 0.1);
  }
}

class _VehicleCard extends StatelessWidget {
  final UserEntity user;
  const _VehicleCard({required this.user});

  @override
  Widget build(BuildContext context) {
    final plate = user.vehicle?.plate ?? user.vehiclePlate ?? '—';
    final brand = user.vehicle?.brand ?? user.vehicleBrand ?? '—';
    final model = user.vehicle?.model ?? '—';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.info.withOpacity(0.1),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: const Icon(Icons.local_shipping_outlined,
                color: AppColors.info, size: 24),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$brand $model',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  'Placa: $plate',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.info.withOpacity(0.1),
                borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
              ),
              child: Text(
                user.vehicleType ?? '—',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.info,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String label;
  const _SectionTitle({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        fontWeight: FontWeight.w800,
        fontSize: 17,
        color: AppColors.textPrimary,
        letterSpacing: -0.3,
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  const _EmptyState({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      ),
      child: Column(
        children: [
          Icon(icon, size: 48, color: AppColors.textTertiary),
          const SizedBox(height: AppSpacing.sm),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textTertiary,
              fontSize: 14,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

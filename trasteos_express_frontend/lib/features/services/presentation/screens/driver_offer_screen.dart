import 'dart:async';
import 'dart:ui';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/utils/currency.dart';
import '../../../socket/data/socket_service.dart';

class DriverOfferScreen extends StatefulWidget {
  final Map<String, dynamic> offerData;
  const DriverOfferScreen({super.key, required this.offerData});

  @override
  State<DriverOfferScreen> createState() => _DriverOfferScreenState();
}

class _DriverOfferScreenState extends State<DriverOfferScreen> {
  int _secondsLeft = 15;
  Timer? _timer;
  StreamSubscription<dynamic>? _offerEvents;
  bool _responding = false;

  /// Set before leaving: events keep arriving during the exit animation and would pop twice.
  bool _closed = false;
  late final ApiClient _apiClient;

  @override
  void initState() {
    super.initState();
    _apiClient = sl<ApiClient>();
    _startTimer();
    // Close as soon as another driver takes it or the server expires it.
    _offerEvents = sl<SocketService>().driverOfferStream.listen((event) {
      final isThisOffer = event['serviceId'] == widget.offerData['serviceId'];
      if (!isThisOffer || event['event'] == 'driver:offerReceived' || _responding) return;
      _rejectOffer(expired: true);
    });
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsLeft > 0) {
        setState(() => _secondsLeft--);
      } else {
        _timer?.cancel();
        _rejectOffer(expired: true);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _offerEvents?.cancel();
    super.dispose();
  }

  Future<void> _acceptOffer() async {
    if (_closed) return;
    _timer?.cancel();
    final serviceId = widget.offerData['serviceId'] as String?;
    if (serviceId == null) {
      _showError('No se pudo identificar el servicio.');
      return;
    }

    setState(() => _responding = true);
    try {
      // Llama al endpoint atómico de aceptación — solo el primero en llegar gana.
      await _apiClient.dio.post('/services/$serviceId/driver-response', data: {'accept': true});
      if (mounted) {
        _closed = true;
        context.pushReplacement('/tracking/$serviceId');
      }
    } on DioException catch (e) {
      // 400 = oferta ya tomada por otro conductor
      _showError(apiErrorMessage(e, fallback: 'Oferta no disponible'));
      if (mounted) {
        _closed = true;
        context.pop();
      }
    } finally {
      if (mounted) setState(() => _responding = false);
    }
  }

  Future<void> _rejectOffer({bool expired = false}) async {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    final serviceId = widget.offerData['serviceId'] as String?;
    if (serviceId != null && !expired) {
      // Fire-and-forget: informar al backend del rechazo; si falla, el batch timeout lo maneja.
      _apiClient.dio.post('/services/$serviceId/driver-response', data: {'accept': false}).ignore();
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(expired ? 'La oferta ya no está disponible' : 'Oferta rechazada')),
      );
      context.pop();
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: AppColors.error));
  }

  @override
  Widget build(BuildContext context) {
    final origin = widget.offerData['originAddress'] ?? 'Origen desconocido';
    final destination = widget.offerData['destinationAddress'] ?? 'Destino desconocido';
    final price = widget.offerData['totalPrice'] ?? 0;
    final helpers = widget.offerData['helpersCount'] ?? 0;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Fondo animado y premium
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF0F2027), Color(0xFF203A43), Color(0xFF2C5364)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          // Blur de fondo
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(color: Colors.black.withValues(alpha: 0.2)),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Details scroll; the answer buttons below stay visible on any screen size.
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Título principal
                          const Text(
                            '¡NUEVA SOLICITUD!',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: 2,
                            ),
                          ).animate().fadeIn(duration: 400.ms).slideY(begin: -0.2),
                          const SizedBox(height: AppSpacing.lg),

                          // Reloj regresivo (Countdown)
                          Center(
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    SizedBox(
                                      width: 120,
                                      height: 120,
                                      child: CircularProgressIndicator(
                                        value: _secondsLeft / 15,
                                        backgroundColor: Colors.white24,
                                        color:
                                            _secondsLeft > 5 ? AppColors.success : AppColors.error,
                                        strokeWidth: 12,
                                        strokeCap: StrokeCap.round,
                                      ),
                                    ),
                                    Text(
                                      '$_secondsLeft',
                                      style: TextStyle(
                                        fontSize: 48,
                                        fontWeight: FontWeight.bold,
                                        color: _secondsLeft > 5 ? Colors.white : AppColors.error,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                              .animate(onPlay: (controller) => controller.repeat(reverse: true))
                              .scale(
                                begin: const Offset(1, 1),
                                end: const Offset(1.05, 1.05),
                                duration: 500.ms,
                              ),

                          const SizedBox(height: AppSpacing.lg),

                          // Tarjeta Glassmorphism para los detalles
                          ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
                              child: Container(
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      '${formatCop(price as num)} COP',
                                      style: const TextStyle(
                                        fontSize: 34,
                                        fontWeight: FontWeight.w900,
                                        // The theme green is unreadable on this dark background.
                                        color: Color(0xFF69DB7C),
                                        shadows: [
                                          Shadow(
                                            color: Colors.black26,
                                            blurRadius: 10,
                                            offset: Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                    const Divider(color: Colors.white24),
                                    ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      leading: Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: AppColors.primary.withValues(alpha: 0.2),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.location_on,
                                          color: AppColors.primary,
                                          size: 28,
                                        ),
                                      ),
                                      title: const Text(
                                        'Origen',
                                        style: TextStyle(color: Colors.white70, fontSize: 14),
                                      ),
                                      subtitle: Text(
                                        origin,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      leading: Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: AppColors.info.withValues(alpha: 0.2),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.flag,
                                          color: AppColors.info,
                                          size: 28,
                                        ),
                                      ),
                                      title: const Text(
                                        'Destino',
                                        style: TextStyle(color: Colors.white70, fontSize: 14),
                                      ),
                                      subtitle: Text(
                                        destination,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const Divider(color: Colors.white24),
                                    const SizedBox(height: AppSpacing.sm),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                      children: [
                                        _InfoBadge(
                                          icon: Icons.people_alt,
                                          label: helpers == 1 ? '1 ayudante' : '$helpers ayudantes',
                                        ),
                                        _InfoBadge(
                                          icon: Icons.local_shipping,
                                          label: _vehicleLabel(widget.offerData['vehicleType']),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.1),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Botones de acción
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _responding ? null : () => _rejectOffer(),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            side: const BorderSide(color: AppColors.error, width: 2),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          child: const Text(
                            'RECHAZAR',
                            style: TextStyle(
                              color: AppColors.error,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _responding ? null : _acceptOffer,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.success,
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            elevation: 8,
                            shadowColor: AppColors.success.withValues(alpha: 0.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          child:
                              _responding
                                  ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  )
                                  : const Text(
                                    'ACEPTAR',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1,
                                    ),
                                  ),
                        ),
                      ),
                    ],
                  ).animate().fadeIn(delay: 400.ms).slideY(begin: 0.2),
                  const SizedBox(height: AppSpacing.md),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _vehicleLabel(Object? type) => switch (type) {
  'SMALL' => 'Pequeño',
  'MEDIUM' => 'Mediano',
  'LARGE' => 'Grande',
  _ => 'Vehículo',
};

class _InfoBadge extends StatelessWidget {
  final IconData icon;
  final String label;

  const _InfoBadge({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black26,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white70, size: 20),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/utils/cargo_label.dart';
import '../../../../core/utils/currency.dart';
import '../../../../core/utils/vehicle_label.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/route_points.dart';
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
    final cargo = widget.offerData['inventorySummary'] as Map? ?? const {};
    final pickupFloor = floorLabel(cargo['floorOrigin'], cargo['elevatorOrigin']);
    final deliveryFloor = floorLabel(cargo['floorDestination'], cargo['elevatorDestination']);

    final text = Theme.of(context).textTheme;
    final urgent = _secondsLeft <= 5;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Details scroll; the answer buttons below stay visible on any screen size.
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text('Nueva solicitud', style: text.headlineSmall)),
                          const SizedBox(width: AppSpacing.md),
                          _Countdown(secondsLeft: _secondsLeft, color: urgent ? AppColors.error : AppColors.primary),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text('Valor del servicio', style: text.bodyMedium),
                      Text('${formatCop(price as num)} COP', style: text.displaySmall),
                      const SizedBox(height: AppSpacing.lg),
                      AppCard(child: RoutePoints(origin: origin, destination: destination)),
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          AppPill(
                            icon: Icons.local_shipping_outlined,
                            label: vehicleLabel(widget.offerData['vehicleType']),
                          ),
                          AppPill(
                            icon: Icons.people_outline,
                            label: switch (helpers) {
                              0 => 'Sin ayudantes',
                              1 => '1 ayudante',
                              _ => '$helpers ayudantes',
                            },
                          ),
                          if (pickupFloor != null)
                            AppPill(icon: Icons.stairs_outlined, label: 'Recogida: ${pickupFloor.toLowerCase()}'),
                          if (deliveryFloor != null)
                            AppPill(icon: Icons.stairs_outlined, label: 'Entrega: ${deliveryFloor.toLowerCase()}'),
                          for (final item in largeItemLabels(cargo['largeItems']))
                            AppPill(icon: Icons.chair_outlined, label: item),
                          if (cargo['hasFragileItems'] == true)
                            const AppPill(icon: Icons.wine_bar_outlined, label: 'Objetos frágiles'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              AppButton(label: 'Aceptar', isLoading: _responding, onPressed: _acceptOffer),
              const SizedBox(height: AppSpacing.sm),
              AppButton.secondary(label: 'Rechazar', onPressed: _responding ? null : () => _rejectOffer()),
            ],
          ),
        ),
      ),
    );
  }
}

class _Countdown extends StatelessWidget {
  final int secondsLeft;
  final Color color;

  const _Countdown({required this.secondsLeft, required this.color});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$secondsLeft segundos para responder',
      excludeSemantics: true,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.square(
            dimension: 64,
            child: CircularProgressIndicator(
              value: secondsLeft / 15,
              backgroundColor: AppColors.border,
              color: color,
              strokeWidth: 6,
              strokeCap: StrokeCap.round,
            ),
          ),
          Text('$secondsLeft', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: color)),
        ],
      ),
    );
  }
}

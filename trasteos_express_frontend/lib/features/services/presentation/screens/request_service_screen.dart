import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/utils/currency.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/route_points.dart';

/// Pantalla paso a paso para solicitar un trasteo.
///
/// Recibe opcionalmente las coordenadas y direcciones seleccionadas
/// en el mapa del Home para precargar el formulario.
///
/// Flujo:
///   1. Ruta y detalles (origen, destino, vehículo, ayudantes)
///   2. Inventario (habitaciones, cajas, frágiles)
///   3. Resumen y cotización → creación del servicio → búsqueda de conductor
class RequestServiceScreen extends StatefulWidget {
  final LatLng? origin;
  final LatLng? destination;
  final String? originAddress;
  final String? destinationAddress;

  const RequestServiceScreen({
    super.key,
    this.origin,
    this.destination,
    this.originAddress,
    this.destinationAddress,
  });

  @override
  State<RequestServiceScreen> createState() => _RequestServiceScreenState();
}

class _RequestServiceScreenState extends State<RequestServiceScreen> {
  int _currentStep = 0;

  // ── Datos del formulario ──────────────────────────────────
  String _vehicleType = 'MEDIUM';
  int _helpersCount = 0;
  final TextEditingController _originController = TextEditingController();
  final TextEditingController _destController = TextEditingController();

  // Coordenadas recibidas del mapa
  LatLng? _originCoords;
  LatLng? _destCoords;

  // Inventario
  int _rooms = 1;
  int _boxes = 5;
  bool _hasFragile = false;

  // Estado de red
  bool _isLoading = false;
  String? _errorMessage;
  Map<String, dynamic>? _quoteResult;

  /// Set once the service exists, so retrying a failed search does not create it twice.
  String? _createdServiceId;

  /// Same fares as the backend, only to label the options; the quote is authoritative.
  static const _helperFares = {'SMALL': 35000, 'MEDIUM': 45000, 'LARGE': 55000};

  // Cliente HTTP inyectado por GetIt
  late final ApiClient _apiClient;

  @override
  void initState() {
    super.initState();
    _apiClient = sl<ApiClient>();

    // Precargar direcciones y coordenadas si vienen del Home
    if (widget.originAddress != null) {
      _originController.text = widget.originAddress!;
    }
    if (widget.destinationAddress != null) {
      _destController.text = widget.destinationAddress!;
    }
    _originCoords = widget.origin;
    _destCoords = widget.destination;
  }

  @override
  void dispose() {
    _originController.dispose();
    _destController.dispose();
    super.dispose();
  }

  // ── Paso 3a: Cotizar con el backend ───────────────────────
  Future<void> _quoteService() async {
    // Validación básica de coordenadas
    if (_originCoords == null || _destCoords == null) {
      setState(() => _errorMessage =
          'Selecciona origen y destino en el mapa antes de continuar.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final response = await _apiClient.dio.post('/services/quote', data: {
        'origin': {
          'type': 'Point',
          'coordinates': [_originCoords!.longitude, _originCoords!.latitude],
        },
        'destination': {
          'type': 'Point',
          'coordinates': [_destCoords!.longitude, _destCoords!.latitude],
        },
        'vehicleType': _vehicleType,
        'helpersCount': _helpersCount,
        'city': 'Bogotá',
      });

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _createdServiceId = null;
        _quoteResult = response.data as Map<String, dynamic>;
        _currentStep = 2;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error al cotizar: ${apiErrorMessage(e)}';
      });
    }
  }

  // ── Paso 3b: Crear servicio + iniciar búsqueda de conductor ─
  Future<void> _confirmService() async {
    if (_quoteResult == null) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // 1) POST /services → crea el documento; el servidor calcula el precio
      _createdServiceId ??= (await _apiClient.dio.post('/services', data: {
        'origin': {
          'type': 'Point',
          'coordinates': [_originCoords!.longitude, _originCoords!.latitude],
        },
        'destination': {
          'type': 'Point',
          'coordinates': [_destCoords!.longitude, _destCoords!.latitude],
        },
        'originAddress': _originController.text,
        'destinationAddress': _destController.text,
        'vehicleType': _vehicleType,
        'helpersCount': _helpersCount,
        'inventory': {
          'rooms': _rooms,
          'largeItems': [],
          'boxesEstimated': _boxes,
          'hasFragileItems': _hasFragile,
          'hasStairsOrigin': false,
          'hasStairsDestination': false,
        },
      })).data['_id'] as String;
      final serviceId = _createdServiceId!;

      // 2) POST /services/:id/start-driver-search → búsqueda automática
      await _apiClient.dio.post('/services/$serviceId/start-driver-search');


      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Buscando el mejor conductor para ti...',
            ),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
        context.pushReplacement('/tracking/$serviceId');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error al crear servicio: ${apiErrorMessage(e)}';
      });
    }
  }


  // ══════════════════════════════════════════════════════════════
  //  UI
  // ══════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Solicitar trasteo')),
      body: Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(primary: AppColors.primary),
        ),
        child: Column(
          children: [
            // Banner de error global
            if (_errorMessage != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: AppColors.error),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(color: AppColors.error),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      tooltip: 'Cerrar aviso',
                      onPressed: () =>
                          setState(() => _errorMessage = null),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: Stepper(
                currentStep: _currentStep,
                type: StepperType.vertical,
                elevation: 0,
                controlsBuilder: (context, details) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 24.0),
                    child: Column(
                      children: [
                        AppButton(
                          label: _currentStep == 2 ? 'Confirmar y solicitar' : 'Continuar',
                          isLoading: _isLoading,
                          onPressed: details.onStepContinue,
                        ),
                        if (_currentStep > 0)
                          TextButton(
                            onPressed: _isLoading ? null : details.onStepCancel,
                            child: const Text('Atrás'),
                          ),
                      ],
                    ),
                  );
                },
                onStepContinue: () {
                  if (_currentStep == 0) {
                    final hasRoute = _originCoords != null && _destCoords != null;
                    setState(() {
                      _errorMessage = hasRoute
                          ? null
                          : 'Vuelve al mapa y elige la recogida y la entrega de la lista de sugerencias.';
                      if (hasRoute) _currentStep = 1;
                    });
                  } else if (_currentStep == 1) {
                    _quoteService();
                  } else if (_currentStep == 2) {
                    _confirmService();
                  }
                },
                onStepCancel: () {
                  if (_currentStep > 0) {
                    setState(() => _currentStep -= 1);
                  } else {
                    context.pop();
                  }
                },
                steps: [
                  Step(
                    title: Text('Ruta y vehículo', style: Theme.of(context).textTheme.titleMedium),
                    subtitle: const Text('¿De dónde a dónde vamos?'),
                    isActive: _currentStep >= 0,
                    state: _currentStep > 0
                        ? StepState.complete
                        : StepState.indexed,
                    content:
                        _buildStep1().animate().fadeIn().slideY(begin: 0.1),
                  ),
                  Step(
                    title: Text('Inventario', style: Theme.of(context).textTheme.titleMedium),
                    subtitle: const Text('¿Qué vamos a llevar?'),
                    isActive: _currentStep >= 1,
                    state: _currentStep > 1
                        ? StepState.complete
                        : StepState.indexed,
                    content:
                        _buildStep2().animate().fadeIn().slideY(begin: 0.1),
                  ),
                  Step(
                    title: Text('Resumen y precio', style: Theme.of(context).textTheme.titleMedium),
                    isActive: _currentStep >= 2,
                    content:
                        _buildStep3().animate().fadeIn().slideY(begin: 0.1),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── STEP 1: Ruta y Detalles ────────────────────────────────
  Widget _buildStep1() {
    return Column(
      children: [
        AppCard(child: RoutePoints(origin: _originController.text, destination: _destController.text)),
        const SizedBox(height: AppSpacing.md),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _vehicleType,
          decoration: _inputDecoration(
            'Tamaño del vehículo',
            Icons.local_shipping_outlined,
          ),
          dropdownColor: AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          items: const [
            DropdownMenuItem(
              value: 'SMALL',
              child: Text('Pequeño · 1 habitación'),
            ),
            DropdownMenuItem(
              value: 'MEDIUM',
              child: Text('Mediano · 2-3 habit.'),
            ),
            DropdownMenuItem(
              value: 'LARGE',
              child: Text('Grande · 4+ habit.'),
            ),
          ],
          onChanged: (v) => setState(() => _vehicleType = v!),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          isExpanded: true,
          initialValue: _helpersCount,
          decoration: _inputDecoration(
            'Ayudantes de carga',
            Icons.people_outline,
          ),
          dropdownColor: AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          items: [
            const DropdownMenuItem(
              value: 0,
              child: Text('Solo conductor'),
            ),
            DropdownMenuItem(
              value: 1,
              child: Text('1 (+ ${formatCop(_helperFares[_vehicleType])})'),
            ),
            DropdownMenuItem(
              value: 2,
              child: Text('2 (+ ${formatCop(_helperFares[_vehicleType]! * 2)})'),
            ),
          ],
          onChanged: (v) => setState(() => _helpersCount = v!),
        ),
      ],
    );
  }

  // ── STEP 2: Inventario ─────────────────────────────────────
  Widget _buildStep2() {
    return AppCard(
      child: Column(
        children: [
          _buildCounterRow(
            'Habitaciones',
            _rooms,
            (val) => setState(() => _rooms = val),
            Icons.bed_outlined,
          ),
          const Divider(height: 32),
          _buildCounterRow(
            'Cajas',
            _boxes,
            (val) => setState(() => _boxes = val),
            Icons.inventory_2_outlined,
          ),
          const Divider(height: 32),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '¿Tiene objetos muy frágiles?',
            ),
            subtitle: const Text('Cristalería, pantallas grandes, arte.'),
            value: _hasFragile,
            onChanged: (v) => setState(() => _hasFragile = v),
            secondary: const Icon(
              Icons.wine_bar_outlined,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  // ── STEP 3: Resumen y Cotización (datos reales del backend) ─
  Widget _buildStep3() {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.all(40.0),
        child: Center(
          child: Column(
            children: [
              CircularProgressIndicator(color: AppColors.primary),
              SizedBox(height: 16),
              Text('Calculando la tarifa…'),
            ],
          ),
        ),
      );
    }

    if (_quoteResult == null) return const SizedBox.shrink();

    final q = _quoteResult!;
    final estimatedPrice = q['estimatedPrice'] ?? 0;
    final distanceInKm = (q['distanceInKm'] as num?)?.toStringAsFixed(1) ?? '0';
    final estimatedMinutes = q['estimatedMinutes'] ?? 0;
    final baseFare = q['baseFare'] ?? 0;
    final peakHourSurcharge = q['peakHourSurcharge'] ?? 0;
    final helpersCount = q['helpersCount'] ?? 0;
    final helperFare = q['helperFare'] ?? 0;

    final text = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Total estimado', style: text.bodyMedium),
          Text('${formatCop(estimatedPrice as num)} COP', style: text.displaySmall),
          const SizedBox(height: AppSpacing.md),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          _summaryRow(Icons.route_outlined, 'Distancia', '$distanceInKm km'),
          _summaryRow(Icons.schedule_outlined, 'Tiempo estimado', '$estimatedMinutes min'),
          _summaryRow(Icons.paid_outlined, 'Tarifa base', formatCop(baseFare as num)),
          _summaryRow(
            Icons.group_outlined,
            'Ayudantes',
            helpersCount == 0 ? 'Ninguno' : '$helpersCount × ${formatCop(helperFare as num)}',
          ),
          if (peakHourSurcharge > 0)
            _summaryRow(Icons.trending_up_outlined, 'Hora pico', '+ ${formatCop(peakHourSurcharge as num)}'),
          _summaryRow(
            Icons.inventory_2_outlined,
            'Inventario',
            '$_rooms ${_rooms == 1 ? 'habitación' : 'habitaciones'}, $_boxes ${_boxes == 1 ? 'caja' : 'cajas'}',
          ),
        ],
      ),
    );
  }

  // ── Widgets auxiliares ─────────────────────────────────────

  Widget _summaryRow(IconData icon, String label, String value) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: AppColors.textTertiary, size: 20),
          const SizedBox(width: 12),
          Text(label, style: text.bodyMedium),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(value, textAlign: TextAlign.end, style: text.titleSmall)),
        ],
      ),
    );
  }

  Widget _buildCounterRow(
    String label,
    int value,
    Function(int) onChanged,
    IconData icon,
  ) {
    return Row(
      children: [
        Icon(icon, color: AppColors.primary),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: Text(label, style: Theme.of(context).textTheme.titleSmall)),
        IconButton(
          icon: const Icon(Icons.remove_circle_outline),
          tooltip: 'Quitar: $label',
          onPressed: value > 0 ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: 32,
          child: Text('$value', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
        ),
        IconButton(
          icon: const Icon(Icons.add_circle_outline, color: AppColors.primary),
          tooltip: 'Agregar: $label',
          onPressed: () => onChanged(value + 1),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) =>
      InputDecoration(labelText: label, prefixIcon: Icon(icon, color: AppColors.primary));
}

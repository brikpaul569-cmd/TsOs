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
import '../../../../core/widgets/sketches.dart';
import '../../../../core/widgets/step_progress.dart';
import '../../../../core/utils/vehicle_label.dart';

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
  bool _isQuoting = false;
  int _quoteRequests = 0;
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
    _quoteService();
  }

  bool get _hasRoute => _originCoords != null && _destCoords != null;

  @override
  void dispose() {
    _originController.dispose();
    _destController.dispose();
    super.dispose();
  }

  /// Asks the backend for the price of the current choices. Returns whether it is up to date.
  Future<bool> _quoteService() async {
    if (!_hasRoute) return false;
    final request = ++_quoteRequests;
    setState(() {
      // The old price no longer matches the choices.
      _quoteResult = null;
      _createdServiceId = null;
      _isQuoting = true;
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
      // A newer request owns the result.
      if (!mounted || request != _quoteRequests) return false;
      setState(() {
        _isQuoting = false;
        _quoteResult = response.data as Map<String, dynamic>;
      });
      return true;
    } catch (e) {
      if (!mounted || request != _quoteRequests) return false;
      setState(() {
        _isQuoting = false;
        _errorMessage = 'Error al cotizar: ${apiErrorMessage(e)}';
      });
      return false;
    }
  }

  Future<void> _next() async {
    switch (_currentStep) {
      case 0 when !_hasRoute:
        setState(() => _errorMessage =
            'Vuelve al mapa y elige la recogida y la entrega de la lista de sugerencias.');
      case 0:
        setState(() => _currentStep = 1);
      case 1:
        // Asked again: the rate depends on the time of day.
        if (await _quoteService() && mounted && _currentStep == 1) setState(() => _currentStep = 2);
      default:
        await _confirmService();
    }
  }

  void _back() {
    if (_isLoading) return;
    if (_currentStep > 0) {
      setState(() => _currentStep--);
    } else {
      context.pop();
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
    const titles = ['Elige tu vehículo', '¿Qué vas a llevar?', 'Revisa y confirma'];
    return PopScope(
      canPop: _currentStep == 0 && !_isLoading,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(icon: const Icon(Icons.arrow_back), tooltip: 'Atrás', onPressed: _back),
          title: const Text('Solicitar trasteo'),
        ),
        bottomNavigationBar: _PriceBar(
          price: _quoteResult?['estimatedPrice'] as num?,
          isQuoting: _isQuoting,
          isSending: _isLoading,
          label: _currentStep == 2 ? 'Solicitar' : 'Continuar',
          onPressed: _next,
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
              child: StepProgress(current: _currentStep, total: 3),
            ),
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
              child: SingleChildScrollView(
                key: ValueKey(_currentStep),
                padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(titles[_currentStep], style: Theme.of(context).textTheme.headlineMedium),
                    const SizedBox(height: AppSpacing.md),
                    switch (_currentStep) { 0 => _buildStep1(), 1 => _buildStep2(), _ => _buildStep3() },
                  ],
                ).animate().fadeIn(duration: 200.ms),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── STEP 1: Ruta y Detalles ────────────────────────────────
  Widget _buildStep1() {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (type, rooms) in const [
          ('SMALL', '1 habitación'),
          ('MEDIUM', '2 a 3 habitaciones'),
          ('LARGE', '4 habitaciones o más'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _VehicleOption(
              type: type,
              description: rooms,
              selected: type == _vehicleType,
              onTap: () {
                if (type == _vehicleType) return;
                _vehicleType = type;
                _quoteService();
                setState(() {});
              },
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        Text('Ayudantes de carga', style: text.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 0, label: Text('Ninguno')),
            ButtonSegment(value: 1, label: Text('1')),
            ButtonSegment(value: 2, label: Text('2')),
          ],
          selected: {_helpersCount},
          onSelectionChanged: (value) {
            _helpersCount = value.first;
            _quoteService();
            setState(() {});
          },
        ),
        const SizedBox(height: AppSpacing.xs),
        Text('${formatCop(_helperFares[_vehicleType])} por ayudante', style: text.bodySmall),
        const SizedBox(height: AppSpacing.lg),
        AppCard(child: RoutePoints(origin: _originController.text, destination: _destController.text)),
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
    if (_quoteResult == null) return const SizedBox.shrink();

    final q = _quoteResult!;
    final distanceInKm = (q['distanceInKm'] as num?)?.toStringAsFixed(1) ?? '0';
    final estimatedMinutes = q['estimatedMinutes'] ?? 0;
    final baseFare = q['baseFare'] ?? 0;
    final peakHourSurcharge = q['peakHourSurcharge'] ?? 0;
    final helpersCount = q['helpersCount'] ?? 0;
    final helperFare = q['helperFare'] ?? 0;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RoutePoints(origin: _originController.text, destination: _destController.text),
          const SizedBox(height: AppSpacing.md),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          _summaryRow(Icons.local_shipping_outlined, 'Vehículo', vehicleLabel(_vehicleType)),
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

}

class _VehicleOption extends StatelessWidget {
  final String type;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  const _VehicleOption({
    required this.type,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.primarySoft : AppColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          side: BorderSide(color: selected ? AppColors.primary : Colors.transparent, width: 2),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 12),
            child: Row(
              children: [
                VehicleSketch(size: type),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(vehicleLabel(type), style: text.titleMedium),
                      Text(description, style: text.bodySmall),
                    ],
                  ),
                ),
                Icon(
                  selected ? Icons.check_circle : Icons.circle_outlined,
                  color: selected ? AppColors.primary : AppColors.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Keeps the price in sight during the whole request.
class _PriceBar extends StatelessWidget {
  final num? price;
  final bool isQuoting;
  final bool isSending;
  final String label;
  final VoidCallback onPressed;

  const _PriceBar({
    required this.price,
    required this.isQuoting,
    required this.isSending,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: AppColors.primary,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusXl)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.md, AppSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total estimado', style: text.bodySmall?.copyWith(color: AppColors.accent)),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        price != null
                            ? formatCop(price!)
                            : isQuoting
                                ? 'Calculando…'
                                : 'Sin precio',
                        style: text.headlineSmall?.copyWith(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              SizedBox(
                width: 150,
                child: AppButton.accent(
                  label: label,
                  isLoading: isSending,
                  onPressed: isQuoting ? null : onPressed,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

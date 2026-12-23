import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/enums/payment_method.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/utils/currency.dart';
import '../../../../core/utils/cargo_label.dart';
import '../../../../core/utils/schedule_label.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/route_points.dart';
import '../../../../core/widgets/step_progress.dart';
import '../../../../core/widgets/vehicle_option.dart';
import '../../../../core/utils/vehicle_label.dart';

/// Pantalla paso a paso para solicitar un trasteo.
///
/// Recibe opcionalmente las coordenadas y direcciones seleccionadas
/// en el mapa del Home para precargar el formulario.
///
/// Flujo:
///   1. Ruta y detalles (origen, destino, vehículo, ayudantes)
///   2. Inventario (habitaciones, cajas, objetos grandes, frágiles)
///   3. Acceso (piso y ascensor en cada punto, notas para el conductor)
///   4. Resumen y cotización → creación del servicio → búsqueda de conductor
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

  /// Null to move as soon as possible.
  DateTime? _scheduledAt;
  final TextEditingController _originController = TextEditingController();
  final TextEditingController _destController = TextEditingController();

  // Coordenadas recibidas del mapa
  LatLng? _originCoords;
  LatLng? _destCoords;

  // Inventario
  int _rooms = 1;
  int _boxes = 5;
  bool _hasFragile = false;
  final Map<String, int> _largeItems = {};

  // Acceso: el piso 1 está a nivel de calle
  int _originFloor = 1;
  int _destFloor = 1;
  bool _originElevator = false;
  bool _destElevator = false;
  final TextEditingController _notesController = TextEditingController();

  // Estado de red
  bool _isLoading = false;
  bool _isQuoting = false;
  int _quoteRequests = 0;
  Timer? _quoteDelay;
  String? _errorMessage;
  Map<String, dynamic>? _quoteResult;

  /// Set once the service exists, so retrying a failed search does not create it twice.
  String? _createdServiceId;

  /// Same fares as the backend, only to label the options; the quote is authoritative.
  static const _helperFares = {'SMALL': 35000, 'MEDIUM': 45000, 'LARGE': 55000};

  static const _lastPaymentKey = 'last_payment_method';
  PaymentMethod _payment = PaymentMethod.cash;

  static const _largeItemTypes = [
    'Nevera', 'Lavadora', 'Estufa', 'Cama', 'Sofá', 'Comedor', 'Armario', 'Escritorio', 'Televisor', 'Piano', //
  ];
  /// Limits enforced by the backend.
  static const _minNotice = Duration(hours: 2);
  static const _maxDaysAhead = 59;

  static const _maxFloor = 60;
  static const _maxOfOneItem = 50;

  /// Sent with the quote and stored with the service, so both have the same price.
  Map<String, dynamic> get _access => {
        'floorOrigin': _originFloor,
        'floorDestination': _destFloor,
        'elevatorOrigin': _originFloor > 1 && _originElevator,
        'elevatorDestination': _destFloor > 1 && _destElevator,
      };

  List<Map<String, dynamic>> get _largeItemList => [
        for (final MapEntry(key: type, value: quantity) in _largeItems.entries) {'type': type, 'quantity': quantity},
      ];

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
    _loadLastPayment();
  }

  Future<void> _loadLastPayment() async {
    // Only a convenience: without it, cash is preselected.
    final last = await sl<FlutterSecureStorage>().read(key: _lastPaymentKey).catchError((Object _) => null);
    if (mounted && last != null) setState(() => _payment = PaymentMethod.fromString(last));
  }

  void _choosePayment(PaymentMethod method) {
    setState(() => _payment = method);
    sl<FlutterSecureStorage>().write(key: _lastPaymentKey, value: method.value).ignore();
  }

  bool get _hasRoute => _originCoords != null && _destCoords != null;

  @override
  void dispose() {
    _quoteDelay?.cancel();
    _originController.dispose();
    _destController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  /// Applies a choice that changes the price and asks for the new one once the user settles.
  void _changeChoice(VoidCallback change) {
    _quoteDelay?.cancel();
    setState(() {
      change();
      if (!_hasRoute) return;
      // Drops the answer still on its way, which is for the previous choice.
      _quoteRequests++;
      _quoteResult = null;
      _createdServiceId = null;
      _isQuoting = true;
      _errorMessage = null;
    });
    if (_hasRoute) _quoteDelay = Timer(const Duration(milliseconds: 400), _quoteService);
  }

  /// Asks the backend for the price of the current choices. Returns whether it is up to date.
  Future<bool> _quoteService() async {
    if (!_hasRoute) return false;
    _quoteDelay?.cancel();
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
        if (_scheduledAt != null) 'scheduledAt': _scheduledAt!.toUtc().toIso8601String(),
        ..._access,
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
        setState(() => _currentStep = 2);
      case 2:
        // Asked again: the rate depends on the time of day.
        if (await _quoteService() && mounted && _currentStep == 2) setState(() => _currentStep = 3);
      default:
        await _confirmService();
    }
  }

  Future<void> _pickSchedule() async {
    final earliest = DateTime.now().add(_minNotice);
    final current = _scheduledAt;
    final date = await showDatePicker(
      context: context,
      initialDate: current != null && current.isAfter(earliest) ? current : earliest.add(const Duration(days: 1)),
      firstDate: earliest,
      lastDate: DateTime.now().add(const Duration(days: _maxDaysAhead)),
      helpText: 'Fecha del trasteo',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: current != null ? TimeOfDay.fromDateTime(current) : const TimeOfDay(hour: 8, minute: 0),
      helpText: 'Hora de recogida',
    );
    if (time == null || !mounted) return;
    final chosen = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (chosen.isBefore(DateTime.now().add(_minNotice))) {
      setState(() => _errorMessage = 'Elige una hora con al menos 2 horas de anticipación.');
      return;
    }
    _changeChoice(() => _scheduledAt = chosen);
  }

  void _back() {
    if (_isLoading) return;
    if (_currentStep > 0) {
      setState(() => _currentStep--);
    } else {
      context.pop();
    }
  }

  // ── Paso 4b: Crear servicio + iniciar búsqueda de conductor ─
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
        'paymentMethod': _payment.value,
        'inventory': {
          'rooms': _rooms,
          'largeItems': _largeItemList,
          'boxesEstimated': _boxes,
          'hasFragileItems': _hasFragile,
          'hasStairsOrigin': _originFloor > 1 && !_originElevator,
          'hasStairsDestination': _destFloor > 1 && !_destElevator,
          ..._access,
        },
        if (_notesController.text.trim().isNotEmpty) 'notes': _notesController.text.trim(),
        if (_scheduledAt != null) 'scheduledAt': _scheduledAt!.toUtc().toIso8601String(),
      })).data['_id'] as String;
      final serviceId = _createdServiceId!;

      // 2) POST /services/:id/start-driver-search → búsqueda automática.
      //    Un trasteo programado espera a que un conductor lo reserve.
      final scheduled = _scheduledAt != null;
      if (!scheduled) await _apiClient.dio.post('/services/$serviceId/start-driver-search');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(scheduled ? 'Tu trasteo quedó programado' : 'Buscando el mejor conductor para ti...'),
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
    const titles = ['Elige tu vehículo', '¿Qué vas a llevar?', '¿Cómo es el acceso?', 'Revisa y confirma'];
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
          label: _currentStep < 3 ? 'Continuar' : _scheduledAt == null ? 'Solicitar' : 'Programar',
          onPressed: _next,
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
              child: StepProgress(current: _currentStep, total: 4),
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
                    switch (_currentStep) { 0 => _buildStep1(), 1 => _buildStep2(), 2 => _buildAccessStep(), _ => _buildSummaryStep() },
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
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Ahora')),
            ButtonSegment(value: true, label: Text('Otro día')),
          ],
          selected: {_scheduledAt != null},
          onSelectionChanged: (value) => value.first ? _pickSchedule() : _changeChoice(() => _scheduledAt = null),
        ),
        if (_scheduledAt != null) ...[
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.event_outlined, color: AppColors.primary),
              title: Text(scheduleLabel(_scheduledAt!), style: text.titleMedium),
              subtitle: const Text('Un conductor podrá reservarlo antes'),
              trailing: const Icon(Icons.edit_outlined, semanticLabel: 'Cambiar fecha'),
              onTap: _pickSchedule,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        for (final (type, rooms) in const [
          ('SMALL', '1 habitación'),
          ('MEDIUM', '2 a 3 habitaciones'),
          ('LARGE', '4 habitaciones o más'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: VehicleOption(
              type: type,
              description: rooms,
              selected: type == _vehicleType,
              onTap: () {
                if (type == _vehicleType) return;
                _changeChoice(() => _vehicleType = type);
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
          onSelectionChanged: (value) => _changeChoice(() => _helpersCount = value.first),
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
    final text = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
          Text('Objetos grandes', style: text.titleSmall),
          Text('Toca para agregar; toca otra vez si llevas más de uno.', style: text.bodySmall),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [for (final type in _largeItemTypes) _largeItemChip(type)],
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

  Widget _largeItemChip(String type) {
    final quantity = _largeItems[type] ?? 0;
    return InputChip(
      label: Text(quantity == 0 ? type : '$type × $quantity'),
      selected: quantity > 0,
      showCheckmark: false,
      selectedColor: AppColors.accent,
      onPressed: () => setState(() => _largeItems[type] = (quantity + 1).clamp(1, _maxOfOneItem)),
      deleteButtonTooltipMessage: 'Quitar: $type',
      onDeleted: quantity == 0
          ? null
          : () => setState(() => quantity == 1 ? _largeItems.remove(type) : _largeItems[type] = quantity - 1),
    );
  }

  // ── STEP 3: Acceso ─────────────────────────────────────────
  Widget _buildAccessStep() {
    final text = Theme.of(context).textTheme;
    final farePerFloor = _quoteResult?['stairsFarePerFloor'] as num?;
    final climbs = (_originFloor > 1 && !_originElevator) || (_destFloor > 1 && !_destElevator);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _accessCard(
          label: 'Piso de recogida',
          address: _originController.text,
          floor: _originFloor,
          elevator: _originElevator,
          onFloor: (floor) => _originFloor = floor,
          onElevator: (value) => _originElevator = value,
        ),
        const SizedBox(height: AppSpacing.md),
        _accessCard(
          label: 'Piso de entrega',
          address: _destController.text,
          floor: _destFloor,
          elevator: _destElevator,
          onFloor: (floor) => _destFloor = floor,
          onElevator: (value) => _destElevator = value,
        ),
        if (climbs) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            _helpersCount == 0
                ? 'No pediste ayudantes: subir y bajar las cosas corre por tu cuenta.'
                : 'Sin ascensor se suma un valor por piso y ayudante'
                    '${farePerFloor == null ? '' : ': ${formatCop(farePerFloor)}'}.',
            style: text.bodySmall,
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        TextField(
          controller: _notesController,
          maxLength: 300,
          minLines: 2,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Notas para el conductor (opcional)',
            hintText: 'Entrada, parqueadero, otros objetos…',
          ),
        ),
      ],
    );
  }

  Widget _accessCard({
    required String label,
    required String address,
    required int floor,
    required bool elevator,
    required ValueChanged<int> onFloor,
    required ValueChanged<bool> onElevator,
  }) {
    final text = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCounterRow(
            label,
            floor,
            (value) => _changeChoice(() => onFloor(value)),
            Icons.stairs_outlined,
            min: 1,
            max: _maxFloor,
            verbs: ('Bajar', 'Subir'),
          ),
          if (address.isNotEmpty)
            Text(address, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall),
          if (floor > 1)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tiene ascensor'),
              value: elevator,
              onChanged: (value) => _changeChoice(() => onElevator(value)),
            ),
        ],
      ),
    );
  }

  // ── STEP 4: Resumen y Cotización (datos reales del backend) ─
  Widget _buildSummaryStep() {
    if (_quoteResult == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_paymentCard(), const SizedBox(height: AppSpacing.md), _summaryCard()],
    );
  }

  Widget _summaryCard() {
    final q = _quoteResult!;
    final distanceInKm = (q['distanceInKm'] as num?)?.toStringAsFixed(1) ?? '0';
    final estimatedMinutes = q['estimatedMinutes'] ?? 0;
    final total = q['estimatedPrice'] as num? ?? 0;
    final peak = q['peakHourSurcharge'] as num? ?? 0;
    final helpersCount = q['helpersCount'] as num? ?? 0;
    final helperFare = q['helperFare'] as num? ?? 0;
    final helpers = helpersCount * helperFare;
    final stairsFloors = q['stairsFloors'] as num? ?? 0;
    final stairsSurcharge = q['stairsSurcharge'] as num? ?? 0;
    final largeItems = largeItemLabels(_largeItemList);
    final extras = [if (stairsSurcharge > 0) 'escaleras', if (peak > 0) 'hora pico'];

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RoutePoints(origin: _originController.text, destination: _destController.text),
          const SizedBox(height: AppSpacing.md),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          if (_scheduledAt != null) _summaryRow(Icons.event_outlined, 'Fecha', scheduleLabel(_scheduledAt!)),
          _summaryRow(
            Icons.local_shipping_outlined,
            'Vehículo',
            [
              vehicleLabel(_vehicleType),
              if (helpersCount > 0) '$helpersCount ${helpersCount == 1 ? 'ayudante' : 'ayudantes'}',
            ].join(' · '),
          ),
          _summaryRow(Icons.route_outlined, 'Recorrido', '$distanceInKm km · $estimatedMinutes min'),
          _summaryRow(
            Icons.inventory_2_outlined,
            'Inventario',
            '$_rooms ${_rooms == 1 ? 'habitación' : 'habitaciones'}, $_boxes ${_boxes == 1 ? 'caja' : 'cajas'}',
          ),
          if (largeItems.isNotEmpty) _summaryRow(Icons.chair_outlined, 'Grandes', largeItems.join(', ')),
          const SizedBox(height: AppSpacing.sm),
          const Divider(),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            shape: const Border(),
            title: Text('Detalle del precio', style: Theme.of(context).textTheme.titleSmall),
            // An extra charge is said even while the detail is closed.
            subtitle: extras.isEmpty ? null : Text('Incluye ${extras.join(' y ')}'),
            children: [
              _summaryRow(Icons.paid_outlined, 'Transporte', formatCop(total - helpers - stairsSurcharge - peak)),
              if (helpers > 0)
                _summaryRow(Icons.group_outlined, 'Ayudantes', '$helpersCount × ${formatCop(helperFare)}'),
              if (stairsSurcharge > 0)
                _summaryRow(
                  Icons.stairs_outlined,
                  'Escaleras',
                  '$stairsFloors ${stairsFloors == 1 ? 'piso' : 'pisos'}: ${formatCop(stairsSurcharge)}',
                ),
              if (peak > 0) _summaryRow(Icons.trending_up_outlined, 'Hora pico', formatCop(peak)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _paymentCard() {
    final text = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('¿Cómo vas a pagar?', style: text.titleMedium),
          Text('Le pagas directamente al conductor al terminar.', style: text.bodySmall),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final method in PaymentMethod.values)
                ChoiceChip(
                  label: Text(method.label),
                  selected: method == _payment,
                  showCheckmark: false,
                  selectedColor: AppColors.accent,
                  onSelected: (_) => _choosePayment(method),
                ),
            ],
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
    IconData icon, {
    int min = 0,
    int? max,
    (String, String) verbs = ('Quitar', 'Agregar'),
  }) {
    return Row(
      children: [
        Icon(icon, color: AppColors.primary),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: Text(label, style: Theme.of(context).textTheme.titleSmall)),
        IconButton(
          icon: const Icon(Icons.remove_circle_outline),
          tooltip: '${verbs.$1}: $label',
          onPressed: value > min ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: 32,
          child: Text('$value', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
        ),
        IconButton(
          icon: const Icon(Icons.add_circle_outline, color: AppColors.primary),
          tooltip: '${verbs.$2}: $label',
          onPressed: max == null || value < max ? () => onChanged(value + 1) : null,
        ),
      ],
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

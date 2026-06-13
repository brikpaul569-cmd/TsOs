import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/network/api_client.dart';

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

      setState(() {
        _isLoading = false;
        _quoteResult = response.data as Map<String, dynamic>;
        _currentStep = 2;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error al cotizar: ${_extractErrorMessage(e)}';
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
      // 1) POST /services → crea el documento en MongoDB
      final createResponse = await _apiClient.dio.post('/services', data: {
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
        'totalPrice': _quoteResult!['estimatedPrice'],
        'helpersCount': _helpersCount,
        'inventory': {
          'rooms': _rooms,
          'largeItems': [],
          'boxesEstimated': _boxes,
          'hasFragileItems': _hasFragile,
          'hasStairsOrigin': false,
          'hasStairsDestination': false,
        },
      });

      final serviceId = createResponse.data['_id'] as String;

      // 2) POST /services/:id/start-driver-search → búsqueda automática
      await _apiClient.dio.post('/services/$serviceId/start-driver-search');

      setState(() => _isLoading = false);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Buscando el mejor conductor para ti...',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
        context.pushReplacement('/tracking/$serviceId');
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error al crear servicio: ${_extractErrorMessage(e)}';
      });
    }
  }

  /// Extrae un mensaje legible de cualquier excepción Dio o genérica.
  String _extractErrorMessage(dynamic e) {
    if (e is Exception) {
      try {
        // ignore: avoid_dynamic_calls
        final dioErr = (e as dynamic);
        if (dioErr.response != null && dioErr.response.data != null) {
          final data = dioErr.response.data;
          if (data is Map && data.containsKey('message')) {
            final msg = data['message'];
            return msg is List ? msg.join(', ') : msg.toString();
          }
        }
      } catch (_) {}
    }
    return e.toString();
  }

  // ══════════════════════════════════════════════════════════════
  //  UI
  // ══════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
        title: const Text(
          'Solicitar Trasteo',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 22,
          ),
        ),
        centerTitle: true,
      ),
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
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: Colors.red.shade700),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: TextStyle(
                          color: Colors.red.shade800,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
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
                    child: Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed:
                                _isLoading ? null : details.onStepContinue,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              disabledBackgroundColor:
                                  AppColors.primary.withOpacity(0.5),
                              padding:
                                  const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 4,
                            ),
                            child: _isLoading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    _currentStep == 2
                                        ? 'CONFIRMAR Y SOLICITAR'
                                        : 'CONTINUAR',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: Colors.white,
                                    ),
                                  ),
                          ),
                        ),
                        if (_currentStep > 0) ...[
                          const SizedBox(width: 16),
                          TextButton(
                            onPressed: _isLoading
                                ? null
                                : details.onStepCancel,
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                vertical: 16,
                                horizontal: 24,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'ATRÁS',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
                onStepContinue: () {
                  if (_currentStep == 0) {
                    setState(() => _currentStep = 1);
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
                    title: const Text(
                      'Ruta y Detalles',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    subtitle: const Text('¿De dónde a dónde vamos?'),
                    isActive: _currentStep >= 0,
                    state: _currentStep > 0
                        ? StepState.complete
                        : StepState.indexed,
                    content:
                        _buildStep1().animate().fadeIn().slideY(begin: 0.1),
                  ),
                  Step(
                    title: const Text(
                      'Inventario',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    subtitle: const Text('¿Qué vamos a llevar?'),
                    isActive: _currentStep >= 1,
                    state: _currentStep > 1
                        ? StepState.complete
                        : StepState.indexed,
                    content:
                        _buildStep2().animate().fadeIn().slideY(begin: 0.1),
                  ),
                  Step(
                    title: const Text(
                      'Resumen y Cotización',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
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
        const SizedBox(height: 16),
        _buildTextField(
          _originController,
          'Dirección de Origen',
          Icons.location_on_outlined,
          readOnly: widget.originAddress != null,
        ),
        const SizedBox(height: 16),
        _buildTextField(
          _destController,
          'Dirección de Destino',
          Icons.flag_outlined,
          readOnly: widget.destinationAddress != null,
        ),
        const SizedBox(height: 24),
        DropdownButtonFormField<String>(
          value: _vehicleType,
          decoration: _inputDecoration(
            'Tipo de Vehículo',
            Icons.local_shipping_outlined,
          ),
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(12),
          items: const [
            DropdownMenuItem(
              value: 'SMALL',
              child: Text('Pequeño (Camioneta) - 1 Habit.'),
            ),
            DropdownMenuItem(
              value: 'MEDIUM',
              child: Text('Mediano (Furgón) - 2 a 3 Habit.'),
            ),
            DropdownMenuItem(
              value: 'LARGE',
              child: Text('Grande (Camión) - +4 Habit.'),
            ),
          ],
          onChanged: (v) => setState(() => _vehicleType = v!),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          value: _helpersCount,
          decoration: _inputDecoration(
            'Ayudantes de Carga',
            Icons.people_outline,
          ),
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(12),
          items: const [
            DropdownMenuItem(
              value: 0,
              child: Text('Ninguno (Solo conductor)'),
            ),
            DropdownMenuItem(
              value: 1,
              child: Text('1 Ayudante (+ \$45.000)'),
            ),
            DropdownMenuItem(
              value: 2,
              child: Text('2 Ayudantes (+ \$90.000)'),
            ),
          ],
          onChanged: (v) => setState(() => _helpersCount = v!),
        ),
      ],
    );
  }

  // ── STEP 2: Inventario ─────────────────────────────────────
  Widget _buildStep2() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _buildCounterRow(
            'Habitaciones a mudar',
            _rooms,
            (val) => setState(() => _rooms = val),
            Icons.bed_outlined,
          ),
          const Divider(height: 32),
          _buildCounterRow(
            'Cajas Estimadas',
            _boxes,
            (val) => setState(() => _boxes = val),
            Icons.inventory_2_outlined,
          ),
          const Divider(height: 32),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '¿Tiene objetos muy frágiles?',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: const Text('Cristalería, pantallas grandes, arte.'),
            value: _hasFragile,
            activeColor: AppColors.primary,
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
              Text(
                'Calculando la mejor tarifa...',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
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

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.primary.withOpacity(0.8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withOpacity(0.3),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Text(
            'Total Estimado',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '\$$estimatedPrice COP',
            style: const TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: -1,
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                _summaryRow(
                  Icons.route_outlined,
                  'Distancia',
                  '$distanceInKm km',
                ),
                const SizedBox(height: 12),
                _summaryRow(
                  Icons.schedule_outlined,
                  'Tiempo Estimado',
                  '$estimatedMinutes min',
                ),
                const SizedBox(height: 12),
                _summaryRow(
                  Icons.paid_outlined,
                  'Tarifa Base',
                  '\$$baseFare',
                ),
                const SizedBox(height: 12),
                _summaryRow(
                  Icons.group_outlined,
                  'Ayudantes',
                  '$helpersCount (× \$$helperFare)',
                ),
                if (peakHourSurcharge > 0) ...[
                  const SizedBox(height: 12),
                  _summaryRow(
                    Icons.trending_up_outlined,
                    'Hora Pico',
                    '+ \$$peakHourSurcharge',
                  ),
                ],
                const SizedBox(height: 12),
                _summaryRow(
                  Icons.inventory_2_outlined,
                  'Inventario',
                  '$_rooms Hab, $_boxes Cajas',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Widgets auxiliares ─────────────────────────────────────

  Widget _summaryRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, color: Colors.white70, size: 20),
        const SizedBox(width: 12),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 15),
        ),
        const Spacer(),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ],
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
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(30),
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.remove, color: AppColors.textSecondary),
                onPressed: value > 0 ? () => onChanged(value - 1) : null,
              ),
              SizedBox(
                width: 30,
                child: Text(
                  '$value',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add, color: AppColors.primary),
                onPressed: () => onChanged(value + 1),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label,
    IconData icon, {
    bool readOnly = false,
  }) {
    return TextField(
      controller: controller,
      readOnly: readOnly,
      decoration: _inputDecoration(label, icon).copyWith(
        suffixIcon: readOnly
            ? const Icon(Icons.lock_outline, size: 18, color: AppColors.textSecondary)
            : null,
      ),
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: AppColors.primary),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 2),
      ),
    );
  }
}

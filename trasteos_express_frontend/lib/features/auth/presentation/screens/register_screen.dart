import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/step_progress.dart';
import '../../../../core/widgets/vehicle_option.dart';
import '../cubit/auth_cubit.dart';

const _vehicleTypes = ['CAMIONETA', 'FURGON', 'CAMION'];

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  // Controladores comunes
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  // Controladores de conductor
  final _plateCtrl = TextEditingController();
  final _brandCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  final _capacityCtrl = TextEditingController(text: '1000');

  bool _isDriver = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  String _vehicleType = 'CAMIONETA';
  final String _vehicleColor = '#FFFFFF';

  /// Drivers fill in their vehicle on a second step.
  bool _onVehicleStep = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _plateCtrl.dispose();
    _brandCtrl.dispose();
    _modelCtrl.dispose();
    _capacityCtrl.dispose();
    super.dispose();
  }

  void _submit(BuildContext context) {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_isDriver && !_onVehicleStep) {
      setState(() => _onVehicleStep = true);
      return;
    }
    final cubit = context.read<AuthCubit>();

    if (_isDriver) {
      cubit.registerDriver(
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
        phone: _phoneCtrl.text.trim(),
        vehiclePlate: _plateCtrl.text.trim(),
        vehicleBrand: _brandCtrl.text.trim(),
        vehicleModel: _modelCtrl.text.trim(),
        vehicleType: _vehicleType,
        vehicleColor: _vehicleColor,
        cargoCapacity: double.tryParse(_capacityCtrl.text) ?? 1000,
      );
    } else {
      cubit.registerUser(
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
        phone: _phoneCtrl.text.trim(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => sl<AuthCubit>(),
      child: BlocConsumer<AuthCubit, AuthState>(
        listener: (context, state) {
          if (state is Authenticated) {
            context.go('/home');
          } else if (state is AuthError) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.message),
                backgroundColor: AppColors.error,
              ),
            );
          }
        },
        builder: (context, state) {
          final isLoading = state is AuthLoading;

          return PopScope(
            canPop: !_onVehicleStep,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && !isLoading) setState(() => _onVehicleStep = false);
            },
            child: Scaffold(
              appBar: AppBar(
                leading: _onVehicleStep
                    ? IconButton(
                        icon: const Icon(Icons.arrow_back),
                        tooltip: 'Atrás',
                        onPressed: isLoading ? null : () => setState(() => _onVehicleStep = false),
                      )
                    : null,
                title: const Text('Crear cuenta'),
              ),
              body: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  key: ValueKey(_onVehicleStep),
                  padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_isDriver) ...[
                        StepProgress(current: _onVehicleStep ? 1 : 0, total: 2),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      Text(
                        _onVehicleStep ? 'Tu vehículo' : 'Tus datos',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (_onVehicleStep)
                        _DriverFields(
                          plateCtrl: _plateCtrl,
                          brandCtrl: _brandCtrl,
                          modelCtrl: _modelCtrl,
                          capacityCtrl: _capacityCtrl,
                          vehicleType: _vehicleType,
                          onTypeChanged: (t) => setState(() => _vehicleType = t),
                        )
                      else ...[
                        SegmentedButton<bool>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: false, icon: Icon(Icons.person_outline), label: Text('Cliente')),
                            ButtonSegment(
                              value: true,
                              icon: Icon(Icons.local_shipping_outlined),
                              label: Text('Conductor'),
                            ),
                          ],
                          selected: {_isDriver},
                          onSelectionChanged: (value) => setState(() => _isDriver = value.first),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        _Field(
                          controller: _nameCtrl,
                          hint: 'Nombre completo',
                          icon: Icons.badge_outlined,
                          validator: (v) =>
                              (v?.trim().isEmpty ?? true) ? 'Ingresa tu nombre' : null,
                        ),
                        const SizedBox(height: AppSpacing.sm),

                        _Field(
                          controller: _emailCtrl,
                          hint: 'Correo electrónico',
                          icon: Icons.email_outlined,
                          keyboardType: TextInputType.emailAddress,
                          validator: (v) {
                            if (v?.trim().isEmpty ?? true) return 'Ingresa tu correo';
                            if (!RegExp(r'^[\w.-]+@[\w.-]+\.\w+$').hasMatch(v!.trim())) {
                              return 'Correo no válido';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: AppSpacing.sm),

                        _Field(
                          controller: _phoneCtrl,
                          hint: 'Teléfono (+573001234567)',
                          icon: Icons.phone_outlined,
                          keyboardType: TextInputType.phone,
                          validator: (v) {
                            if (v?.trim().isEmpty ?? true) return 'Ingresa tu teléfono';
                            if (!RegExp(r'^\+\d{10,15}$').hasMatch(v!.trim())) {
                              return 'Formato: +57XXXXXXXXXX';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: AppSpacing.sm),

                        _PasswordField(
                          controller: _passwordCtrl,
                          hint: 'Contraseña',
                          obscure: _obscurePassword,
                          onToggle: () => setState(
                              () => _obscurePassword = !_obscurePassword),
                          validator: (v) {
                            if (v == null || v.length < 8) {
                              return 'Mínimo 8 caracteres';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: AppSpacing.sm),

                        _PasswordField(
                          controller: _confirmCtrl,
                          hint: 'Confirmar contraseña',
                          obscure: _obscureConfirm,
                          onToggle: () => setState(
                              () => _obscureConfirm = !_obscureConfirm),
                          validator: (v) {
                            if (v != _passwordCtrl.text) {
                              return 'Las contraseñas no coinciden';
                            }
                            return null;
                          },
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      AppButton(
                        label: !_isDriver
                            ? 'Crear cuenta'
                            : _onVehicleStep
                                ? 'Registrarme como conductor'
                                : 'Continuar',
                        isLoading: isLoading,
                        onPressed: () => _submit(context),
                      ),
                      if (!_onVehicleStep) ...[
                        const SizedBox(height: AppSpacing.sm),
                        TextButton(
                          onPressed: () => context.go('/login'),
                          child: const Text('¿Ya tienes cuenta? Inicia sesión'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─── Widgets internos ─────────────────────────────────────────────────────────

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;

  const _Field({
    required this.controller,
    required this.hint,
    required this.icon,
    this.keyboardType,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: hint,
        prefixIcon: Icon(icon, size: 20),
      ),
      validator: validator,
    );
  }
}

class _PasswordField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool obscure;
  final VoidCallback onToggle;
  final String? Function(String?)? validator;

  const _PasswordField({
    required this.controller,
    required this.hint,
    required this.obscure,
    required this.onToggle,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      decoration: InputDecoration(
        labelText: hint,
        prefixIcon: const Icon(Icons.lock_outlined, size: 20),
        suffixIcon: IconButton(
          icon: Icon(
            obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            size: 20,
          ),
          tooltip: obscure ? 'Mostrar contraseña' : 'Ocultar contraseña',
          onPressed: onToggle,
        ),
      ),
      validator: validator,
    );
  }
}

class _DriverFields extends StatelessWidget {
  final TextEditingController plateCtrl;
  final TextEditingController brandCtrl;
  final TextEditingController modelCtrl;
  final TextEditingController capacityCtrl;
  final String vehicleType;
  final void Function(String) onTypeChanged;

  const _DriverFields({
    required this.plateCtrl,
    required this.brandCtrl,
    required this.modelCtrl,
    required this.capacityCtrl,
    required this.vehicleType,
    required this.onTypeChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final type in _vehicleTypes)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: VehicleOption(type: type, selected: type == vehicleType, onTap: () => onTypeChanged(type)),
          ),
        const SizedBox(height: AppSpacing.sm),

        _Field(
          controller: plateCtrl,
          hint: 'Placa (ABC123)',
          icon: Icons.confirmation_number_outlined,
          validator: (v) =>
              (v?.trim().isEmpty ?? true) ? 'Ingresa la placa' : null,
        ),
        const SizedBox(height: AppSpacing.sm),

        Row(children: [
          Expanded(
            child: _Field(
              controller: brandCtrl,
              hint: 'Marca',
              icon: Icons.directions_car_outlined,
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? 'Requerido' : null,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: _Field(
              controller: modelCtrl,
              hint: 'Modelo',
              icon: Icons.car_repair_outlined,
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? 'Requerido' : null,
            ),
          ),
        ]),
        const SizedBox(height: AppSpacing.sm),

        _Field(
          controller: capacityCtrl,
          hint: 'Capacidad de carga (kg)',
          icon: Icons.scale_outlined,
          keyboardType: TextInputType.number,
          validator: (v) {
            final n = double.tryParse(v ?? '');
            if (n == null || n <= 0) return 'Capacidad no válida';
            return null;
          },
        ),
      ],
    );
  }
}

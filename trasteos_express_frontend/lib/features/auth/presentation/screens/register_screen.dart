import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/widgets/app_button.dart';
import '../cubit/auth_cubit.dart';

// ─── Tipos de vehículo disponibles ───────────────────────────────────────────
const _vehicleTypes = [
  ('CAMIONETA', 'Camioneta', Icons.local_shipping_outlined),
  ('FURGON', 'Furgón', Icons.airport_shuttle_outlined),
  ('CAMION', 'Camión', Icons.fire_truck_outlined),
];

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen>
    with TickerProviderStateMixin {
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

  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this)
      ..addListener(() {
        setState(() => _isDriver = _tabController.index == 1);
      });
  }

  @override
  void dispose() {
    _tabController.dispose();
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

          return Scaffold(
            appBar: AppBar(title: const Text('Crear cuenta')),
            body: CustomScrollView(
              slivers: [
                // ── Cuerpo ───────────────────────────────────────────────────
                SliverToBoxAdapter(
                  child: Form(
                    key: _formKey,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg, vertical: AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // ── Selector de Rol ──────────────────────────────
                          _RoleTab(controller: _tabController),
                          const SizedBox(height: AppSpacing.lg),

                          // ── Campos base ──────────────────────────────────
                          const _SectionLabel(
                            icon: Icons.person_outline,
                            label: 'Información personal',
                          ),
                          const SizedBox(height: AppSpacing.sm),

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

                          // ── Campos de conductor (animados) ───────────────
                          AnimatedSize(
                            duration: 350.ms,
                            curve: Curves.easeInOutCubic,
                            child: _isDriver
                                ? _DriverFields(
                                    plateCtrl: _plateCtrl,
                                    brandCtrl: _brandCtrl,
                                    modelCtrl: _modelCtrl,
                                    capacityCtrl: _capacityCtrl,
                                    vehicleType: _vehicleType,
                                    onTypeChanged: (t) =>
                                        setState(() => _vehicleType = t),
                                  ).animate().fadeIn(duration: 300.ms)
                                : const SizedBox.shrink(),
                          ),

                          const SizedBox(height: AppSpacing.lg),

                          // ── Botón ──────────────────────────────────────
                          AppButton(
                            label: _isDriver ? 'Registrarme como conductor' : 'Crear cuenta',
                            isLoading: isLoading,
                            onPressed: () => _submit(context),
                          ),
                          const SizedBox(height: AppSpacing.sm),

                          // ── Link a login ───────────────────────────────
                          TextButton(
                            onPressed: () => context.go('/login'),
                            child: const Text('¿Ya tienes cuenta? Inicia sesión'),
                          ),
                          const SizedBox(height: AppSpacing.xxl),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ─── Widgets internos ─────────────────────────────────────────────────────────

class _RoleTab extends StatelessWidget {
  final TabController controller;
  const _RoleTab({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      padding: const EdgeInsets.all(4),
      child: TabBar(
        controller: controller,
        indicator: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: Colors.white,
        unselectedLabelColor: AppColors.textSecondary,
        labelStyle: Theme.of(context).textTheme.titleSmall,
        tabs: const [
          Tab(
            icon: Icon(Icons.person_outline, size: 20),
            text: 'Cliente',
            iconMargin: EdgeInsets.only(bottom: 2),
            height: 52,
          ),
          Tab(
            icon: Icon(Icons.local_shipping_outlined, size: 20),
            text: 'Conductor',
            iconMargin: EdgeInsets.only(bottom: 2),
            height: 52,
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final IconData icon;
  final String label;
  const _SectionLabel({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: AppSpacing.sm),
        Text(label, style: Theme.of(context).textTheme.titleMedium),
      ],
    );
  }
}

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
        const SizedBox(height: AppSpacing.lg),
        const _SectionLabel(
          icon: Icons.local_shipping_outlined,
          label: 'Información del vehículo',
        ),
        const SizedBox(height: AppSpacing.sm),

        // Tipo de vehículo
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: _vehicleTypes.map((v) {
            final selected = v.$1 == vehicleType;
            return GestureDetector(
              onTap: () => onTypeChanged(v.$1),
              child: AnimatedContainer(
                duration: 200.ms,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primarySoft
                      : AppColors.surface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  border: Border.all(
                    color: selected ? AppColors.primary : AppColors.border,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      v.$3,
                      size: 18,
                      color: selected ? AppColors.primary : AppColors.textTertiary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      v.$2,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: selected ? AppColors.primary : AppColors.textSecondary,
                          ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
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

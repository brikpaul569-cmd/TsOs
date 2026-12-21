import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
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
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
              ),
            );
          }
        },
        builder: (context, state) {
          final isLoading = state is AuthLoading;

          return Scaffold(
            backgroundColor: AppColors.background,
            body: CustomScrollView(
              slivers: [
                // ── Header ──────────────────────────────────────────────────
                SliverAppBar(
                  expandedHeight: 200,
                  pinned: true,
                  backgroundColor: AppColors.primary,
                  leading: IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new,
                        color: Colors.white),
                    onPressed: () => context.pop(),
                  ),
                  flexibleSpace: FlexibleSpaceBar(
                    background: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AppColors.primaryDark,
                            AppColors.primary,
                            AppColors.primaryLight,
                          ],
                        ),
                      ),
                      child: SafeArea(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(height: 24),
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.person_add_outlined,
                                color: Colors.white,
                                size: 32,
                              ),
                            )
                                .animate()
                                .scale(duration: 400.ms, curve: Curves.elasticOut),
                            const SizedBox(height: 12),
                            const Text(
                              'Crear cuenta',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                              ),
                            ).animate().fadeIn(delay: 200.ms),
                            const Text(
                              'Trasteos Express',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                                letterSpacing: 2,
                              ),
                            ).animate().fadeIn(delay: 300.ms),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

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
                          SizedBox(
                            height: 54,
                            child: ElevatedButton(
                              onPressed: isLoading ? null : () => _submit(context),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                      AppSpacing.radiusMd),
                                ),
                              ),
                              child: isLoading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2.5,
                                      ),
                                    )
                                  : Text(
                                      _isDriver
                                          ? 'REGISTRARME COMO CONDUCTOR'
                                          : 'CREAR CUENTA',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                            ),
                          ).animate().fadeIn(delay: 100.ms),

                          const SizedBox(height: AppSpacing.md),

                          // ── Link a login ───────────────────────────────
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text(
                                '¿Ya tienes cuenta? ',
                                style: TextStyle(color: AppColors.textSecondary),
                              ),
                              GestureDetector(
                                onTap: () => context.go('/login'),
                                child: const Text(
                                  'Inicia sesión',
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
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
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.4),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: Colors.white,
        unselectedLabelColor: AppColors.textTertiary,
        labelStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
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
        Icon(icon, size: 16, color: AppColors.primary),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: AppColors.textSecondary,
            letterSpacing: 0.3,
          ),
        ),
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
        hintText: hint,
        prefixIcon: Icon(icon, color: AppColors.textTertiary, size: 20),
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
        hintText: hint,
        prefixIcon:
            const Icon(Icons.lock_outlined, color: AppColors.textTertiary, size: 20),
        suffixIcon: IconButton(
          icon: Icon(
            obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            color: AppColors.textTertiary,
            size: 20,
          ),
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
          spacing: 8,
          children: _vehicleTypes.map((v) {
            final selected = v.$1 == vehicleType;
            return GestureDetector(
              onTap: () => onTypeChanged(v.$1),
              child: AnimatedContainer(
                duration: 200.ms,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.primary.withValues(alpha: 0.1)
                      : AppColors.surfaceVariant,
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
                      style: TextStyle(
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                        color: selected ? AppColors.primary : AppColors.textSecondary,
                        fontSize: 13,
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

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/app_constants.dart';
import '../../core/config/app_theme.dart';
import '../../core/di/injection_container.dart';
import '../../core/widgets/app_badge.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/sketches.dart';

/// Tells what the app does the first time it opens. Afterwards it leads straight to the login.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _storage = sl<FlutterSecureStorage>();
  bool _isFirstTime = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    var known = true;
    try {
      // Whoever updates the app while signed in already knows it.
      known = await _storage.read(key: AppConstants.welcomeSeenKey) != null ||
          await _storage.read(key: AppConstants.jwtStorageKey) != null;
    } catch (_) {
      // Unreadable storage must not keep anybody out.
    }
    if (!mounted) return;
    known ? context.go('/login') : setState(() => _isFirstTime = true);
  }

  void _leave({required bool toRegister}) {
    _storage.write(key: AppConstants.welcomeSeenKey, value: 'true').ignore();
    context.go('/login');
    if (toRegister) context.push('/register');
  }

  @override
  Widget build(BuildContext context) {
    if (!_isFirstTime) {
      return const Scaffold(body: Center(child: CircularProgressIndicator(color: AppColors.primary)));
    }
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Center(child: VehicleSketch(size: 'LARGE', width: 200)),
                        const SizedBox(height: AppSpacing.lg),
                        Text('Tu trasteo, sin complicaciones', style: text.headlineMedium),
                        const SizedBox(height: AppSpacing.lg),
                        for (final (icon, title, detail) in const [
                          (Icons.payments_outlined, 'Precio antes de pedir', 'Según el recorrido, el vehículo y los ayudantes.'),
                          (Icons.verified_user_outlined, 'Conductores aprobados', 'Revisamos sus documentos antes de aceptarlos.'),
                          (Icons.map_outlined, 'Síguelo en el mapa', 'Desde que sale hacia ti hasta que entrega.'),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(bottom: AppSpacing.md),
                            child: Row(
                              children: [
                                AppBadge.icon(icon),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(title, style: text.titleMedium),
                                      Text(detail, style: text.bodyMedium),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const Text('¿Tienes camioneta o camión? Regístrate como conductor y recibe viajes.'),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              AppButton(label: 'Crear cuenta', onPressed: () => _leave(toRegister: true)),
              const SizedBox(height: AppSpacing.sm),
              AppButton.secondary(label: 'Ya tengo cuenta', onPressed: () => _leave(toRegister: false)),
            ],
          ),
        ),
      ),
    );
  }
}

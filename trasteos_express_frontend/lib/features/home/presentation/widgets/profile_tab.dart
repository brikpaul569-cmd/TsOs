import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/utils/vehicle_label.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../auth/domain/entities/user_entity.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';
import 'delete_account_sheet.dart';
import 'edit_account_sheets.dart';

const _reportHelp = (
  '¿Cómo reporto un problema?',
  'Abre el trasteo en «Viajes» y toca «Reportar». Lo revisará el administrador.',
);

/// Answers must match what the backend allows.
const _clientHelp = [
  (
    '¿Cómo pago?',
    'Le pagas directamente a tu conductor al terminar, en efectivo, por Nequi o por Daviplata. '
        'La app no te cobra nada.',
  ),
  (
    '¿Puedo cancelar?',
    'Sí, sin costo, hasta que empiecen a cargar tus cosas. Después, háblalo con tu conductor.',
  ),
  (
    '¿Y si algo llega dañado?',
    'Antes de cargar y al entregar, tú y tu conductor pueden tomar fotos desde el trasteo. '
        'Si algo llegó mal, toma una foto en las 24 horas siguientes y toca «Reportar».',
  ),
  (
    '¿Y si mi conductor no puede ir?',
    'Buscamos otro sin que tengas que pedirlo de nuevo. Si falta tiempo para la fecha, '
        'otros conductores podrán reservarlo.',
  ),
  (
    '¿Por qué cambia el precio con los pisos?',
    'Si pides ayudantes y no hay ascensor, se suma un valor por cada piso y ayudante. '
        'Lo ves en el detalle del precio antes de solicitar.',
  ),
  _reportHelp,
];

const _driverHelp = [
  (
    '¿Por qué no recibo solicitudes?',
    'Revisa que estés disponible, con la app abierta y la ubicación encendida. '
        'Tu cuenta también debe estar aprobada.',
  ),
  (
    '¿Cómo me pagan?',
    'El cliente te paga directamente al terminar. Antes de aceptar ves el valor y si paga en efectivo, '
        'por Nequi o por Daviplata.',
  ),
  (
    '¿Qué hago si no puedo seguir con un viaje?',
    'Antes de cargar, toca «No puedo hacerlo» y elige el motivo. Casi siempre buscaremos otro conductor. '
        'Si dejas 3 viajes en 24 horas, no recibirás solicitudes hasta que pase ese tiempo.',
  ),
  (
    '¿Y si cambio de vehículo?',
    'Cámbialo aquí, en tu perfil. Tendrás que enviar los documentos del nuevo y esperar a que lo aprobemos.',
  ),
  _reportHelp,
  (
    '¿Cómo funcionan los trasteos programados?',
    'Los reservas con anticipación y puedes salir desde 3 horas antes. '
        'Si devuelves 3 viajes en 24 horas, no podrás reservar otro hasta que pase ese tiempo.',
  ),
];

class ProfileTab extends StatefulWidget {
  final UserEntity user;
  const ProfileTab({super.key, required this.user});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  @override
  void initState() {
    super.initState();
    // The rating and the approval change while the session stays open.
    context.read<AuthCubit>().refreshUser();
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final text = Theme.of(context).textTheme;
    final rating = user.rating ?? 0;
    final vehicle = [user.vehicle?.brand ?? user.vehicleBrand, user.vehicle?.model].nonNulls.join(' ');
    final plate = user.vehicle?.plate ?? user.vehiclePlate;
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Perfil', style: text.headlineMedium),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              color: AppColors.accent,
              child: Row(
                children: [
                  AppBadge.initial(user.name, size: 60, onAccent: true),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(user.name, style: text.titleLarge),
                        Text(
                          user.isAdmin ? 'Administrador' : user.isDriver ? 'Conductor' : 'Cliente',
                          style: text.bodyMedium?.copyWith(color: AppColors.textPrimary),
                        ),
                        if (!user.isAdmin) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Row(
                            children: [
                              const Icon(Icons.star_rounded, size: 20, color: AppColors.primary),
                              const SizedBox(width: AppSpacing.xs),
                              Flexible(
                                child: Text(
                                  rating > 0 ? '${rating.toStringAsFixed(1)} de 5' : 'Aún sin calificaciones',
                                  style: text.titleSmall,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (user.isDriver && !user.isApproved) ...[
              const SizedBox(height: AppSpacing.md),
              const AppCard(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: Icon(Icons.hourglass_top_outlined, color: AppColors.warning),
                  title: Text('Tu cuenta está en revisión'),
                  subtitle: Text('Envía tus documentos y podrás recibir viajes cuando la aprobemos.'),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.email_outlined),
                    title: const Text('Correo'),
                    subtitle: Text(user.email),
                  ),
                  ListTile(
                    leading: const Icon(Icons.phone_outlined),
                    title: const Text('Teléfono'),
                    subtitle: Text(user.phone),
                    trailing: const Icon(Icons.edit_outlined, size: 20, semanticLabel: 'Cambiar teléfono'),
                    onTap: () => showPhoneSheet(context, user),
                  ),
                  if (user.isDriver)
                    ListTile(
                      leading: const Icon(Icons.local_shipping_outlined),
                      title: Text(vehicle.isEmpty ? 'Tu vehículo' : vehicle),
                      subtitle: Text([plate, vehicleLabel(user.vehicleType)].nonNulls.join(' · ')),
                      trailing: const Icon(Icons.edit_outlined, size: 20, semanticLabel: 'Cambiar vehículo'),
                      onTap: () => showVehicleSheet(context, user),
                    ),
                  if (user.isDriver)
                    ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: const Text('Mis documentos'),
                      subtitle: const Text('Licencia, tarjeta de propiedad, SOAT y tu foto'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/documents'),
                    ),
                ],
              ),
            ),
            // The help is about asking for trips or making them.
            if (!user.isAdmin) ...[
              const SizedBox(height: AppSpacing.lg),
              Text('Ayuda', style: text.titleLarge),
              const SizedBox(height: AppSpacing.sm),
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Column(
                  children: [
                    for (final (question, answer) in user.isDriver ? _driverHelp : _clientHelp)
                      ExpansionTile(
                        shape: const Border(),
                        title: Text(question, style: text.titleSmall),
                        childrenPadding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        children: [Text(answer, style: text.bodyMedium)],
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            AppButton.secondary(
              label: 'Cerrar sesión',
              icon: Icons.logout,
              onPressed: () => context.read<AuthCubit>().logout(),
            ),
            // The server does not allow it for admins.
            if (!user.isAdmin) ...[
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: () => showDeleteAccountSheet(context, isDriver: user.isDriver),
                style: TextButton.styleFrom(foregroundColor: AppColors.error),
                child: const Text('Eliminar cuenta'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

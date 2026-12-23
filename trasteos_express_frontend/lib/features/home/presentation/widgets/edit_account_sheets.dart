import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../auth/domain/entities/user_entity.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';
import '../../../auth/presentation/widgets/account_fields.dart';
import '../../../location/driver_location_publisher.dart';

Future<void> showPhoneSheet(BuildContext context, UserEntity user) =>
    _show(context, (cubit) => _PhoneSheet(cubit: cubit, phone: user.phone));

Future<void> showVehicleSheet(BuildContext context, UserEntity user) =>
    _show(context, (cubit) => _VehicleSheet(cubit: cubit, user: user));

Future<void> _show(BuildContext context, Widget Function(AuthCubit cubit) sheet) {
  final cubit = context.read<AuthCubit>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    builder: (_) => sheet(cubit),
  );
}

class _PhoneSheet extends StatefulWidget {
  final AuthCubit cubit;
  final String phone;

  const _PhoneSheet({required this.cubit, required this.phone});

  @override
  State<_PhoneSheet> createState() => _PhoneSheetState();
}

class _PhoneSheetState extends State<_PhoneSheet> {
  late final _phone = TextEditingController(text: widget.phone);

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _EditSheet(
        title: 'Cambiar teléfono',
        explanation: 'A este número te llamarán por tus trasteos.',
        button: 'Guardar',
        onSave: () => widget.cubit.changePhone(_phone.text.trim()),
        child: FormTextField(
          controller: _phone,
          hint: 'Teléfono (+573001234567)',
          icon: Icons.phone_outlined,
          keyboardType: TextInputType.phone,
          validator: phoneProblem,
        ),
      );
}

class _VehicleSheet extends StatefulWidget {
  final AuthCubit cubit;
  final UserEntity user;

  const _VehicleSheet({required this.cubit, required this.user});

  @override
  State<_VehicleSheet> createState() => _VehicleSheetState();
}

class _VehicleSheetState extends State<_VehicleSheet> {
  late final _user = widget.user;
  late final _plate = TextEditingController(text: _user.vehicle?.plate ?? _user.vehiclePlate);
  late final _brand = TextEditingController(text: _user.vehicle?.brand ?? _user.vehicleBrand);
  late final _model = TextEditingController(text: _user.vehicle?.model);
  late final _capacity = TextEditingController(text: (_user.cargoCapacity ?? 1000).toStringAsFixed(0));
  late String _type = _user.vehicleType ?? 'CAMIONETA';

  @override
  void dispose() {
    for (final field in [_plate, _brand, _model, _capacity]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<String?> _save() async {
    final error = await widget.cubit.changeVehicle((
      plate: _plate.text.trim(),
      brand: _brand.text.trim(),
      model: _model.text.trim(),
      type: _type,
      capacity: double.parse(_capacity.text),
    ));
    // Nobody gets requests while in review.
    if (error == null) sl<DriverLocationPublisher>().stop();
    return error;
  }

  @override
  Widget build(BuildContext context) => _EditSheet(
        title: 'Cambiar vehículo',
        explanation: 'Tu cuenta volverá a revisión: no recibirás viajes y se liberarán los que reservaste, '
            'hasta que envíes la tarjeta de propiedad y el SOAT de este vehículo y te aprobemos.',
        button: 'Cambiar y pasar a revisión',
        onSave: _save,
        child: VehicleFields(
          plateCtrl: _plate,
          brandCtrl: _brand,
          modelCtrl: _model,
          capacityCtrl: _capacity,
          vehicleType: _type,
          onTypeChanged: (type) => setState(() => _type = type),
        ),
      );
}

/// A form that stays open, with what the user wrote, until the server takes it.
class _EditSheet extends StatefulWidget {
  final String title;
  final String explanation;
  final String button;

  /// Returns what went wrong, or null.
  final Future<String?> Function() onSave;
  final Widget child;

  const _EditSheet({
    required this.title,
    required this.explanation,
    required this.button,
    required this.onSave,
    required this.child,
  });

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  final _form = GlobalKey<FormState>();
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onSave();
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.md + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: text.headlineSmall),
            const SizedBox(height: AppSpacing.xs),
            Text(widget.explanation, style: text.bodyMedium),
            const SizedBox(height: AppSpacing.md),
            widget.child,
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(_error!, style: text.bodyMedium?.copyWith(color: AppColors.error)),
            ],
            const SizedBox(height: AppSpacing.md),
            AppButton(label: widget.button, isLoading: _saving, onPressed: _save),
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Ahora no')),
          ],
        ),
      ),
    );
  }
}

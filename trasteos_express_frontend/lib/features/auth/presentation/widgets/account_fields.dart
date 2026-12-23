import 'package:flutter/material.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/widgets/vehicle_option.dart';

const _vehicleTypes = ['CAMIONETA', 'FURGON', 'CAMION'];

/// What is wrong with a phone, or null. The server only takes the international format.
String? phoneProblem(String? value) {
  final phone = value?.trim() ?? '';
  if (phone.isEmpty) return 'Ingresa tu teléfono';
  return RegExp(r'^\+\d{10,15}$').hasMatch(phone) ? null : 'Formato: +57XXXXXXXXXX';
}

class FormTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;

  const FormTextField({
    super.key,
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

/// The vehicle of a driver, to sign up or to change it.
class VehicleFields extends StatelessWidget {
  final TextEditingController plateCtrl;
  final TextEditingController brandCtrl;
  final TextEditingController modelCtrl;
  final TextEditingController capacityCtrl;
  final String vehicleType;
  final void Function(String) onTypeChanged;

  const VehicleFields({
    super.key,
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

        FormTextField(
          controller: plateCtrl,
          hint: 'Placa (ABC123)',
          icon: Icons.confirmation_number_outlined,
          validator: (v) =>
              (v?.trim().isEmpty ?? true) ? 'Ingresa la placa' : null,
        ),
        const SizedBox(height: AppSpacing.sm),

        Row(children: [
          Expanded(
            child: FormTextField(
              controller: brandCtrl,
              hint: 'Marca',
              icon: Icons.directions_car_outlined,
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? 'Requerido' : null,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: FormTextField(
              controller: modelCtrl,
              hint: 'Modelo',
              icon: Icons.car_repair_outlined,
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? 'Requerido' : null,
            ),
          ),
        ]),
        const SizedBox(height: AppSpacing.sm),

        FormTextField(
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

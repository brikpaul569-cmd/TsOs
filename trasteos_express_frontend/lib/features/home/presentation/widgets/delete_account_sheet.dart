import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../auth/presentation/cubit/auth_cubit.dart';

/// Explains what deleting the account means and asks for the password to do it.
Future<void> showDeleteAccountSheet(BuildContext context, {required bool isDriver}) {
  final cubit = context.read<AuthCubit>();
  final messenger = ScaffoldMessenger.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    builder: (_) => _DeleteAccountSheet(cubit: cubit, messenger: messenger, isDriver: isDriver),
  );
}

class _DeleteAccountSheet extends StatefulWidget {
  final AuthCubit cubit;
  final ScaffoldMessengerState messenger;
  final bool isDriver;

  const _DeleteAccountSheet({required this.cubit, required this.messenger, required this.isDriver});

  @override
  State<_DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends State<_DeleteAccountSheet> {
  final _password = TextEditingController();
  bool _deleting = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_deleting) return;
    if (_password.text.isEmpty) {
      setState(() => _error = 'Ingresa tu contraseña');
      return;
    }
    setState(() {
      _deleting = true;
      _error = null;
    });
    final error = await widget.cubit.deleteAccount(_password.text);
    if (error == null) {
      widget.messenger.showSnackBar(const SnackBar(content: Text('Eliminamos tu cuenta')));
    }
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _deleting = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final effects = [
      (
        Icons.person_off_outlined,
        widget.isDriver
            ? 'Borraremos tu nombre, correo, teléfono, vehículo y documentos.'
            : 'Borraremos tu nombre, correo, teléfono, direcciones exactas y notas.',
      ),
      (
        Icons.event_busy_outlined,
        widget.isDriver
            ? 'Los trasteos que reservaste quedarán libres para otros conductores.'
            : 'Cancelaremos los trasteos que tengas pendientes.',
      ),
      (
        Icons.history,
        widget.isDriver
            ? 'Tus clientes conservarán el viaje en su historial, sin tus datos.'
            : 'Tus conductores conservarán el viaje en su historial, sin tus datos.',
      ),
    ];
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.md + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('¿Eliminar tu cuenta?', style: text.headlineSmall),
          const SizedBox(height: AppSpacing.xs),
          Text('No se puede deshacer.', style: text.bodyMedium),
          const SizedBox(height: AppSpacing.md),
          for (final (icon, effect) in effects)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 22),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: Text(effect, style: text.bodyMedium)),
                ],
              ),
            ),
          TextField(
            controller: _password,
            enabled: !_deleting,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _delete(),
            decoration: InputDecoration(
              labelText: 'Tu contraseña',
              prefixIcon: const Icon(Icons.lock_outlined),
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton.danger(label: 'Eliminar mi cuenta', isLoading: _deleting, onPressed: _delete),
          TextButton(
            onPressed: _deleting ? null : () => Navigator.of(context).pop(),
            child: const Text('Conservar mi cuenta'),
          ),
        ],
      ),
    );
  }
}

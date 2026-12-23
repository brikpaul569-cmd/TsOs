import 'package:flutter/material.dart';
import '../../core/config/app_theme.dart';
import '../../core/widgets/app_button.dart';
import 'report.dart';

typedef ReportDraft = ({ReportReason reason, String details});

/// Asks what went wrong in a trip. Null if they change their mind.
Future<ReportDraft?> showReportSheet(BuildContext context, {required bool isDriver, required bool alreadyReported}) =>
    showModalBottomSheet<ReportDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      builder: (_) => _ReportSheet(isDriver: isDriver, alreadyReported: alreadyReported),
    );

class _ReportSheet extends StatefulWidget {
  final bool isDriver;
  final bool alreadyReported;

  const _ReportSheet({required this.isDriver, required this.alreadyReported});

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  ReportReason? _reason;
  final _details = TextEditingController();

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('¿Qué pasó?', style: text.headlineSmall),
          const SizedBox(height: AppSpacing.xs),
          Text(
            widget.alreadyReported
                ? 'Ya recibimos tu reporte. Si envías otro, reemplazará al anterior.'
                : 'Lo verá el administrador, no ${widget.isDriver ? 'tu cliente' : 'tu conductor'}. '
                    'Si estás en peligro, llama al 123.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          RadioGroup<ReportReason>(
            groupValue: _reason,
            onChanged: (reason) => setState(() => _reason = reason),
            child: Column(
              children: [
                for (final reason in ReportReason.optionsFor(isDriver: widget.isDriver))
                  RadioListTile<ReportReason>(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: reason,
                    title: Text(reason.label, style: text.bodyLarge),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _details,
            maxLength: 500,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Cuéntanos más (opcional)'),
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: 'Enviar reporte',
            onPressed: _reason == null
                ? null
                : () => Navigator.of(context).pop((reason: _reason!, details: _details.text.trim())),
          ),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Ahora no')),
        ],
      ),
    );
  }
}

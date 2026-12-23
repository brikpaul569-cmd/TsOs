import 'package:flutter/material.dart';
import '../../../core/config/app_theme.dart';
import '../../../core/di/injection_container.dart';
import '../../../core/network/api_error.dart';
import '../../../core/utils/schedule_label.dart';
import '../../../core/utils/vehicle_label.dart';
import '../../../core/widgets/app_badge.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../documents/document_viewer.dart';
import '../../documents/driver_document.dart';
import '../../reports/reports_remote_datasource.dart';
import '../../reports/reports_screen.dart';
import '../data/admin_remote_datasource.dart';

/// Who may drive: the admin approves new drivers and suspends the ones who should not go on.
class AdminHome extends StatefulWidget {
  const AdminHome({super.key});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  bool _approved = false;

  /// Null while the chosen list loads.
  List<DriverRecord>? _drivers;
  String? _error;
  String? _changing;

  /// Null until it is known.
  int? _openReports;

  @override
  void initState() {
    super.initState();
    _load();
    _countReports();
  }

  Future<void> _refresh() => Future.wait([_load(), _countReports()]);

  Future<void> _countReports() async {
    try {
      final reports = await sl<ReportsRemoteDatasource>().listOpen();
      if (mounted) setState(() => _openReports = reports.length);
    } catch (_) {
      // The list itself says what fails when it is opened.
    }
  }

  Future<void> _openReportsScreen() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ReportsScreen()));
    if (mounted) await _countReports();
  }

  Future<void> _view(DriverRecord driver, DocumentKind kind) async {
    final changed = await Navigator.of(context).push(MaterialPageRoute<bool>(
      builder: (_) => DocumentViewer(
        driverId: driver.user.id,
        driverName: driver.user.name,
        kind: kind,
        sent: driver.documents[kind]!,
      ),
    ));
    if (changed == true && mounted) await _load();
  }

  Future<void> _load() async {
    final approved = _approved;
    try {
      final drivers = await sl<AdminRemoteDatasource>().listDrivers(approved: approved);
      // They may have switched to the other list meanwhile.
      if (!mounted || approved != _approved) return;
      setState(() {
        _drivers = drivers;
        _error = null;
      });
    } catch (e) {
      if (mounted && approved == _approved) setState(() => _error = apiErrorMessage(e));
    }
  }

  void _show(bool approved) {
    setState(() {
      _approved = approved;
      _drivers = null;
      _error = null;
    });
    _load();
  }

  Future<void> _change(DriverRecord driver) async {
    final approve = !_approved;
    final name = driver.user.name;
    final missing = driver.missing.map((kind) => kind.label).join(', ');
    final toResend = driver.toResend.map((kind) => kind.label).join(', ');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(approve ? '¿Aprobar a $name?' : '¿Suspender a $name?'),
        content: Text(approve
            ? 'Podrá recibir viajes y ver los datos de los clientes que acepte.'
                '${missing.isEmpty ? '' : '\n\nTodavía no ha enviado: $missing.'}'
                '${toResend.isEmpty ? '' : '\n\nDebe enviar otra vez: $toResend.'}'
            : 'Dejará de recibir viajes y se liberarán los que tenga reservados. '
                'Si tiene un viaje en curso, podrá terminarlo.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Ahora no')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: approve ? null : TextButton.styleFrom(foregroundColor: AppColors.error),
            child: Text(approve ? 'Sí, aprobar' : 'Sí, suspender'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _changing = driver.user.id);
    try {
      await sl<AdminRemoteDatasource>().setApproval(driver.user.id, approve, seenPlate: driver.user.vehiclePlate);
      messenger.showSnackBar(SnackBar(content: Text(approve ? '$name ya puede conducir' : 'Suspendiste a $name')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(apiErrorMessage(e)), backgroundColor: AppColors.error));
    }
    if (!mounted) return;
    setState(() => _changing = null);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            AppCard(
              padding: EdgeInsets.zero,
              color: (_openReports ?? 0) > 0 ? AppColors.accent : AppColors.surface,
              child: ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: const Text('Problemas reportados'),
                subtitle: Text(switch (_openReports) {
                  null => 'De clientes y conductores',
                  0 => 'Ninguno por resolver',
                  final count => '$count por resolver',
                }),
                trailing: const Icon(Icons.chevron_right),
                onTap: _openReportsScreen,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Conductores', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: AppSpacing.md),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Por aprobar')),
                ButtonSegment(value: true, label: Text('Aprobados')),
              ],
              selected: {_approved},
              showSelectedIcon: false,
              onSelectionChanged: _changing == null ? (choice) => _show(choice.single) : null,
            ),
            const SizedBox(height: AppSpacing.md),
            ..._content(),
          ],
        ),
      ),
    );
  }

  List<Widget> _content() {
    final drivers = _drivers;
    if (_error != null) {
      return [
        Text(_error!, textAlign: TextAlign.center),
        const SizedBox(height: AppSpacing.md),
        AppButton.secondary(label: 'Reintentar', onPressed: _load),
      ];
    }
    if (drivers == null) {
      return const [Center(child: CircularProgressIndicator(color: AppColors.primary))];
    }
    if (drivers.isEmpty) {
      return [
        const SizedBox(height: AppSpacing.xl),
        Text(
          _approved ? 'Aún no has aprobado conductores.' : 'No hay conductores por aprobar. Desliza para actualizar.',
          textAlign: TextAlign.center,
        ),
      ];
    }
    return [
      for (final driver in drivers)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: _DriverCard(
            driver: driver,
            approved: _approved,
            isChanging: _changing == driver.user.id,
            onChange: _changing == null ? () => _change(driver) : null,
            onView: (kind) => _view(driver, kind),
          ),
        ),
    ];
  }
}

class _DriverCard extends StatelessWidget {
  final DriverRecord driver;
  final bool approved;
  final bool isChanging;
  final VoidCallback? onChange;
  final ValueChanged<DocumentKind> onView;

  const _DriverCard({
    required this.driver,
    required this.approved,
    required this.isChanging,
    required this.onChange,
    required this.onView,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final user = driver.user;
    final vehicle = [
      user.vehicle?.plate ?? user.vehiclePlate,
      user.vehicle?.brand ?? user.vehicleBrand,
      user.vehicle?.model,
      vehicleLabel(user.vehicleType),
    ].nonNulls.join(' · ');
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppBadge.initial(user.name),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Text(user.name, style: text.titleMedium)),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          _line(context, Icons.phone_outlined, user.phone),
          _line(context, Icons.email_outlined, user.email),
          _line(context, Icons.local_shipping_outlined, vehicle),
          const SizedBox(height: AppSpacing.sm),
          for (final kind in DocumentKind.values) _document(context, kind),
          const SizedBox(height: AppSpacing.md),
          approved
              ? AppButton.secondary(label: 'Suspender', isLoading: isChanging, onPressed: onChange)
              : AppButton(label: 'Aprobar', isLoading: isChanging, onPressed: onChange),
        ],
      ),
    );
  }

  Widget _document(BuildContext context, DocumentKind kind) {
    final text = Theme.of(context).textTheme;
    final sent = driver.documents[kind];
    final sentAt = sent?.sentAt;
    final problem = sent?.problem;
    final changed = approved && driver.changedSinceApproval(kind);
    final detail = sentAt == null
        ? 'No lo ha enviado'
        : problem != null
        ? 'Debe enviarlo otra vez: ${problem.label.toLowerCase()}'
        : changed
            ? 'Foto nueva: la cambió el ${dateLabel(sentAt)}, ya aprobado'
            : 'Enviado el ${dateLabel(sentAt)}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      visualDensity: VisualDensity.compact,
      leading: Icon(
        sentAt == null ? Icons.error_outline : Icons.description_outlined,
        color: sentAt == null || changed || problem != null ? AppColors.warning : AppColors.primary,
      ),
      minLeadingWidth: 0,
      title: Text(kind.label, style: text.titleSmall),
      subtitle: Text(detail, style: text.bodySmall),
      trailing: sentAt == null ? null : const Icon(Icons.chevron_right),
      onTap: sentAt == null ? null : () => onView(kind),
    );
  }

  Widget _line(BuildContext context, IconData icon, String value) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.textSecondary),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(value, style: Theme.of(context).textTheme.bodyMedium)),
          ],
        ),
      );
}

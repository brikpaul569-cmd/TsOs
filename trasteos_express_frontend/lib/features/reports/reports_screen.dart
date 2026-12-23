import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/config/app_theme.dart';
import '../../core/di/injection_container.dart';
import '../../core/network/api_error.dart';
import '../../core/utils/schedule_label.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import 'report.dart';
import 'reports_remote_datasource.dart';

/// What clients and drivers reported, for the admin to call them and close it.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  /// Null until the first load ends.
  List<Report>? _reports;
  String? _error;
  String? _resolving;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final reports = await sl<ReportsRemoteDatasource>().listOpen();
      if (!mounted) return;
      setState(() {
        _reports = reports;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    }
  }

  Future<void> _resolve(Report report) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Ya se resolvió?'),
        content: const Text('Saldrá de esta lista.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Ahora no')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Sí, se resolvió')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _resolving = report.id);
    try {
      await sl<ReportsRemoteDatasource>().resolve(report.id);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(apiErrorMessage(e)), backgroundColor: AppColors.error));
    }
    if (!mounted) return;
    setState(() => _resolving = null);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Problemas reportados')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.md),
          children: _content(),
        ),
      ),
    );
  }

  List<Widget> _content() {
    final reports = _reports;
    if (_error != null) {
      return [
        Text(_error!, textAlign: TextAlign.center),
        const SizedBox(height: AppSpacing.md),
        AppButton.secondary(label: 'Reintentar', onPressed: _load),
      ];
    }
    if (reports == null) {
      return const [Center(child: CircularProgressIndicator(color: AppColors.primary))];
    }
    if (reports.isEmpty) {
      return const [
        SizedBox(height: AppSpacing.xl),
        Text('No hay problemas por resolver.', textAlign: TextAlign.center),
      ];
    }
    return [
      for (final report in reports)
        Padding(padding: const EdgeInsets.only(bottom: AppSpacing.md), child: _card(report)),
    ];
  }

  Widget _card(Report report) {
    final text = Theme.of(context).textTheme;
    final details = report.details;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(report.reason.label, style: text.titleMedium),
          Text(
            'Lo reportó ${report.fromDriver ? 'el conductor' : 'el cliente'} el ${dateLabel(report.reportedAt)}',
            style: text.bodySmall,
          ),
          if (details != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text('«$details»', style: text.bodyMedium),
          ],
          const SizedBox(height: AppSpacing.sm),
          Text('De ${report.originAddress} a ${report.destinationAddress}', style: text.bodySmall),
          _person(report.fromDriver ? 'Conductor' : 'Cliente', report.reporter),
          _person(report.fromDriver ? 'Cliente' : 'Conductor', report.other),
          const SizedBox(height: AppSpacing.sm),
          AppButton.secondary(
            label: 'Marcar como resuelto',
            isLoading: _resolving == report.id,
            onPressed: _resolving == null ? () => _resolve(report) : null,
          ),
        ],
      ),
    );
  }

  Widget _person(String role, ReportPerson person) {
    final phone = person.phone;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(person.name),
      subtitle: Text([role, phone].nonNulls.join(' · ')),
      trailing: phone == null
          ? null
          : IconButton(
              icon: const Icon(Icons.phone_outlined, color: AppColors.primary),
              tooltip: 'Llamar a ${person.name}',
              onPressed: () => _call(phone),
            ),
    );
  }

  Future<void> _call(String phone) async {
    final messenger = ScaffoldMessenger.of(context);
    final opened = await launchUrl(Uri(scheme: 'tel', path: phone)).catchError((Object _) => false);
    if (!opened) messenger.showSnackBar(SnackBar(content: Text('Llama al $phone')));
  }
}

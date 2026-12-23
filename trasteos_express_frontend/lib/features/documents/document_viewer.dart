import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../core/config/app_theme.dart';
import '../../core/di/injection_container.dart';
import '../../core/network/api_error.dart';
import '../../core/widgets/app_button.dart';
import 'documents_remote_datasource.dart';
import 'driver_document.dart';

/// The photo of one document, for the admin to read closely. It is never saved on the phone.
/// Closes with true after asking the driver for another one.
class DocumentViewer extends StatefulWidget {
  final String driverId;
  final String driverName;
  final DocumentKind kind;
  final SentDocument sent;

  const DocumentViewer({
    super.key,
    required this.driverId,
    required this.driverName,
    required this.kind,
    required this.sent,
  });

  @override
  State<DocumentViewer> createState() => _DocumentViewerState();
}

class _DocumentViewerState extends State<DocumentViewer> {
  late Future<Uint8List> _photo = _load();
  bool _asking = false;

  Future<Uint8List> _load() => sl<DocumentsRemoteDatasource>().photo(widget.driverId, widget.kind);

  Future<void> _askAgain() async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final problem = await showModalBottomSheet<DocumentProblem>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('¿Qué le pasa a la foto?', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: AppSpacing.xs),
              const Text('El conductor verá el motivo. Pedirle otra foto no lo suspende.'),
              for (final problem in DocumentProblem.forAdmin(widget.kind))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(problem.label),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).pop(problem),
                ),
            ],
          ),
        ),
      ),
    );
    if (problem == null || !mounted) return;
    setState(() => _asking = true);
    try {
      await sl<DocumentsRemoteDatasource>().askAgain(widget.driverId, widget.kind, widget.sent, problem);
      messenger.showSnackBar(SnackBar(content: Text('Le pediste otra foto a ${widget.driverName}')));
      if (mounted) navigator.pop(true);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(apiErrorMessage(e)), backgroundColor: AppColors.error));
      if (mounted) setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: AppButton.secondary(label: 'Pedir otra foto', isLoading: _asking, onPressed: _askAgain),
        ),
      ),
      appBar: AppBar(
        title: Column(
          children: [
            Text(widget.kind.label),
            Text(widget.driverName, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
      body: FutureBuilder<Uint8List>(
        future: _photo,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: AppColors.primary));
          }
          if (snapshot.hasError) {
            return Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    apiErrorMessage(snapshot.error!, fallback: 'No pudimos abrir este documento.'),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppButton.secondary(
                    label: 'Reintentar',
                    onPressed: () => setState(() {
                      _photo = _load();
                    }),
                  ),
                ],
              ),
            );
          }
          return InteractiveViewer(
            maxScale: 6,
            child: Center(
              child: Image.memory(
                snapshot.data!,
                semanticLabel: '${widget.kind.label} de ${widget.driverName}',
                errorBuilder: (_, _, _) => const Text('Esta foto está dañada. Pídele al conductor que la envíe otra vez.'),
              ),
            ),
          );
        },
      ),
    );
  }
}

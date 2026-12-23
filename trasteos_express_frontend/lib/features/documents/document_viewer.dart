import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../core/config/app_theme.dart';
import '../../core/di/injection_container.dart';
import '../../core/network/api_error.dart';
import '../../core/widgets/app_button.dart';
import 'documents_remote_datasource.dart';
import 'driver_document.dart';

/// The photo of one document, for the admin to read closely. It is never saved on the phone.
class DocumentViewer extends StatefulWidget {
  final String driverId;
  final String driverName;
  final DocumentKind kind;

  const DocumentViewer({super.key, required this.driverId, required this.driverName, required this.kind});

  @override
  State<DocumentViewer> createState() => _DocumentViewerState();
}

class _DocumentViewerState extends State<DocumentViewer> {
  late Future<Uint8List> _photo = _load();

  Future<Uint8List> _load() => sl<DocumentsRemoteDatasource>().photo(widget.driverId, widget.kind);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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

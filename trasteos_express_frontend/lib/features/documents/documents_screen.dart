import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/config/app_constants.dart';
import '../../core/config/app_theme.dart';
import '../../core/di/injection_container.dart';
import '../../core/network/api_error.dart';
import '../../core/utils/schedule_label.dart';
import '../../core/widgets/app_badge.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import 'documents_remote_datasource.dart';
import 'driver_document.dart';

/// Where a driver sends the photos needed to be approved, or renews them.
class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key});

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  /// Null until the first load ends.
  Map<DocumentKind, SentDocument>? _sent;
  String? _error;
  DocumentKind? _sending;
  final _storage = sl<FlutterSecureStorage>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final sent = await sl<DocumentsRemoteDatasource>().mine();
      if (!mounted) return;
      setState(() {
        _sent = sent;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
      return;
    }
    await _recoverPhoto();
  }

  /// Phones with little memory close the app while the camera is open.
  Future<void> _recoverPhoto() async {
    final pending = await _storage.read(key: AppConstants.pendingDocumentKey);
    final kind = DocumentKind.values.where((kind) => kind.value == pending).firstOrNull;
    if (kind == null || !mounted) return;
    await _sendPhoto(kind, () async => (await ImagePicker().retrieveLostData()).file);
  }

  Future<void> _send(DocumentKind kind) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Text(
                '${kind.label}: que se vea completo, con buena luz y sin reflejos.',
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Tomar foto'),
              onTap: () => Navigator.of(context).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Elegir de la galería'),
              onTap: () => Navigator.of(context).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    await _storage.write(key: AppConstants.pendingDocumentKey, value: kind.value);
    // Large enough to read the small print, small enough for a slow connection.
    await _sendPhoto(
      kind,
      () => ImagePicker()
          .pickImage(source: source, maxWidth: 2000, maxHeight: 2000, imageQuality: 85, requestFullMetadata: false),
    );
  }

  Future<void> _sendPhoto(DocumentKind kind, Future<XFile?> Function() take) async {
    if (!mounted) return;
    setState(() => _sending = kind);
    String? problem;
    try {
      final photo = await take();
      await _storage.delete(key: AppConstants.pendingDocumentKey);
      if (photo != null) {
        final sent = await sl<DocumentsRemoteDatasource>().send(kind, await photo.readAsBytes());
        if (mounted) setState(() => _sent = sent);
      }
    } on PlatformException {
      problem = 'No pudimos abrir la cámara o la galería. Revisa los permisos de la app.';
    } catch (e) {
      problem = apiErrorMessage(e);
    }
    if (!mounted) return;
    setState(() => _sending = null);
    if (problem != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(problem), backgroundColor: AppColors.error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mis documentos')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: _content(),
      ),
    );
  }

  List<Widget> _content() {
    final sent = _sent;
    if (_error != null) {
      return [
        const SizedBox(height: AppSpacing.xl),
        Text(_error!, textAlign: TextAlign.center),
        const SizedBox(height: AppSpacing.md),
        AppButton.secondary(label: 'Reintentar', onPressed: _load),
      ];
    }
    if (sent == null) {
      return const [
        SizedBox(height: AppSpacing.xl),
        Center(child: CircularProgressIndicator(color: AppColors.primary)),
      ];
    }
    final missing = DocumentKind.values.length - sent.length;
    final again = sent.values.where((document) => document.problem != null).length;
    return [
      Text(
        again > 0
            ? 'Necesitamos que envíes otra vez ${again == 1 ? 'un documento' : '$again documentos'}.'
            : missing == 0
            ? 'Ya los enviaste todos. Si alguno vence, cambia la foto aquí.'
            : 'Envía una foto de cada uno. Solo los verá quien aprueba a los conductores.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      const SizedBox(height: AppSpacing.md),
      for (final kind in DocumentKind.values) ...[
        _card(kind, sent[kind]),
        const SizedBox(height: AppSpacing.md),
      ],
    ];
  }

  Widget _card(DocumentKind kind, SentDocument? sent) {
    final sentAt = sent?.sentAt;
    final problem = sent?.problem;
    final text = Theme.of(context).textTheme;
    final action = _sending == null ? () => _send(kind) : null;
    return AppCard(
      child: Column(
        children: [
          Row(
            children: [
              problem != null
                  ? const AppBadge.icon(Icons.priority_high, color: AppColors.warning)
                  : AppBadge.icon(sentAt == null ? Icons.description_outlined : Icons.check),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(kind.label, style: text.titleMedium),
                    Text(
                      problem?.driverExplanation ??
                          (sentAt == null ? 'Falta enviarlo' : 'Enviado el ${dateLabel(sentAt)}'),
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          sentAt == null || problem != null
              ? AppButton(label: problem == null ? 'Enviar foto' : 'Enviar otra foto', isLoading: _sending == kind, onPressed: action)
              : AppButton.secondary(label: 'Cambiar foto', isLoading: _sending == kind, onPressed: action),
        ],
      ),
    );
  }
}

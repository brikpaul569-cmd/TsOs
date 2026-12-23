import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/config/app_theme.dart';
import '../../core/di/injection_container.dart';
import '../../core/utils/schedule_label.dart';
import '../../core/widgets/app_button.dart';
import '../services/presentation/cubit/trip_cubit.dart';
import 'photo_source_sheet.dart';
import 'photos_remote_datasource.dart';
import 'trip_photo.dart';

/// How the cargo looked before loading and at the delivery. Needs the [TripCubit] of the trip.
class TripPhotosScreen extends StatefulWidget {
  const TripPhotosScreen({super.key});

  @override
  State<TripPhotosScreen> createState() => _TripPhotosScreenState();
}

class _TripPhotosScreenState extends State<TripPhotosScreen> {
  /// Downloaded once, also when the trip changes while they are on screen.
  final _downloads = <String, Future<Uint8List>>{};

  Future<Uint8List> _download(String serviceId, String photoId) =>
      _downloads[photoId] ??= sl<PhotosRemoteDatasource>().cargo(serviceId, photoId);

  Future<void> _add() async {
    final cubit = context.read<TripCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final source = await showPhotoSourceSheet(context, 'Que se vea bien el estado de las cosas. No se podrá borrar.');
    if (source == null) return;
    try {
      final photo = await ImagePicker()
          .pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 80, requestFullMetadata: false);
      if (photo == null || cubit.isClosed) return;
      await cubit.addPhoto(await photo.readAsBytes());
    } on PlatformException {
      messenger.showSnackBar(const SnackBar(content: Text(cameraProblem), backgroundColor: AppColors.error));
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<TripCubit, TripState>(
      listenWhen: (_, state) => state.error != null,
      listener: (context, state) => ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(state.error!), backgroundColor: AppColors.error)),
      builder: (context, state) {
        final trip = state.trip!;
        final text = Theme.of(context).textTheme;
        return Scaffold(
          appBar: AppBar(title: const Text('Fotos de la carga')),
          bottomNavigationBar: state.canAddPhoto
              ? SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: AppButton(
                      label: 'Agregar foto',
                      icon: Icons.photo_camera_outlined,
                      isLoading: state.isUpdating,
                      onPressed: _add,
                    ),
                  ),
                )
              : null,
          body: ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              Text(
                'Sirven de prueba si algo llega dañado. Las ven el cliente, el conductor y el administrador, '
                'y nadie puede borrarlas.',
                style: text.bodyMedium,
              ),
              for (final stage in PhotoStage.values) ...[
                const SizedBox(height: AppSpacing.lg),
                Text(stage.label, style: text.titleLarge),
                const SizedBox(height: AppSpacing.sm),
                if (!trip.photos.any((photo) => photo.stage == stage))
                  Text('Sin fotos', style: text.bodyMedium)
                else
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: AppSpacing.sm,
                    crossAxisSpacing: AppSpacing.sm,
                    children: [
                      for (final photo in trip.photos)
                        if (photo.stage == stage)
                          _Thumbnail(
                            key: ValueKey(photo.id),
                            photo: photo,
                            download: () => _download(trip.id, photo.id),
                            onRetry: () => setState(() => _downloads.remove(photo.id)),
                          ),
                    ],
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Thumbnail extends StatelessWidget {
  final TripPhoto photo;
  final Future<Uint8List> Function() download;
  final VoidCallback onRetry;

  const _Thumbnail({super.key, required this.photo, required this.download, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final author = photo.byDriver ? 'Conductor' : 'Cliente';
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: ColoredBox(
        color: AppColors.surfaceVariant,
        child: FutureBuilder<Uint8List>(
          future: download(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return IconButton(icon: const Icon(Icons.refresh), tooltip: 'Reintentar', onPressed: onRetry);
            }
            final bytes = snapshot.data;
            if (bytes == null) return const Center(child: CircularProgressIndicator(color: AppColors.primary));
            return GestureDetector(
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => _FullPhoto(
                  bytes: bytes,
                  title: [author, if (photo.takenAt != null) scheduleLabel(photo.takenAt!)].join(' · '),
                ),
              )),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(
                    bytes,
                    fit: BoxFit.cover,
                    // Decoded small: a dozen full photos would not fit in a modest phone.
                    cacheWidth: 360,
                    semanticLabel: 'Foto de $author, ${photo.stage.label.toLowerCase()}',
                    errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      width: double.infinity,
                      color: Colors.black54,
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        author,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _FullPhoto extends StatelessWidget {
  final Uint8List bytes;
  final String title;

  const _FullPhoto({required this.bytes, required this.title});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: InteractiveViewer(maxScale: 6, child: Center(child: Image.memory(bytes, semanticLabel: title))),
      );
}

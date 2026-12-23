import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/config/app_theme.dart';

const cameraProblem = 'No pudimos abrir la cámara o la galería. Revisa los permisos de la app.';

/// Asks whether to take a photo or choose one. [hint] tells what it should show.
Future<ImageSource?> showPhotoSourceSheet(BuildContext context, String hint) => showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Text(hint, textAlign: TextAlign.center),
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

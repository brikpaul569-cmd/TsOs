import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../core/di/injection_container.dart';
import '../../core/widgets/app_badge.dart';
import 'photos_remote_datasource.dart';

/// Face of the driver of a trip, or their initial while there is no photo. Opens larger when tapped.
class DriverAvatar extends StatefulWidget {
  final String serviceId;
  final String name;

  /// When the photo was sent, or null without one. Another value means another photo.
  final String? photoAt;

  const DriverAvatar({super.key, required this.serviceId, required this.name, required this.photoAt});

  @override
  State<DriverAvatar> createState() => _DriverAvatarState();
}

class _DriverAvatarState extends State<DriverAvatar> {
  Uint8List? _photo;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(DriverAvatar old) {
    super.didUpdateWidget(old);
    if (old.photoAt == widget.photoAt && old.serviceId == widget.serviceId) return;
    _photo = null;
    _load();
  }

  Future<void> _load() async {
    final photoAt = widget.photoAt;
    if (photoAt == null) return;
    try {
      final photo = await sl<PhotosRemoteDatasource>().driver(widget.serviceId);
      if (mounted && photoAt == widget.photoAt) setState(() => _photo = photo);
    } catch (_) {
      // The initial, name and plate are still there.
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    final initial = AppBadge.initial(widget.name, size: 52);
    if (photo == null) return initial;
    Widget image(double size) => Image.memory(
          photo,
          width: size,
          height: size,
          fit: BoxFit.cover,
          semanticLabel: 'Foto de ${widget.name}',
          errorBuilder: (_, _, _) => initial,
        );
    return GestureDetector(
      onTap: () => showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: GestureDetector(onTap: () => Navigator.of(context).pop(), child: image(300)),
        ),
      ),
      child: ClipOval(child: image(52)),
    );
  }
}

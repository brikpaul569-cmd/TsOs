import 'dart:typed_data';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

/// Stands for the phone's camera and gallery. A null [photo] is someone who changes their mind.
class FakePicker extends ImagePickerPlatform {
  Uint8List? photo;
  Object? failure;
  final sources = <ImageSource>[];

  /// What Android kept when it closed the app behind the camera.
  Uint8List? lost;

  FakePicker([this.photo]);

  @override
  Future<LostDataResponse> getLostData() async {
    final kept = lost;
    lost = null;
    return kept == null
        ? LostDataResponse.empty()
        : LostDataResponse(file: XFile.fromData(kept, name: 'photo.png'), type: RetrieveType.image);
  }

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    sources.add(source);
    if (failure != null) throw failure!;
    return photo == null ? null : XFile.fromData(photo!, name: 'photo.png');
  }
}

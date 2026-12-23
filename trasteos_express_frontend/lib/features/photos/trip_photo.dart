enum PhotoStage {
  before('BEFORE', 'Antes de cargar'),
  after('AFTER', 'Al entregar');

  const PhotoStage(this.value, this.label);

  final String value;
  final String label;
}

/// How the cargo looked, as taken by one side.
class TripPhoto {
  /// Each side may take this many at each stage. Mirrors the backend.
  static const maxPerStage = 6;

  final String id;
  final PhotoStage stage;
  final bool byDriver;
  final DateTime? takenAt;

  const TripPhoto({required this.id, required this.stage, required this.byDriver, this.takenAt});

  static List<TripPhoto> listFrom(Object? json) => [
        for (final entry in json is List ? json : const [])
          if (entry is Map)
            TripPhoto(
              id: entry['id'].toString(),
              stage: entry['stage'] == PhotoStage.after.value ? PhotoStage.after : PhotoStage.before,
              byDriver: entry['byDriver'] == true,
              takenAt: DateTime.tryParse('${entry['takenAt']}')?.toLocal(),
            ),
      ];
}

/// What a driver sends, as a photo, to be approved. Names match the backend.
enum DocumentKind {
  license('LICENSE', 'Licencia de conducción'),
  ownershipCard('OWNERSHIP_CARD', 'Tarjeta de propiedad'),
  soat('SOAT', 'SOAT'),
  photo('PHOTO', 'Foto del conductor');

  const DocumentKind(this.value, this.label);

  final String value;
  final String label;

  /// How to take a useful photo of it.
  String get hint => this == photo
      ? 'Tu cara de frente, sin gorra ni gafas oscuras. La verán tus clientes para reconocerte.'
      : '$label: que se vea completo, con buena luz y sin reflejos.';
}

/// Why a photo has to be sent again. Names match the backend.
enum DocumentProblem {
  blurry('BLURRY', 'No se ve bien', 'No se ve bien. Toma otra con buena luz y sin reflejos.'),
  expired('EXPIRED', 'Está vencido', 'Está vencido. Envía el vigente.'),
  wrongDocument('WRONG_DOCUMENT', 'No es lo que se pide', 'La foto no muestra lo que se pide.'),
  dataMismatch('DATA_MISMATCH', 'Los datos no coinciden', 'Los datos no coinciden con tu cuenta o tu vehículo.'),
  otherVehicle('OTHER_VEHICLE', 'Es del vehículo anterior', 'Es de tu vehículo anterior. Envía el del nuevo.');

  const DocumentProblem(this.value, this.label, this.driverExplanation);

  final String value;
  final String label;
  final String driverExplanation;

  /// What an admin can tell from the photo. The server finds out about the rest.
  static List<DocumentProblem> forAdmin(DocumentKind kind) =>
      kind == DocumentKind.photo ? const [blurry, wrongDocument] : const [blurry, expired, wrongDocument, dataMismatch];

  static DocumentProblem? fromString(Object? value) =>
      values.where((problem) => problem.value == value).firstOrNull;
}

class SentDocument {
  final DateTime sentAt;

  /// Null while nobody has asked for another photo.
  final DocumentProblem? problem;

  const SentDocument(this.sentAt, {this.problem});
}

/// The last photo of each document. Entries of other kinds are left out.
Map<DocumentKind, SentDocument> sentDocuments(Object? json) => {
      for (final entry in json is List ? json : const [])
        for (final kind in DocumentKind.values)
          if (entry is Map && entry['kind'] == kind.value)
            kind: SentDocument(
              DateTime.tryParse('${entry['uploadedAt']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
              problem: DocumentProblem.fromString(entry['problem']),
            ),
    };

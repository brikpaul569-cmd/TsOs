/// What a driver sends, as a photo, to be approved. Names match the backend.
enum DocumentKind {
  license('LICENSE', 'Licencia de conducción'),
  ownershipCard('OWNERSHIP_CARD', 'Tarjeta de propiedad'),
  soat('SOAT', 'SOAT');

  const DocumentKind(this.value, this.label);

  final String value;
  final String label;
}

/// When each document was last sent. Entries of other kinds are left out.
Map<DocumentKind, DateTime> sentDocuments(Object? json) => {
      for (final entry in json is List ? json : const [])
        for (final kind in DocumentKind.values)
          if (entry is Map && entry['kind'] == kind.value)
            kind: DateTime.tryParse('${entry['uploadedAt']}') ?? DateTime.fromMillisecondsSinceEpoch(0),
    };

/// What went wrong in a trip. Names match the backend.
enum ReportReason {
  damagedItems('DAMAGED_ITEMS', 'Daños o cosas perdidas'),
  extraCharge('EXTRA_CHARGE', 'Me cobraron de más'),
  noShow('NO_SHOW', 'No apareció'),
  behavior('BEHAVIOR', 'Mal trato o inseguridad'),
  notPaid('NOT_PAID', 'No me pagaron'),
  notAsDescribed('NOT_AS_DESCRIBED', 'El trasteo no era como se describió'),
  other('OTHER', 'Otro problema');

  const ReportReason(this.value, this.label);

  final String value;
  final String label;

  static const _fromClient = [damagedItems, extraCharge, noShow, behavior, other];
  static const _fromDriver = [notPaid, notAsDescribed, noShow, behavior, other];

  static List<ReportReason> optionsFor({required bool isDriver}) => isDriver ? _fromDriver : _fromClient;

  static ReportReason fromString(Object? value) =>
      values.firstWhere((reason) => reason.value == value, orElse: () => other);
}

/// Someone an admin may call about a report. Whoever deleted the account has no phone.
typedef ReportPerson = ({String name, String? phone});

/// A problem as the admin sees it.
class Report {
  final String id;
  final String serviceId;
  final ReportReason reason;
  final String? details;
  final DateTime reportedAt;
  final bool fromDriver;
  final ReportPerson reporter;
  final ReportPerson other;
  final String originAddress;
  final String destinationAddress;

  const Report({
    required this.id,
    required this.serviceId,
    required this.reason,
    required this.reportedAt,
    required this.fromDriver,
    required this.reporter,
    required this.other,
    required this.originAddress,
    required this.destinationAddress,
    this.details,
  });

  factory Report.fromJson(Map<String, dynamic> json) => Report(
        id: json['_id'].toString(),
        serviceId: json['serviceId'].toString(),
        reason: ReportReason.fromString(json['reason']),
        details: json['details']?.toString(),
        reportedAt: DateTime.parse(json['reportedAt'].toString()),
        fromDriver: json['reporterRole'] == 'DRIVER',
        reporter: _person(json['reporter'] as Map),
        other: _person(json['other'] as Map),
        originAddress: json['originAddress']?.toString() ?? '',
        destinationAddress: json['destinationAddress']?.toString() ?? '',
      );

  static ReportPerson _person(Map json) => (name: json['name'].toString(), phone: json['phone']?.toString());
}

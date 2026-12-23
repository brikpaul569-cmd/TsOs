import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../../../core/enums/driver_cancel_reason.dart';
import '../../../../core/enums/service_status.dart';
import '../../../../core/network/api_error.dart';
import '../../../auth/domain/usecases/get_cached_user_usecase.dart';
import '../../../maps/data/datasources/maps_remote_datasource.dart';
import '../../../photos/photos_remote_datasource.dart';
import '../../../photos/trip_photo.dart';
import '../../../reports/report.dart';
import '../../../socket/data/socket_service.dart';
import '../../data/services_remote_datasource.dart';
import '../../data/trip.dart';

/// One driver going to one place.
typedef Leg = (String? driverId, ServiceStatus status);
typedef Arrival = ({Leg leg, DateTime at});

Leg? legOf(Trip? trip) => switch (trip?.status) {
      ServiceStatus.driverAccepted || ServiceStatus.inTransit => (trip!.driverId, trip.status),
      _ => null,
    };

class TripState {
  final Trip? trip;
  final LatLng? driverLocation;

  /// When the driver should reach the place they are heading to. Only estimated for the client.
  final Arrival? arrival;

  /// True when the signed-in user is the driver of this trip.
  final bool isDriver;

  /// True for an admin, who watches a trip that is not theirs.
  final bool isAdmin;
  final bool isUpdating;
  final String? error;

  const TripState({
    this.trip,
    this.driverLocation,
    this.arrival,
    this.isDriver = false,
    this.isAdmin = false,
    this.isUpdating = false,
    this.error,
  });

  /// Null once the driver heads somewhere else.
  DateTime? get arrivesAt => arrival != null && arrival!.leg == legOf(trip) ? arrival!.at : null;

  /// Whether the signed-in user can add a photo of the cargo right now.
  bool get canAddPhoto {
    final stage = trip?.photoStage;
    return stage != null &&
        !isAdmin &&
        trip!.photos.where((p) => p.stage == stage && p.byDriver == isDriver).length < TripPhoto.maxPerStage;
  }

  /// [error] is not carried over: every change clears it unless it is set again.
  TripState copyWith({
    Trip? trip,
    LatLng? driverLocation,
    Arrival? arrival,
    bool? isDriver,
    bool? isUpdating,
    String? error,
  }) =>
      TripState(
        trip: trip ?? this.trip,
        driverLocation: driverLocation ?? this.driverLocation,
        arrival: arrival ?? this.arrival,
        isDriver: isDriver ?? this.isDriver,
        isAdmin: isAdmin,
        isUpdating: isUpdating ?? this.isUpdating,
        error: error,
      );
}

/// Live state of one service: loaded over HTTP, then kept current by socket events.
class TripCubit extends Cubit<TripState> {
  final String serviceId;
  /// Google charges for every route, and between two the remaining time counts down by itself.
  static const _estimateEvery = Duration(minutes: 4);

  final ServicesRemoteDatasource datasource;
  final MapsRemoteDatasource maps;
  final PhotosRemoteDatasource photos;
  (Leg, DateTime)? _lastEstimate;
  final GetCachedUserUseCase getCachedUser;
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  /// Count loads and events, to discard responses older than what is on screen.
  int _loads = 0;
  Future<void>? _latestLoad;
  int _events = 0;

  TripCubit({
    required this.serviceId,
    required this.datasource,
    required this.maps,
    required this.photos,
    required this.getCachedUser,
    required SocketService socketService,
  }) : super(const TripState()) {
    _subscriptions.addAll([
      socketService.serviceUpdatedStream.listen(_onServiceEvent),
      socketService.driverLocationStream.listen(_onDriverLocation),
      // Events sent while offline are lost, so reload after every (re)connection.
      socketService.connectionStateStream.where((connected) => connected).listen((_) => load()),
    ]);
  }

  Future<void> load() => _latestLoad = _load();

  Future<void> _load() async {
    final request = ++_loads;
    final events = _events;
    try {
      final trip = await datasource.getById(serviceId);
      final user = await getCachedUser();
      // A newer load owns the result: callers wait for that one.
      if (isClosed) return;
      if (request != _loads) return _latestLoad;
      // An event arrived meanwhile and this snapshot may predate it.
      if (events != _events) return load();
      final userId = user.fold((_) => null, (u) => u.id);
      final isAdmin = user.fold((_) => false, (u) => u.isAdmin);
      emit(TripState(
        trip: trip,
        // Without a driver, the last position belongs to one who left.
        driverLocation: trip.driverId == null ? null : state.driverLocation,
        arrival: state.arrival,
        isDriver: userId != null && userId == trip.driverId,
        isAdmin: isAdmin,
        isUpdating: state.isUpdating,
      ));
    } catch (e) {
      if (isClosed) return;
      if (request != _loads) return _latestLoad;
      emit(state.copyWith(error: apiErrorMessage(e)));
    }
  }

  /// Moves the trip to its next step. Only offered to the assigned driver.
  Future<void> advance() async {
    final next = state.trip?.status.nextForDriver;
    if (next == null) return;
    await _change(next, () => datasource.updateStatus(serviceId, next));
  }

  /// Ends the trip for its client, or as an admin. The server decides if it is still in time.
  Future<void> cancel() => _change(
        ServiceStatus.cancelled,
        () => state.isAdmin
            ? datasource.updateStatus(serviceId, ServiceStatus.cancelled)
            : datasource.cancel(serviceId),
      );

  /// The driver cannot make a booked move. True if it is no longer theirs.
  Future<bool> giveBack() => _submit(() => datasource.giveBack(serviceId));

  /// After nobody took it: right away, or for a later date.
  Future<void> searchAgain({DateTime? at}) => _submit(() => datasource.retry(serviceId, at: at), reload: true);

  /// The driver leaves a trip that has not been loaded. True if it is no longer theirs.
  Future<bool> cancelAsDriver(DriverCancelReason reason) =>
      _submit(() => datasource.cancelAsDriver(serviceId, reason));

  Future<void> confirmPayment() => _submit(() => datasource.confirmPayment(serviceId), reload: true);

  Future<bool> rate({required int stars, required List<String> tags, required String comment}) => _submit(
        () => datasource.rate(serviceId, stars: stars, tags: tags, comment: comment),
        reload: true,
      );

  Future<bool> addPhoto(Uint8List photo) => _submit(() => photos.add(serviceId, photo), reload: true);

  Future<bool> report(ReportReason reason, String details) =>
      _submit(() => datasource.report(serviceId, reason, details), reload: true);

  /// Sends a request whose result is not a next step. With [reload], the screen stays and shows it.
  Future<bool> _submit(Future<void> Function() send, {bool reload = false}) async {
    if (state.trip == null || state.isUpdating) return false;
    emit(state.copyWith(isUpdating: true));
    try {
      await send();
      if (reload && !isClosed) {
        await load();
        if (!isClosed) emit(state.copyWith(isUpdating: false));
      }
      return true;
    } catch (e) {
      if (isClosed) return false;
      await load();
      if (!isClosed) emit(state.copyWith(isUpdating: false, error: apiErrorMessage(e)));
      return false;
    }
  }

  Future<void> _change(ServiceStatus result, Future<void> Function() send) async {
    if (state.trip == null || state.isUpdating) return;
    emit(state.copyWith(isUpdating: true));
    try {
      await send();
      if (isClosed) return;
      _events++;
      // The trip may have ended while the reply was on its way.
      final trip = state.trip!;
      emit(state.copyWith(
        trip: trip.status.isTerminal ? trip : trip.copyWith(status: result),
        isUpdating: false,
      ));
    } catch (e) {
      // The server may have applied it before the failure: show the real status.
      if (isClosed) return;
      await load();
      if (isClosed) return;
      // A cancelled trip explains itself, whoever cancelled it.
      final cancelled = state.trip!.status == ServiceStatus.cancelled;
      emit(state.copyWith(isUpdating: false, error: cancelled ? null : apiErrorMessage(e)));
    }
  }

  void _onServiceEvent(Map<String, dynamic> event) {
    final trip = state.trip;
    if (event['serviceId'] != serviceId) return;
    _events++;
    if (trip == null) return;
    // These change data that the event does not carry.
    if (const ['paymentReceived', 'cancelledByDriver', 'photoAdded'].contains(event['event'])) {
      load();
      return;
    }
    // Nothing else follows an ended trip: this event was sent before it ended.
    if (trip.status.isTerminal) return;
    final status = event['status'];
    if (status == ServiceStatus.scheduled.value ||
        (status == ServiceStatus.searchingDriver.value && trip.driverId != null)) {
      // Open again: the driver on screen, if any, no longer has it.
      load();
      return;
    }
    final driver = event['driver'];
    emit(state.copyWith(
      trip: trip.copyWith(
        // Some events, such as driverAssigned, carry no status: keep the current one.
        status: event['status'] == null ? null : ServiceStatus.fromString(event['status'].toString()),
        driverId: driver is Map ? driver['driverId']?.toString() : null,
        driver: driver is Map ? Map<String, dynamic>.from(driver) : null,
      ),
    ));
  }

  void _onDriverLocation(Map<String, dynamic> event) {
    if (event['serviceId'] != serviceId) return;
    final location = parsePoint(event['coordinates']);
    if (location == null) return;
    emit(state.copyWith(driverLocation: location));
    _estimateArrival(location);
  }

  Future<void> _estimateArrival(LatLng from) async {
    final trip = state.trip;
    final leg = legOf(trip);
    if (leg == null || state.isDriver) return;
    if (_lastEstimate case (final last, final at)
        when last == leg && DateTime.now().difference(at) < _estimateEvery) {
      return;
    }
    _lastEstimate = (leg, DateTime.now());
    final to = trip!.status == ServiceStatus.inTransit ? trip.destination : trip.origin;
    final route = await maps
        .getDirections(from.latitude, from.longitude, to.latitude, to.longitude)
        .catchError((Object _) => null);
    if (isClosed || legOf(state.trip) != leg) return;
    final minutes = route?['estimatedMinutes'] as num? ?? _roughMinutes(from, to);
    emit(state.copyWith(arrival: (leg: leg, at: DateTime.now().add(Duration(seconds: (minutes * 60).round())))));
  }

  /// Streets are about a third longer than the straight line, at 25 km/h in the city.
  static double _roughMinutes(LatLng from, LatLng to) =>
      Geolocator.distanceBetween(from.latitude, from.longitude, to.latitude, to.longitude) / 1000 * 1.35 / 25 * 60;

  @override
  Future<void> close() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}

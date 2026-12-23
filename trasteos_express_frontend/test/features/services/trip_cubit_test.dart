import 'dart:async';
import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/core/enums/service_status.dart';
import 'package:trasteos_express_frontend/core/enums/user_role.dart';
import 'package:trasteos_express_frontend/features/auth/domain/entities/user_entity.dart';
import 'package:trasteos_express_frontend/features/auth/domain/usecases/get_cached_user_usecase.dart';
import 'package:trasteos_express_frontend/features/maps/data/datasources/maps_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/photos/photos_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/services/data/services_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/services/data/trip.dart';
import 'package:trasteos_express_frontend/features/services/presentation/cubit/trip_cubit.dart';
import 'package:trasteos_express_frontend/features/socket/data/socket_service.dart';

class MockDatasource extends Mock implements ServicesRemoteDatasource {}

class MockSocketService extends Mock implements SocketService {}

class MockGetCachedUser extends Mock implements GetCachedUserUseCase {}

Trip tripWith(String status) => Trip.fromJson({
      '_id': 's1',
      'status': status,
      'origin': {
        'type': 'Point',
        'coordinates': [-74.08, 4],
      },
      'destination': {
        'type': 'Point',
        'coordinates': [-74.07, 4.7],
      },
      'originAddress': 'A',
      'destinationAddress': 'B',
      'totalPrice': 120000,
      'driverId': 'd1',
      'driver': {'name': 'Ana', 'phone': '300'},
    });

class MockPhotosDatasource extends Mock implements PhotosRemoteDatasource {}

class MockMapsDatasource extends Mock implements MapsRemoteDatasource {}

UserEntity userWith(String id, {UserRole role = UserRole.driver}) => UserEntity(
      id: id,
      name: 'n',
      email: 'e',
      phone: 'p',
      role: role,
      isApproved: true,
      isActiveDriver: true,
    );

void main() {
  late MockDatasource datasource;
  late MockGetCachedUser getCachedUser;
  late MockMapsDatasource maps;
  late MockPhotosDatasource photos;
  late StreamController<Map<String, dynamic>> events;
  late StreamController<Map<String, dynamic>> locations;
  late StreamController<bool> connection;
  late TripCubit cubit;

  setUpAll(() => registerFallbackValue(ServiceStatus.created));

  setUp(() {
    datasource = MockDatasource();
    getCachedUser = MockGetCachedUser();
    maps = MockMapsDatasource();
    photos = MockPhotosDatasource();
    final socket = MockSocketService();
    events = StreamController.broadcast(sync: true);
    locations = StreamController.broadcast(sync: true);
    connection = StreamController.broadcast(sync: true);
    when(() => socket.serviceUpdatedStream).thenAnswer((_) => events.stream);
    when(() => socket.driverLocationStream).thenAnswer((_) => locations.stream);
    when(() => socket.connectionStateStream).thenAnswer((_) => connection.stream);
    when(() => datasource.getById('s1')).thenAnswer((_) async => tripWith('IN_TRANSIT'));
    when(() => getCachedUser()).thenAnswer((_) async => Right(userWith('d1')));
    cubit = TripCubit(
      serviceId: 's1',
      datasource: datasource,
      maps: maps,
      photos: photos,
      getCachedUser: getCachedUser,
      socketService: socket,
    );
  });

  tearDown(() => cubit.close());

  test('loads the real route, including integer coordinates', () async {
    await cubit.load();
    expect(cubit.state.trip!.origin, const LatLng(4, -74.08));
    expect(cubit.state.isDriver, isTrue);
  });

  test('the client is not treated as the driver', () async {
    when(() => getCachedUser()).thenAnswer((_) async => Right(userWith('client')));
    await cubit.load();
    expect(cubit.state.isDriver, isFalse);
  });

  test('an event without status keeps the current one and the driver data', () async {
    await cubit.load();
    events.add({'serviceId': 's1', 'event': 'driverAssigned'});
    expect(cubit.state.trip!.status, ServiceStatus.inTransit);
    expect(cubit.state.trip!.driver!['name'], 'Ana');
  });

  test('ignores events and positions of other services', () async {
    await cubit.load();
    events.add({'serviceId': 'other', 'status': 'COMPLETED'});
    locations.add({
      'serviceId': 'other',
      'coordinates': [-74, 4],
    });
    expect(cubit.state.trip!.status, ServiceStatus.inTransit);
    expect(cubit.state.driverLocation, isNull);
  });

  test('photos can be added at each end of the trip, up to six per side', () async {
    TripState at(String status, {int mine = 0, int theirs = 0, bool isDriver = true, String? completedAt}) => TripState(
          isDriver: isDriver,
          trip: Trip.fromJson({
            '_id': 's1',
            'status': status,
            'origin': {'coordinates': [-74, 4]},
            'destination': {'coordinates': [-74, 4]},
            'completedAt': completedAt,
            'photos': [
              for (var i = 0; i < mine + theirs; i++)
                {'id': '$i', 'stage': 'BEFORE', 'byDriver': (i < mine) == isDriver},
            ],
          }),
        );
    expect(at('DRIVER_ACCEPTED').canAddPhoto, isFalse);
    expect(at('LOADING', mine: 5, theirs: 6).canAddPhoto, isTrue);
    expect(at('LOADING', mine: 6).canAddPhoto, isFalse);
    expect(at('IN_TRANSIT').canAddPhoto, isFalse);
    expect(at('UNLOADING', mine: 6).canAddPhoto, isTrue);
    expect(at('COMPLETED', completedAt: DateTime.now().toIso8601String(), isDriver: false).canAddPhoto, isTrue);
    expect(at('COMPLETED', completedAt: '2026-01-01T00:00:00Z').canAddPhoto, isFalse);
  });

  test('shows a photo the other side just added', () async {
    await cubit.load();
    clearInteractions(datasource);
    events.add({'serviceId': 's1', 'status': 'IN_TRANSIT', 'event': 'photoAdded'});
    await pumpEventQueue();
    verify(() => datasource.getById('s1')).called(1);
  });

  group('arrival time', () {
    void moveTo(double lat) => locations.add({'serviceId': 's1', 'coordinates': [-74.07, lat]});
    int? minutesLeft() => cubit.state.arrivesAt == null
        ? null
        : (cubit.state.arrivesAt!.difference(DateTime.now()).inSeconds / 60).round();

    test('is asked for once in a while and forgotten when the driver heads elsewhere', () async {
      when(() => getCachedUser()).thenAnswer((_) async => Right(userWith('client')));
      when(() => maps.getDirections(any(), any(), any(), any())).thenAnswer((_) async => {'estimatedMinutes': 12});
      await cubit.load();
      moveTo(4.6);
      await pumpEventQueue();
      moveTo(4.61);
      await pumpEventQueue();
      expect(minutesLeft(), 12);
      verify(() => maps.getDirections(4.6, -74.07, 4.7, -74.07)).called(1);
      verifyNoMoreInteractions(maps);
      events.add({'serviceId': 's1', 'status': 'UNLOADING'});
      expect(minutesLeft(), isNull);
    });

    test('is worked out from the distance when there is no route', () async {
      when(() => getCachedUser()).thenAnswer((_) async => Right(userWith('client')));
      when(() => maps.getDirections(any(), any(), any(), any())).thenAnswer((_) async => null);
      await cubit.load();
      moveTo(4.6);
      await pumpEventQueue();
      expect(minutesLeft(), inInclusiveRange(30, 45));
    });

    test('is not asked for by the driver', () async {
      await cubit.load();
      moveTo(4.6);
      await pumpEventQueue();
      verifyZeroInteractions(maps);
    });
  });

  test('reloads after a reconnection', () async {
    connection.add(true);
    await pumpEventQueue();
    verify(() => datasource.getById('s1')).called(1);
    expect(cubit.state.trip, isNotNull);
  });

  test('the driver moves the trip one step', () async {
    when(() => datasource.updateStatus('s1', any())).thenAnswer((_) async {});
    await cubit.load();
    await cubit.advance();
    verify(() => datasource.updateStatus('s1', ServiceStatus.unloading)).called(1);
    expect(cubit.state.trip!.status, ServiceStatus.unloading);
  });

  test('a rejected step keeps the status and explains why', () async {
    final request = RequestOptions(path: '/');
    when(() => datasource.updateStatus('s1', any())).thenThrow(DioException(
      requestOptions: request,
      response: Response(requestOptions: request, statusCode: 409, data: {'message': 'Conflicto'}),
    ));
    await cubit.load();
    await cubit.advance();
    expect(cubit.state.trip!.status, ServiceStatus.inTransit);
    expect(cubit.state.error, 'Conflicto');
    expect(cubit.state.isUpdating, isFalse);
  });

  test('after a rejected step, the button waits for the newest reload', () async {
    await cubit.load();
    final older = Completer<Trip>();
    final newer = Completer<Trip>();
    final answers = [older.future, newer.future];
    when(() => datasource.getById('s1')).thenAnswer((_) => answers.removeAt(0));
    when(() => datasource.updateStatus('s1', any())).thenThrow(Exception('timeout'));
    final advancing = cubit.advance();
    await pumpEventQueue();
    connection.add(true);
    older.complete(tripWith('IN_TRANSIT'));
    await pumpEventQueue();
    expect(cubit.state.isUpdating, isTrue);

    newer.complete(tripWith('UNLOADING'));
    await advancing;
    expect(cubit.state.isUpdating, isFalse);
    expect(cubit.state.trip!.status, ServiceStatus.unloading);
  });

  test('a slow response does not undo a newer event', () async {
    await cubit.load();
    final stale = Completer<Trip>();
    final answers = [stale.future, Future.value(tripWith('UNLOADING'))];
    when(() => datasource.getById('s1')).thenAnswer((_) => answers.removeAt(0));
    final loading = cubit.load();
    events.add({'serviceId': 's1', 'status': 'UNLOADING'});
    stale.complete(tripWith('IN_TRANSIT'));
    await loading;
    expect(cubit.state.trip!.status, ServiceStatus.unloading);
  });

  test('shows the real status when the answer to a step is lost', () async {
    await cubit.load();
    when(() => datasource.updateStatus('s1', any())).thenThrow(Exception('timeout'));
    when(() => datasource.getById('s1')).thenAnswer((_) async => tripWith('UNLOADING'));
    await cubit.advance();
    expect(cubit.state.trip!.status, ServiceStatus.unloading);
    expect(cubit.state.isUpdating, isFalse);
    expect(cubit.state.error, isNotNull);
  });

  test('a refresh does not release a step still being sent', () async {
    final reply = Completer<void>();
    when(() => datasource.updateStatus('s1', any())).thenAnswer((_) => reply.future);
    await cubit.load();
    final advancing = cubit.advance();
    await cubit.load();
    expect(cubit.state.isUpdating, isTrue);
    reply.complete();
    await advancing;
    expect(cubit.state.isUpdating, isFalse);
  });

  group('cancelling', () {
    setUp(() {
      when(() => getCachedUser()).thenAnswer((_) async => Right(userWith('client')));
      when(() => datasource.getById('s1')).thenAnswer((_) async => tripWith('DRIVER_ACCEPTED'));
    });

    test('ends the trip', () async {
      when(() => datasource.cancel('s1')).thenAnswer((_) async {});
      await cubit.load();
      await cubit.cancel();
      verify(() => datasource.cancel('s1')).called(1);
      expect(cubit.state.trip!.status, ServiceStatus.cancelled);
      expect(cubit.state.isUpdating, isFalse);
    });

    test('too late: shows the real status and why', () async {
      final request = RequestOptions(path: '/');
      when(() => datasource.cancel('s1')).thenThrow(DioException(
        requestOptions: request,
        response: Response(requestOptions: request, statusCode: 409, data: {'message': 'La carga ya empezó'}),
      ));
      await cubit.load();
      when(() => datasource.getById('s1')).thenAnswer((_) async => tripWith('LOADING'));
      await cubit.cancel();
      expect(cubit.state.trip!.status, ServiceStatus.loading);
      expect(cubit.state.error, 'La carga ya empezó');
      expect(cubit.state.isUpdating, isFalse);
    });

    test('is not reported as failed when only the reply is lost', () async {
      when(() => datasource.cancel('s1')).thenThrow(Exception('timeout'));
      await cubit.load();
      when(() => datasource.getById('s1')).thenAnswer((_) async => tripWith('CANCELLED'));
      await cubit.cancel();
      expect(cubit.state.trip!.status, ServiceStatus.cancelled);
      expect(cubit.state.error, isNull);
    });

    test('a step answered late does not bring the trip back', () async {
      final reply = Completer<void>();
      when(() => datasource.updateStatus('s1', any())).thenAnswer((_) => reply.future);
      await cubit.load();
      final advancing = cubit.advance();
      events.add({'serviceId': 's1', 'status': 'CANCELLED', 'event': 'cancelledByClient'});
      reply.complete();
      await advancing;
      expect(cubit.state.trip!.status, ServiceStatus.cancelled);
      expect(cubit.state.isUpdating, isFalse);
    });

    test('a late event does not bring the trip back', () async {
      when(() => datasource.cancel('s1')).thenAnswer((_) async {});
      await cubit.load();
      await cubit.cancel();
      events.add({'serviceId': 's1', 'status': 'DRIVER_ACCEPTED', 'event': 'driverAccepted'});
      expect(cubit.state.trip!.status, ServiceStatus.cancelled);
    });
  });

  test('a move that is open again is reloaded, without its former driver', () async {
    when(() => datasource.getById('s1')).thenAnswer((_) async => tripWith('BOOKED'));
    await cubit.load();
    final open = Trip.fromJson({
      '_id': 's1',
      'status': 'SCHEDULED',
      'origin': {'coordinates': [-74.08, 4]},
      'destination': {'coordinates': [-74.07, 4.7]},
    });
    when(() => datasource.getById('s1')).thenAnswer((_) async => open);
    events.add({'serviceId': 's1', 'status': 'SCHEDULED'});
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.trip!.status, ServiceStatus.scheduled);
    expect(cubit.state.trip!.driver, isNull);
  });

  test('when the driver leaves, their data and position go with them', () async {
    when(() => datasource.getById('s1')).thenAnswer((_) async => tripWith('DRIVER_ACCEPTED'));
    await cubit.load();
    locations.add({'serviceId': 's1', 'coordinates': [-74.0, 4.5]});
    expect(cubit.state.driverLocation, isNotNull);
    when(() => datasource.getById('s1')).thenAnswer((_) async => Trip.fromJson({
          '_id': 's1',
          'status': 'SEARCHING_DRIVER',
          'origin': {'coordinates': [-74.08, 4]},
          'destination': {'coordinates': [-74.07, 4.7]},
        }));
    events.add({'serviceId': 's1', 'status': 'SEARCHING_DRIVER', 'event': 'driverCancelled'});
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.trip!.status, ServiceStatus.searchingDriver);
    expect(cubit.state.trip!.driver, isNull);
    expect(cubit.state.driverLocation, isNull);
  });

  test('a payment confirmed after the end is still shown', () async {
    when(() => datasource.getById('s1')).thenAnswer((_) async => tripWith('COMPLETED'));
    await cubit.load();
    clearInteractions(datasource);
    events.add({'serviceId': 's1', 'status': 'COMPLETED', 'event': 'paymentReceived'});
    await Future<void>.delayed(Duration.zero);
    verify(() => datasource.getById('s1')).called(1);
  });

  test('driver steps lead from assignment to completion', () {
    final path = <ServiceStatus>[];
    for (ServiceStatus? s = ServiceStatus.driverAssigned; s != null; s = s.nextForDriver) {
      path.add(s);
      expect(s.driverActionLabel == null, s.nextForDriver == null);
    }
    expect(path.last, ServiceStatus.completed);
    expect(path, hasLength(7));
  });

  test('an admin cancels by status, not as the client', () async {
    when(() => getCachedUser()).thenAnswer((_) async => Right(userWith('a1', role: UserRole.admin)));
    when(() => datasource.updateStatus('s1', ServiceStatus.cancelled)).thenAnswer((_) async {});
    await cubit.load();
    await cubit.cancel();
    verify(() => datasource.updateStatus('s1', ServiceStatus.cancelled)).called(1);
    verifyNever(() => datasource.cancel(any()));
  });
}

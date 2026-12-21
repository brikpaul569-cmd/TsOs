import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:trasteos_express_frontend/core/config/app_constants.dart';
import 'package:trasteos_express_frontend/features/socket/data/socket_service.dart';

class FakeSocket extends Fake implements io.Socket {
  final handlers = <String, dynamic Function(dynamic)>{};
  final emitted = <(String, dynamic)>[];
  bool disposed = false;

  @override
  bool connected = false;

  /// False once the server closes or rejects the connection.
  @override
  bool active = true;

  @override
  Function() on(String event, dynamic Function(dynamic) handler) {
    handlers[event] = handler;
    return () {};
  }

  @override
  void emit(String event, [dynamic data]) => emitted.add((event, data));

  @override
  io.Socket connect() => this;

  @override
  void dispose() => disposed = true;

  void goOnline() {
    connected = true;
    handlers['connect']!(null);
  }

  void goOffline() {
    connected = false;
    handlers['disconnect']!(null);
  }
}

void main() {
  late List<FakeSocket> sockets;
  late SocketService service;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({AppConstants.jwtStorageKey: 'token'});
    sockets = [];
    service = SocketService(
      storage: const FlutterSecureStorage(),
      socketFactory: (_, _) {
        sockets.add(FakeSocket());
        return sockets.last;
      },
    );
  });

  tearDown(() => service.dispose());

  test('joins rooms requested before the connection was up', () async {
    await service.connect();
    service.joinService('s1');
    service.joinDriver('d1');
    expect(sockets.single.emitted, isEmpty);

    sockets.single.goOnline();
    expect(sockets.single.emitted, [('joinService', 's1'), ('joinDriver', 'd1')]);
  });

  test('joins its rooms again after a reconnection', () async {
    await service.connect();
    sockets.single.goOnline();
    service.joinService('s1');
    sockets.single.emitted.clear();

    sockets.single
      ..goOffline()
      ..goOnline();
    expect(sockets.single.emitted, [('joinService', 's1')]);
  });

  test('opens one connection for simultaneous callers', () async {
    await Future.wait([service.connect(), service.connect()]);
    expect(sockets, hasLength(1));
  });

  test('logout closes the connection and forgets the previous user', () async {
    await service.connect();
    sockets.single.goOnline();
    service.joinDriver('d1');
    service.disconnect();
    expect(sockets.first.disposed, isTrue);

    await service.connect();
    sockets.last.goOnline();
    expect(sockets, hasLength(2));
    expect(sockets.last.emitted, isEmpty);
  });

  test('replaces a connection closed by the server and joins its rooms', () async {
    await service.connect();
    sockets.single.goOnline();
    service.joinService('s1');
    sockets.single
      ..active = false
      ..goOffline();

    await service.connect();
    sockets.last.goOnline();
    expect(sockets, hasLength(2));
    expect(sockets.first.disposed, isTrue);
    expect(sockets.last.emitted, [('joinService', 's1')]);
  });

  test('logout cancels a connection still being opened', () async {
    final connecting = service.connect();
    service.disconnect();
    await connecting;
    expect(sockets, isEmpty);
  });

  test('does not connect without a session, and says so', () async {
    FlutterSecureStorage.setMockInitialValues({});
    expectLater(service.connectionStateStream, emits(false));
    await service.connect();
    expect(sockets, isEmpty);
  });
}

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../../../core/config/app_constants.dart';

typedef SocketFactory = io.Socket Function(String url, Map<String, dynamic> options);

/// Single WebSocket connection to the backend, shared by the whole app.
///
/// The server forgets room membership when a connection drops, so the wanted
/// rooms are remembered here and joined on every connect, including reconnects.
class SocketService {
  static const _statusEvents = [
    'driverAssigned',
    'driverAccepted',
    'driverArrived',
    'loadingStarted',
    'inTransit',
    'unloadingStarted',
    'serviceCompleted',
    'service:batchExpanded',
    'service:noDriversAvailable',
    'service:canceledByTimeout',
  ];
  static const _offerEvents = [
    'driver:offerReceived',
    'driver:offerExpired',
    'driver:offerTaken',
  ];

  final FlutterSecureStorage _storage;
  final SocketFactory _createSocket;
  io.Socket? _socket;

  /// Changes on every [disconnect], so a [connect] still in progress knows it is obsolete.
  int _session = 0;

  final Set<String> _serviceRooms = {};
  String? _driverRoom;

  final _serviceUpdatedController = StreamController<Map<String, dynamic>>.broadcast();
  final _driverLocationController = StreamController<Map<String, dynamic>>.broadcast();
  final _driverOfferController = StreamController<Map<String, dynamic>>.broadcast();
  final _connectionStateController = StreamController<bool>.broadcast();

  SocketService({required FlutterSecureStorage storage, SocketFactory? socketFactory})
      : _storage = storage,
        _createSocket = socketFactory ?? ((url, options) => io.io(url, options));

  Stream<Map<String, dynamic>> get serviceUpdatedStream => _serviceUpdatedController.stream;
  Stream<Map<String, dynamic>> get driverLocationStream => _driverLocationController.stream;
  Stream<Map<String, dynamic>> get driverOfferStream => _driverOfferController.stream;
  Stream<bool> get connectionStateStream => _connectionStateController.stream;

  bool get isConnected => _socket?.connected ?? false;

  /// Opens the connection if there is none. Safe to call repeatedly.
  Future<void> connect() async {
    // Inactive means the server closed or rejected it: the library will not retry on its own.
    if (_socket?.active ?? false) return;
    final session = _session;
    final token = await _storage.read(key: AppConstants.jwtStorageKey);
    // Checked again: another caller may have connected, or the user logged out, during the await.
    if (session != _session || (_socket?.active ?? false)) return;
    if (token == null) {
      _connectionStateController.add(false);
      return;
    }
    _socket?.dispose();

    final socket = _socket = _createSocket(
      AppConstants.socketUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          // Without it the library reuses the previous user's connection and token.
          .enableForceNew()
          .setAuth({'token': token})
          .enableReconnection()
          .setReconnectionDelay(2000)
          .setReconnectionDelayMax(10000)
          .build(),
    );

    socket.on('connect', (_) {
      _joinRooms();
      _connectionStateController.add(true);
    });
    socket.on('disconnect', (_) => _connectionStateController.add(false));
    socket.on('connect_error', (error) {
      if (kDebugMode) debugPrint('[Socket] Connect error: $error');
      _connectionStateController.add(false);
    });

    socket.on('serviceUpdated', (data) => _forward(_serviceUpdatedController, data));
    socket.on('driverLocation', (data) => _forward(_driverLocationController, data));
    for (final event in _statusEvents) {
      socket.on(event, (data) => _forward(_serviceUpdatedController, data, event));
    }
    for (final event in _offerEvents) {
      socket.on(event, (data) => _forward(_driverOfferController, data, event));
    }

    socket.connect();
  }

  void _forward(StreamController<Map<String, dynamic>> target, dynamic data, [String? event]) {
    if (data is! Map) return;
    target.add({...Map<String, dynamic>.from(data), if (event != null) 'event': event});
  }

  void _joinRooms() {
    for (final id in _serviceRooms) {
      _socket?.emit('joinService', id);
    }
    if (_driverRoom != null) _socket?.emit('joinDriver', _driverRoom);
  }

  /// Subscribes to a service now, or as soon as the connection is up.
  void joinService(String serviceId) {
    _serviceRooms.add(serviceId);
    if (isConnected) _socket!.emit('joinService', serviceId);
  }

  /// Subscribes to a driver's offers now, or as soon as the connection is up.
  void joinDriver(String driverId) {
    _driverRoom = driverId;
    if (isConnected) _socket!.emit('joinDriver', driverId);
  }

  /// Closes the connection and forgets its rooms. Must run on logout.
  void disconnect() {
    _session++;
    _serviceRooms.clear();
    _driverRoom = null;
    _socket?.dispose();
    _socket = null;
    _connectionStateController.add(false);
  }

  void dispose() {
    disconnect();
    _serviceUpdatedController.close();
    _driverLocationController.close();
    _driverOfferController.close();
    _connectionStateController.close();
  }
}

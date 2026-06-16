import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../core/config/app_constants.dart';

/// Servicio encargado de conectar por WebSockets a NestJS
/// y transmitir los eventos en vivo del trasteo.
class SocketService {
  final FlutterSecureStorage _storage;
  io.Socket? _socket;

  // StreamControllers para canalizar los eventos del socket hacia la UI
  final _serviceUpdatedController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _driverLocationController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _driverOfferController =
      StreamController<Map<String, dynamic>>.broadcast();
  final _connectionStateController = StreamController<bool>.broadcast();

  SocketService({required FlutterSecureStorage storage}) : _storage = storage;

  // Getters para exponer streams reactivos
  Stream<Map<String, dynamic>> get serviceUpdatedStream =>
      _serviceUpdatedController.stream;
  Stream<Map<String, dynamic>> get driverLocationStream =>
      _driverLocationController.stream;
  Stream<Map<String, dynamic>> get driverOfferStream =>
      _driverOfferController.stream;
  Stream<bool> get connectionStateStream => _connectionStateController.stream;

  bool get isConnected => _socket?.connected ?? false;

  /// Conecta al servidor WebSocket pasando el token JWT en las cabeceras (headers / auth).
  Future<void> connect() async {
    if (_socket != null && _socket!.connected) return;

    final token = await _storage.read(key: AppConstants.jwtStorageKey);

    _socket = io.io(
      AppConstants.socketUrl,
      io.OptionBuilder()
          .setTransports(['websocket']) // Forzar transporte WebSocket
          .disableAutoConnect()
          .setAuth({'token': token}) // Mandar JWT en handshake
          .setExtraHeaders({'Authorization': 'Bearer $token'})
          // ponytail: reconexión explícita ante cold starts de Render free tier.
          // ceiling: intentos infinitos; limitar con .setReconnectionAttempts(N) si se prefiere.
          .enableReconnection()
          .setReconnectionDelay(2000)
          .setReconnectionDelayMax(10000)
          .build(),
    );

    _socket!.onConnect((_) {
      if (kDebugMode) debugPrint('[Socket] Connected to server successfully');
      _connectionStateController.add(true);
    });

    _socket!.onDisconnect((_) {
      if (kDebugMode) debugPrint('[Socket] Disconnected from server');
      _connectionStateController.add(false);
    });

    _socket!.onConnectError((err) {
      if (kDebugMode) debugPrint('[Socket] Connect error: $err');
      _connectionStateController.add(false);
    });

    // ── Escuchar eventos de actualización de estados ──
    _socket!.on('serviceUpdated', (data) {
      if (kDebugMode) debugPrint('[Socket] Event serviceUpdated: $data');
      _serviceUpdatedController.add(Map<String, dynamic>.from(data));
    });

    _socket!.on('driverLocation', (data) {
      if (kDebugMode) debugPrint('[Socket] Event driverLocation: $data');
      _driverLocationController.add(Map<String, dynamic>.from(data));
    });

    // Soportar también eventos legacy/directos mapeados en backend
    final granularStatusEvents = [
      'service:created',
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

    for (final event in granularStatusEvents) {
      _socket!.on(event, (data) {
        if (kDebugMode) debugPrint('[Socket] Granular event $event: $data');
        _serviceUpdatedController.add({
          'event': event,
          ...Map<String, dynamic>.from(data),
        });
      });
    }

    // ── Escuchar eventos de ofertas (Conductor) ──
    final offerEvents = [
      'driver:offerReceived',
      'driver:offerExpired',
      'driver:offerTaken',
    ];

    for (final event in offerEvents) {
      _socket!.on(event, (data) {
        if (kDebugMode) debugPrint('[Socket] Offer event $event: $data');
        _driverOfferController.add({
          'event': event,
          ...Map<String, dynamic>.from(data),
        });
      });
    }

    _socket!.connect();
  }

  /// Une la sesión WebSocket del cliente a la sala del servicio correspondiente.
  void joinService(String serviceId) {
    if (_socket != null && _socket!.connected) {
      if (kDebugMode) debugPrint('[Socket] Joining service room: $serviceId');
      _socket!.emit('joinService', serviceId);
    }
  }

  /// Une la sesión WebSocket a la sala del conductor para recibir ofertas.
  void joinDriver(String driverId) {
    if (_socket != null && _socket!.connected) {
      if (kDebugMode) debugPrint('[Socket] Joining driver room: $driverId');
      _socket!.emit('joinDriver', driverId);
    }
  }

  /// Desconecta el Socket y libera recursos.
  void disconnect() {
    _socket?.disconnect();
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

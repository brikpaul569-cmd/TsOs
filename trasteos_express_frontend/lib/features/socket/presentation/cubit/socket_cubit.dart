import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/socket_service.dart';

// States
abstract class SocketState extends Equatable {
  const SocketState();
  @override
  List<Object?> get props => [];
}

class SocketDisconnected extends SocketState {}

class SocketConnecting extends SocketState {}

class SocketConnected extends SocketState {
  final Map<String, dynamic>? lastServiceUpdate;
  final Map<String, dynamic>? lastDriverLocation;
  final Map<String, dynamic>? lastDriverOffer;

  const SocketConnected({
    this.lastServiceUpdate,
    this.lastDriverLocation,
    this.lastDriverOffer,
  });

  SocketConnected copyWith({
    Map<String, dynamic>? lastServiceUpdate,
    Map<String, dynamic>? lastDriverLocation,
    Map<String, dynamic>? lastDriverOffer,
  }) {
    return SocketConnected(
      lastServiceUpdate: lastServiceUpdate ?? this.lastServiceUpdate,
      lastDriverLocation: lastDriverLocation ?? this.lastDriverLocation,
      lastDriverOffer: lastDriverOffer ?? this.lastDriverOffer,
    );
  }

  @override
  List<Object?> get props => [lastServiceUpdate, lastDriverLocation, lastDriverOffer];
}

// Cubit
class SocketCubit extends Cubit<SocketState> {
  final SocketService socketService;
  StreamSubscription? _connectionSub;
  StreamSubscription? _updateSub;
  StreamSubscription? _locationSub;
  StreamSubscription? _offerSub;

  SocketCubit({required this.socketService}) : super(SocketDisconnected()) {
    _connectionSub = socketService.connectionStateStream.listen((connected) {
      if (connected) {
        emit(const SocketConnected());
      } else {
        emit(SocketDisconnected());
      }
    });

    _updateSub = socketService.serviceUpdatedStream.listen((update) {
      if (state is SocketConnected) {
        emit((state as SocketConnected).copyWith(lastServiceUpdate: update));
      }
    });

    _locationSub = socketService.driverLocationStream.listen((location) {
      if (state is SocketConnected) {
        emit((state as SocketConnected).copyWith(lastDriverLocation: location));
      }
    });

    _offerSub = socketService.driverOfferStream.listen((offer) {
      if (state is SocketConnected) {
        emit((state as SocketConnected).copyWith(lastDriverOffer: offer));
      }
    });
  }

  Future<void> connectAndJoin(String serviceId) async {
    await _connect();
    socketService.joinService(serviceId);
  }

  Future<void> connectAndJoinDriver(String driverId) async {
    await _connect();
    socketService.joinDriver(driverId);
  }

  Future<void> _connect() async {
    // The connection is shared: if another screen opened it, no event will arrive.
    if (socketService.isConnected) {
      if (state is! SocketConnected) emit(const SocketConnected());
      return;
    }
    emit(SocketConnecting());
    await socketService.connect();
  }

  void disconnect() {
    socketService.disconnect();
    emit(SocketDisconnected());
  }

  @override
  Future<void> close() {
    _connectionSub?.cancel();
    _updateSub?.cancel();
    _locationSub?.cancel();
    _offerSub?.cancel();
    return super.close();
  }
}

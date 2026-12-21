import 'dart:async';
import 'dart:math';
import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../data/datasources/maps_remote_datasource.dart';

class MapState extends Equatable {
  final List<Map<String, dynamic>> suggestions;

  /// Field the [suggestions] belong to: pickup when true, delivery when false.
  final bool suggestionsForOrigin;
  final Set<Polyline> polylines;
  final Set<Marker> markers;
  final LatLng? origin;
  final LatLng? destination;
  final LatLngBounds? bounds;
  final bool isLoading;
  final String? originAddress;
  final String? destinationAddress;

  const MapState({
    this.suggestions = const [],
    this.suggestionsForOrigin = true,
    this.polylines = const {},
    this.markers = const {},
    this.origin,
    this.destination,
    this.bounds,
    this.isLoading = false,
    this.originAddress,
    this.destinationAddress,
  });

  MapState copyWith({
    List<Map<String, dynamic>>? suggestions,
    bool? suggestionsForOrigin,
    Set<Polyline>? polylines,
    Set<Marker>? markers,
    LatLng? origin,
    LatLng? destination,
    LatLngBounds? bounds,
    bool? isLoading,
    String? originAddress,
    String? destinationAddress,
  }) {
    return MapState(
      suggestions: suggestions ?? this.suggestions,
      suggestionsForOrigin: suggestionsForOrigin ?? this.suggestionsForOrigin,
      polylines: polylines ?? this.polylines,
      markers: markers ?? this.markers,
      origin: origin ?? this.origin,
      destination: destination ?? this.destination,
      bounds: bounds ?? this.bounds,
      isLoading: isLoading ?? this.isLoading,
      originAddress: originAddress ?? this.originAddress,
      destinationAddress: destinationAddress ?? this.destinationAddress,
    );
  }

  @override
  List<Object?> get props => [
        suggestions,
        suggestionsForOrigin,
        polylines,
        markers,
        origin,
        destination,
        bounds,
        isLoading,
        originAddress,
        destinationAddress,
      ];
}

class MapCubit extends Cubit<MapState> {
  final MapsRemoteDatasource mapsDatasource;
  Timer? _debounce;
  GoogleMapController? _mapController;

  MapCubit({required this.mapsDatasource}) : super(const MapState());

  void attachMapController(GoogleMapController controller) {
    _mapController = controller;
    _fitCameraToContent();
  }

  void detachMapController() {
    _mapController?.dispose();
    _mapController = null;
  }

  void onSearchTextChanged(String query, {required bool isOrigin}) {
    if (_debounce?.isActive ?? false) _debounce?.cancel();

    _debounce = Timer(const Duration(milliseconds: 500), () async {
      if (query.length < 3) {
        emit(state.copyWith(suggestions: []));
        return;
      }

      final results = await mapsDatasource.getAutocomplete(query);
      if (isClosed) return;
      emit(state.copyWith(suggestions: results, suggestionsForOrigin: isOrigin));
    });
  }

  /// Returns false if the place could not be resolved, leaving the previous choice in place.
  Future<bool> selectSuggestion(
    Map<String, dynamic> suggestion, {
    bool isOrigin = true,
  }) async {
    final placeId = suggestion['placeId'];
    if (placeId == null) return false;

    emit(state.copyWith(isLoading: true, suggestions: []));

    final details = await mapsDatasource.getPlaceDetails(placeId);
    if (isClosed) return true;
    final found = details != null && details['location'] != null;
    if (details != null && details['location'] != null) {
      final latLng = LatLng(
        (details['location']['lat'] as num).toDouble(),
        (details['location']['lng'] as num).toDouble(),
      );

      final newMarkers = Set<Marker>.from(state.markers);
      newMarkers.removeWhere(
        (m) => m.markerId.value == (isOrigin ? 'origin' : 'destination'),
      );
      newMarkers.add(
        Marker(
          markerId: MarkerId(isOrigin ? 'origin' : 'destination'),
          position: latLng,
          infoWindow: InfoWindow(title: isOrigin ? 'Recogida' : 'Entrega'),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            isOrigin ? BitmapDescriptor.hueAzure : BitmapDescriptor.hueRed,
          ),
        ),
      );

      final nextOrigin = isOrigin ? latLng : state.origin;
      final nextDestination = !isOrigin ? latLng : state.destination;
      final description = suggestion['description'] as String? ?? suggestion['mainText'] as String? ?? '';
      final nextOriginAddress = isOrigin ? description : state.originAddress;
      final nextDestinationAddress = !isOrigin ? description : state.destinationAddress;

      emit(
        state.copyWith(
          origin: nextOrigin,
          destination: nextDestination,
          originAddress: nextOriginAddress,
          destinationAddress: nextDestinationAddress,
          markers: newMarkers,
        ),
      );

      if (nextOrigin != null && nextDestination != null) {
        await _getRoute(nextOrigin, nextDestination);
      } else {
        _fitCameraToContent();
      }
    }

    if (!isClosed) emit(state.copyWith(isLoading: false));
    return found;
  }

  Future<void> _getRoute(LatLng origin, LatLng destination) async {
    final data = await mapsDatasource.getDirections(
      origin.latitude,
      origin.longitude,
      destination.latitude,
      destination.longitude,
    );
    if (isClosed) return;

    if (data != null && data['polyline'] != null) {
      final polylineCoordinates = _decodePolyline(data['polyline'] as String);
      final polyline = Polyline(
        polylineId: const PolylineId('route'),
        color: const Color(0xFF2196F3),
        width: 5,
        points: polylineCoordinates,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      );

      final bounds = _calculateBounds(origin, destination);
      emit(state.copyWith(polylines: {polyline}, bounds: bounds));
      _fitCameraToContent();
    }
  }

  LatLngBounds? _calculateBounds(LatLng? o, LatLng? d) {
    if (o == null || d == null) return null;
    return LatLngBounds(
      southwest: LatLng(min(o.latitude, d.latitude), min(o.longitude, d.longitude)),
      northeast: LatLng(max(o.latitude, d.latitude), max(o.longitude, d.longitude)),
    );
  }

  void _fitCameraToContent() {
    final bounds = state.bounds ??
        (state.origin != null && state.destination != null
            ? _calculateBounds(state.origin, state.destination)
            : null);

    if (_mapController != null && bounds != null) {
      _mapController!.animateCamera(CameraUpdate.newLatLngBounds(bounds, 72));
      return;
    }

    if (_mapController != null && state.origin != null) {
      _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(state.origin!, 14),
      );
    }
  }

  List<LatLng> _decodePolyline(String encoded) {
    final points = <LatLng>[];
    var index = 0;
    var lat = 0;
    var lng = 0;

    while (index < encoded.length) {
      var shift = 0;
      var result = 0;
      int byte;
      do {
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20);
      final deltaLat = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lat += deltaLat;

      shift = 0;
      result = 0;
      do {
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20);
      final deltaLng = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lng += deltaLng;

      points.add(LatLng(lat / 1e5, lng / 1e5));
    }

    return points;
  }

  void clearSuggestions() {
    emit(state.copyWith(suggestions: []));
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    _mapController?.dispose();
    _mapController = null;
    return super.close();
  }
}

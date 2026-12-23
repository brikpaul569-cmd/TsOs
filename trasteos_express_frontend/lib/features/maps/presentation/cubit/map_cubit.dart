import 'dart:async';
import 'dart:math';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../data/datasources/maps_remote_datasource.dart';
import '../route_line.dart';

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
      await selectPlace(
        LatLng(
          (details['location']['lat'] as num).toDouble(),
          (details['location']['lng'] as num).toDouble(),
        ),
        suggestion['description'] as String? ?? suggestion['mainText'] as String? ?? '',
        isOrigin: isOrigin,
      );
    }

    if (!isClosed) emit(state.copyWith(isLoading: false));
    return found;
  }

  Future<void> selectPlace(LatLng latLng, String description, {required bool isOrigin}) async {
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

  Future<void> _getRoute(LatLng origin, LatLng destination) async {
    final data = await mapsDatasource.getDirections(
      origin.latitude,
      origin.longitude,
      destination.latitude,
      destination.longitude,
    );
    if (isClosed) return;

    if (data != null && data['polyline'] != null) {
      final polyline = routeLine(data['polyline'] as String);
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

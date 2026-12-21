import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../../../core/di/injection_container.dart';
import '../../data/datasources/maps_remote_datasource.dart';
import '../map_pins.dart';
import '../map_style.dart';
import '../route_line.dart';

class TrackingMapWidget extends StatefulWidget {
  final LatLng origin;
  final LatLng destination;
  final LatLng? driverLocation;

  const TrackingMapWidget({
    super.key,
    required this.origin,
    required this.destination,
    this.driverLocation,
  });

  @override
  State<TrackingMapWidget> createState() => _TrackingMapWidgetState();
}

class _TrackingMapWidgetState extends State<TrackingMapWidget> {
  GoogleMapController? _mapController;
  Map<String, BitmapDescriptor> _pins = const {};
  Polyline? _route;

  @override
  void initState() {
    super.initState();
    _loadRoute();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pins.isNotEmpty) return;
    loadMapPins(MediaQuery.devicePixelRatioOf(context)).then((pins) {
      if (mounted) setState(() => _pins = pins);
    });
  }

  /// The trip is still usable without the line, so a failure is ignored.
  Future<void> _loadRoute() async {
    try {
      final data = await sl<MapsRemoteDatasource>().getDirections(
        widget.origin.latitude,
        widget.origin.longitude,
        widget.destination.latitude,
        widget.destination.longitude,
      );
      final points = data?['polyline'];
      if (points is! String) return;
      final route = routeLine(points);
      if (mounted) setState(() => _route = route);
    } catch (e) {
      debugPrint('[Map] route not shown: ${e.runtimeType}');
    }
  }

  @override
  void didUpdateWidget(covariant TrackingMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.driverLocation != null && 
        widget.driverLocation != oldWidget.driverLocation) {
      _animateToLocation(widget.driverLocation!);
    }
  }

  void _animateToLocation(LatLng pos) {
    _mapController?.animateCamera(
      CameraUpdate.newLatLng(pos),
    );
  }

  @override
  Widget build(BuildContext context) {
    final markers = <Marker>{
      Marker(
        markerId: const MarkerId('origin'),
        position: widget.origin,
        infoWindow: const InfoWindow(title: 'Recogida'),
      ),
      Marker(
        markerId: const MarkerId('destination'),
        position: widget.destination,
        infoWindow: const InfoWindow(title: 'Entrega'),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
      ),
    };

    if (widget.driverLocation != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('driver'),
          position: widget.driverLocation!,
          infoWindow: const InfoWindow(title: 'Conductor'),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
        ),
      );
    }

    return GoogleMap(
      style: mapStyle,
      initialCameraPosition: CameraPosition(
        target: widget.driverLocation ?? widget.origin,
        zoom: 14.0,
      ),
      markers: withPins(markers, _pins),
      polylines: {if (_route != null) _route!},
      // About the height of the closed status panel, so it does not cover the route.
      padding: const EdgeInsets.only(bottom: 220),
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      onMapCreated: (controller) {
        _mapController = controller;
        final bounds = LatLngBounds(
          southwest: LatLng(
            widget.origin.latitude < widget.destination.latitude
                ? widget.origin.latitude
                : widget.destination.latitude,
            widget.origin.longitude < widget.destination.longitude
                ? widget.origin.longitude
                : widget.destination.longitude,
          ),
          northeast: LatLng(
            widget.origin.latitude > widget.destination.latitude
                ? widget.origin.latitude
                : widget.destination.latitude,
            widget.origin.longitude > widget.destination.longitude
                ? widget.origin.longitude
                : widget.destination.longitude,
          ),
        );
        _mapController?.animateCamera(CameraUpdate.newLatLngBounds(bounds, 70));
      },
    );
  }

  @override
  void dispose() {
    _mapController?.dispose();
    _mapController = null;
    super.dispose();
  }
}

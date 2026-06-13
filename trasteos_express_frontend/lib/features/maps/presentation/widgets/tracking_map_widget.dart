import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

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
  BitmapDescriptor? _driverIcon;

  @override
  void initState() {
    super.initState();
    _loadCustomMarker();
  }

  Future<void> _loadCustomMarker() async {
    try {
      // Creamos un marcador por defecto o cargamos un Asset si existe
      _driverIcon = BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
    } catch (_) {}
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
        infoWindow: const InfoWindow(title: 'Origen del Trasteo'),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
      ),
      Marker(
        markerId: const MarkerId('destination'),
        position: widget.destination,
        infoWindow: const InfoWindow(title: 'Destino del Trasteo'),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
      ),
    };

    if (widget.driverLocation != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('driver'),
          position: widget.driverLocation!,
          infoWindow: const InfoWindow(title: 'Conductor / Furgón'),
          icon: _driverIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
          rotation: 0.0, // Rotar según dirección de ser necesario
        ),
      );
    }

    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: widget.driverLocation ?? widget.origin,
        zoom: 14.0,
      ),
      markers: markers,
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

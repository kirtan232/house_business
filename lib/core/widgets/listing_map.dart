import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../models/listing.dart';

// Small map with a pin on the home. Lite mode draws a still picture of the map,
// which is much lighter than a full map inside a scrolling page.
class ListingMap extends StatelessWidget {
  const ListingMap({super.key, required this.location, required this.onTap});

  final ListingLocation location;
  final VoidCallback onTap; // opens Google Maps

  // Maps can't run inside widget tests, so tests show a plain box instead.
  static bool useSimpleMapForTests = false;

  @override
  Widget build(BuildContext context) {
    final spot = LatLng(location.lat, location.lng);
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 180,
        child: useSimpleMapForTests
            ? const ColoredBox(color: Colors.black12, child: Center(child: Text('Map')))
            : GoogleMap(
                liteModeEnabled: true,
                initialCameraPosition: CameraPosition(target: spot, zoom: 14),
                markers: {Marker(markerId: const MarkerId('home'), position: spot)},
                onTap: (_) => onTap(),
                zoomControlsEnabled: false,
                mapToolbarEnabled: false,
                myLocationButtonEnabled: false,
              ),
      ),
    );
  }
}

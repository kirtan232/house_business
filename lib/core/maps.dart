import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/listing.dart';

// Link that opens the home in the Google Maps app, or in the browser if Maps isn't installed.
// Uses the exact map spot when there is one, otherwise searches the address.
Uri googleMapsUrl(Listing listing) {
  final spot = listing.location;
  final query = spot != null ? '${spot.lat},${spot.lng}' : listing.fullAddress;
  return Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': query});
}

// Opens a link outside the app. A provider so tests can check the link without opening anything.
final openUrlProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

import 'dart:math';

import '../models/listing.dart';

// Similar Homes: scores how alike two homes are (0 to 100) and picks the top 3.
// Each part is between 0 and 1, then they are added up with these weights.
const _weights = {
  'location': 0.30,
  'price': 0.25,
  'size': 0.15,
  'rooms': 0.15,
  'type': 0.10,
  'age': 0.05,
};

class SimilarHome {
  const SimilarHome(this.listing, this.score, this.reasons);
  final Listing listing;
  final int score; // 0 to 100
  final List<String> reasons; // short reasons to show the buyer, like "Same ZIP"
}

// Straight line distance in km between two map spots.
double distanceKm(ListingLocation a, ListingLocation b) {
  const earthKm = 6371.0;
  double rad(double deg) => deg * pi / 180;
  final dLat = rad(b.lat - a.lat);
  final dLng = rad(b.lng - a.lng);
  final h = pow(sin(dLat / 2), 2) + cos(rad(a.lat)) * cos(rad(b.lat)) * pow(sin(dLng / 2), 2);
  return 2 * earthKm * asin(sqrt(h));
}

// 1 when the same, going down to 0 when they are "far" apart.
double _closeness(num a, num b, num far) => max(0.0, 1 - (a - b).abs() / far);

double _locationPart(Listing a, Listing b) {
  if (a.location != null && b.location != null) {
    return _closeness(distanceKm(a.location!, b.location!), 0, 10); // 0 at 10 km away
  }
  // No map spot, so use the ZIP and city instead.
  if (a.zip == b.zip) return 0.8;
  if (a.city == b.city) return 0.6;
  return 0;
}

double _typePart(HomeType a, HomeType b) {
  if (a == b) return 1;
  bool house(HomeType t) => t == HomeType.house || t == HomeType.townhouse;
  return house(a) == house(b) ? 0.5 : 0; // house vs townhouse, or condo vs apartment
}

// How alike two homes are, 0 to 1. Missing sq ft or year counts as "not sure" (0.5).
double similarity(Listing a, Listing b) {
  final parts = {
    'location': _locationPart(a, b),
    'price': _closeness(a.price, b.price, a.price * 0.5), // 0 when 50% apart
    'size': a.sqft != null && b.sqft != null ? _closeness(a.sqft!, b.sqft!, a.sqft! * 0.5) : 0.5,
    'rooms': _closeness((a.beds - b.beds).abs() + (a.baths - b.baths).abs(), 0, 4),
    'type': _typePart(a.type, b.type),
    'age': a.yearBuilt != null && b.yearBuilt != null ? _closeness(a.yearBuilt!, b.yearBuilt!, 50) : 0.5,
  };
  return parts.entries.fold(0.0, (sum, p) => sum + _weights[p.key]! * p.value);
}

List<String> _reasons(Listing a, Listing b) => [
      if (a.location != null && b.location != null && distanceKm(a.location!, b.location!) < 3)
        'Under 3 km away'
      else if (a.zip == b.zip)
        'Same ZIP'
      else if (a.city == b.city)
        'Same city',
      if ((a.price - b.price).abs() <= a.price * 0.1) 'Similar price',
      if (a.beds == b.beds) 'Same beds',
      if (a.type == b.type) 'Same type',
    ];

// The most similar published homes, best first.
List<SimilarHome> findSimilar(Listing target, List<Listing> all, {int count = 3}) {
  final scored = [
    for (final other in all)
      if (other.id != target.id && other.isPublished)
        SimilarHome(other, (similarity(target, other) * 100).round(), _reasons(target, other)),
  ]..sort((a, b) => b.score.compareTo(a.score));
  return scored.take(count).toList();
}

// Compares the price per sq ft with the similar homes, like "Priced about 8% below similar homes".
// Null when there isn't enough sq ft info to say.
String? priceInsight(Listing target, List<SimilarHome> similar) {
  final others = similar.map((s) => s.listing).where((l) => l.sqft != null && l.sqft! > 0).toList();
  if (target.sqft == null || target.sqft == 0 || others.length < 2) return null;
  final mine = target.price / target.sqft!;
  final theirs = others.map((l) => l.price / l.sqft!).reduce((a, b) => a + b) / others.length;
  final percent = ((mine - theirs) / theirs * 100).round();
  if (percent.abs() < 3) return 'Priced about the same as similar homes (per sq ft).';
  return 'Priced about ${percent.abs()}% ${percent > 0 ? 'above' : 'below'} similar homes (per sq ft).';
}

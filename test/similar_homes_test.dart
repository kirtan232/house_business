import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:house_business/core/similar_homes.dart';
import 'package:house_business/models/listing.dart';

// The 60 sample homes from seed/homes.json, as app listings.
List<Listing> loadSampleHomes() {
  final raw = jsonDecode(File('seed/homes.json').readAsStringSync()) as List;
  return [
    for (final h in raw.cast<Map<String, dynamic>>())
      Listing.fromMap(h['id'] as String, {
        ...h,
        'location': h['location'] == null ? null : {...h['location'] as Map, 'geohash': ''},
        'photos': <String>[],
      })!,
  ];
}

// Simple baseline to beat: same city, closest price.
List<String> baseline(Listing target, List<Listing> all) {
  final sameCity = all.where((l) => l.id != target.id && l.city == target.city).toList()
    ..sort((a, b) => (a.price - target.price).abs().compareTo((b.price - target.price).abs()));
  return sameCity.take(3).map((l) => l.id!).toList();
}

const _base = Listing(
  id: 'a', sellerId: 's', status: ListingStatus.published, title: 'A', price: 300000,
  type: HomeType.house, beds: 3, baths: 2, sqft: 1600, yearBuilt: 2000, city: 'Atlanta', zip: '30303',
  location: ListingLocation(lat: 33.75, lng: -84.39, geohash: ''),
);

Listing home(String id, {int price = 300000, int beds = 3, HomeType type = HomeType.house, int? sqft = 1600,
        ListingLocation? location = const ListingLocation(lat: 33.75, lng: -84.39, geohash: '')}) =>
    Listing(id: id, sellerId: 's', status: ListingStatus.published, title: id, price: price, type: type,
        beds: beds, baths: 2, sqft: sqft, yearBuilt: 2000, city: 'Atlanta', zip: '30303', location: location);

void main() {
  group('similarity score', () {
    test('the same home scores 100', () => expect((similarity(_base, home('b')) * 100).round(), 100));

    test('closer price, size, and rooms score higher', () {
      final close = home('close', price: 310000);
      final far = home('far', price: 600000, beds: 5, sqft: 3200);
      expect(similarity(_base, close), greaterThan(similarity(_base, far)));
    });

    test('a condo is less like a house than a townhouse is', () {
      expect(similarity(_base, home('t', type: HomeType.townhouse)),
          greaterThan(similarity(_base, home('c', type: HomeType.condo))));
    });

    test('missing sq ft or map spot still gives a score', () {
      final score = similarity(_base, home('m', sqft: null, location: null));
      expect(score, greaterThan(0.5));
      expect(score, lessThan(1));
    });

    test('distance between two Atlanta spots is about right', () {
      // Midtown to Decatur is about 8.5 km.
      final km = distanceKm(const ListingLocation(lat: 33.7756, lng: -84.3860, geohash: ''),
          const ListingLocation(lat: 33.7748, lng: -84.2963, geohash: ''));
      expect(km, closeTo(8.3, 0.5));
    });
  });

  group('findSimilar', () {
    test('picks the top 3, skips the home itself and unpublished ones', () {
      final all = [
        _base,
        home('b', price: 305000),
        home('c', price: 320000),
        home('d', price: 900000, beds: 6, sqft: 4000),
        home('e', price: 310000),
        home('draft', price: 300000).copyWith(status: ListingStatus.draft),
      ];
      final ids = findSimilar(_base, all).map((s) => s.listing.id);
      expect(ids, ['b', 'e', 'c']);
    });

    test('gives reasons like same ZIP and similar price', () {
      final top = findSimilar(_base, [home('b', price: 305000)]).single;
      expect(top.reasons, containsAll(['Under 3 km away', 'Similar price', 'Same beds', 'Same type']));
    });
  });

  test('price insight compares price per sq ft', () {
    final similar = findSimilar(_base, [home('b', price: 330000), home('c', price: 330000)]);
    expect(priceInsight(_base, similar), 'Priced about 9% below similar homes (per sq ft).');
    expect(priceInsight(_base.copyWith(price: 330000), similar), contains('about the same'));
  });

  // Precision@3: of the 3 homes we show, how many would a buyer really compare?
  // Uses the sample homes and the ground truth from seed/make_ground_truth.js.
  // The baseline scores higher on this ground truth because the ground truth rule (same city,
  // close price) is almost the same as the baseline. See Similar Homes in the README.
  test('precision@3 on the 60 sample homes is at least 60%', () {
    final homes = loadSampleHomes().where((h) => h.isPublished).toList();
    final truth = (jsonDecode(File('seed/similar_ground_truth.json').readAsStringSync()) as Map)
        .map((k, v) => MapEntry(k as String, (v as List).cast<String>().toSet()));

    var ours = 0.0;
    var base = 0.0;
    var tested = 0;
    for (final target in homes) {
      final good = truth[target.id]!;
      if (good.length < 3) continue; // only homes that have at least 3 real matches
      tested++;
      ours += findSimilar(target, homes).where((s) => good.contains(s.listing.id)).length / 3;
      base += baseline(target, homes).where(good.contains).length / 3;
    }
    ours /= tested;
    base /= tested;

    // ignore: avoid_print
    print('Similar Homes precision@3 on $tested homes: ${(ours * 100).round()}% '
        '(baseline same city + closest price: ${(base * 100).round()}%)');
    expect(ours, greaterThanOrEqualTo(0.6));
  });
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:house_business/core/format.dart';
import 'package:house_business/core/geohash.dart';
import 'package:house_business/core/maps.dart';
import 'package:house_business/core/validators.dart';
import 'package:house_business/models/listing.dart';
import 'package:house_business/features/viewings/viewings_screen.dart';
import 'package:house_business/models/search_filters.dart';
import 'package:house_business/models/viewing.dart';
import 'package:house_business/models/viewing_slot.dart';

const sample = Listing(
  id: 'l1',
  sellerId: 's1',
  status: ListingStatus.published,
  title: 'Nice house',
  price: 250000,
  type: HomeType.townhouse,
  beds: 3,
  baths: 2.5,
  city: 'Atlanta',
  zip: '30303',
);

void main() {
  group('listing validators', () {
    test('price takes commas and a dollar sign', () {
      expect(parsePrice('\$350,000'), 350000);
      expect(validatePrice('350,000'), isNull);
    });
    test('price must be over 0 and under 100 million (boundary)', () {
      expect(validatePrice('0'), isNotNull);
      expect(validatePrice('1'), isNull);
      expect(validatePrice('99999999'), isNull);
      expect(validatePrice('100000000'), isNotNull);
    });
    test('price must be whole dollars', () => expect(validatePrice('12.50'), isNotNull));
    test('title is 3 to 100 characters (boundary)', () {
      expect(validateTitle('ab'), isNotNull);
      expect(validateTitle('abc'), isNull);
      expect(validateTitle('a' * 100), isNull);
      expect(validateTitle('a' * 101), isNotNull);
    });
    test('beds 0 to 20 (boundary)', () {
      expect(validateBeds('0'), isNull);
      expect(validateBeds('20'), isNull);
      expect(validateBeds('21'), isNotNull);
      expect(validateBeds(''), isNotNull);
    });
    test('baths can be half, not a quarter', () {
      expect(validateBaths('2.5'), isNull);
      expect(validateBaths('2.25'), isNotNull);
    });
    test('sqft, year, and lot size are optional', () {
      expect(validateSqft(''), isNull);
      expect(validateYearBuilt(''), isNull);
      expect(validateLotSize(''), isNull);
    });
    test('year built can be next year but not later', () {
      final now = DateTime(2026, 11, 27);
      expect(validateYearBuilt('2027', now: now), isNull);
      expect(validateYearBuilt('2028', now: now), isNotNull);
      expect(validateYearBuilt('1799', now: now), isNotNull);
    });
    test('ZIP must be exactly 5 digits', () {
      expect(validateZip('30303'), isNull);
      expect(validateZip('3030'), isNotNull);
      expect(validateZip('303031'), isNotNull);
    });
  });

  group('geohash', () {
    // Known value from the geohash spec examples.
    test('matches a known spot', () => expect(geohash(57.64911, 10.40744), 'u4pruydqq'));
    test('nearby homes share the start', () {
      final a = geohash(33.7490, -84.3880);
      final b = geohash(33.7495, -84.3885);
      expect(a.substring(0, 5), b.substring(0, 5));
    });
  });

  group('Listing', () {
    test('toMap writes every field the rules expect, even when empty', () {
      final keys = sample.toMap().keys.toSet()..addAll(['createdAt', 'updatedAt']);
      expect(keys, {
        'sellerId', 'status', 'title', 'description', 'price', 'type', 'beds', 'baths',
        'sqft', 'yearBuilt', 'lotSize', 'address', 'city', 'zip', 'location', 'amenities',
        'photos', 'createdAt', 'updatedAt',
      });
      expect(sample.toMap()['sqft'], isNull);
      expect(sample.toMap()['location'], isNull);
    });

    test('fromMap reads back what toMap wrote', () {
      final data = sample
          .copyWith(location: const ListingLocation(lat: 1, lng: 2, geohash: 's00'))
          .toMap()
        ..['createdAt'] = Timestamp.fromDate(DateTime(2026, 11, 1));
      final l = Listing.fromMap('l1', data)!;
      expect(l.type, HomeType.townhouse);
      expect(l.baths, 2.5);
      expect(l.location!.geohash, 's00');
      expect(l.createdAt, DateTime(2026, 11, 1));
      expect(l.updatedAt, isNull); // server time not back yet
    });

    test('a broken document gives null instead of crashing', () {
      expect(Listing.fromMap('x', {'title': 'No price'}), isNull);
      expect(Listing.fromMap('x', {...sample.toMap(), 'type': 'castle'}), isNull);
    });

    test('full address skips a missing street', () {
      expect(sample.fullAddress, 'Atlanta, 30303');
    });
  });

  group('SearchFilters', () {
    test('no filters matches everything', () => expect(const SearchFilters().matches(sample), isTrue));
    test('city ignores upper and lower case', () {
      expect(const SearchFilters(city: 'atlanta').matches(sample), isTrue);
      expect(const SearchFilters(city: 'Decatur').matches(sample), isFalse);
    });
    test('price range includes the ends (boundary)', () {
      expect(const SearchFilters(minPrice: 250000, maxPrice: 250000).matches(sample), isTrue);
      expect(const SearchFilters(minPrice: 250001).matches(sample), isFalse);
      expect(const SearchFilters(maxPrice: 249999).matches(sample), isFalse);
    });
    test('beds is a minimum, and type and ZIP must match', () {
      expect(const SearchFilters(minBeds: 3).matches(sample), isTrue);
      expect(const SearchFilters(minBeds: 4).matches(sample), isFalse);
      expect(const SearchFilters(type: HomeType.condo).matches(sample), isFalse);
      expect(const SearchFilters(zip: '30303').matches(sample), isTrue);
    });
    test('cityCase fixes the capitals', () => expect(cityCase('  new  york '), 'New York'));
  });

  test('viewings: upcoming soonest first, then past ones', () {
    Viewing v(String id, int daysFromNow) {
      final start = DateTime.now().add(Duration(days: daysFromNow));
      return Viewing(id: id, listingId: 'l', listingTitle: 't', buyerId: 'b', sellerId: 's',
          start: start, end: start.add(const Duration(minutes: 30)), status: ViewingStatus.requested);
    }
    final sorted = sortViewings([v('past', -2), v('later', 5), v('soon', 1), v('older', -9)]);
    expect(sorted.map((x) => x.id), ['soon', 'later', 'past', 'older']);
  });

  group('googleMapsUrl', () {
    test('uses the map spot when there is one', () {
      final url = googleMapsUrl(sample.copyWith(location: const ListingLocation(lat: 33.7, lng: -84.4, geohash: 'x')));
      expect(url.toString(), startsWith('https://www.google.com/maps/search/?'));
      expect(url.queryParameters, {'api': '1', 'query': '33.7,-84.4'});
    });
    test('searches the address when there is no map spot', () {
      expect(googleMapsUrl(sample).queryParameters['query'], 'Atlanta, 30303');
    });
  });

  group('slotProblem', () {
    final now = DateTime(2026, 12, 1, 9);
    DateTime at(int hour, [int minute = 0]) => DateTime(2026, 12, 2, hour, minute);
    final booked = [ViewingSlot(id: 'a', start: at(10), end: at(10, 30))];

    test('too soon is rejected', () {
      expect(slotProblem(now.add(const Duration(minutes: 20)), now.add(const Duration(minutes: 50)), [], now: now),
          isNotNull);
    });
    test('more than 90 days out is rejected', () {
      final far = now.add(const Duration(days: 91));
      expect(slotProblem(far, far.add(const Duration(minutes: 30)), [], now: now), isNotNull);
    });
    test('overlapping another time is rejected', () {
      expect(slotProblem(at(10, 15), at(10, 45), booked, now: now), 'That overlaps another viewing time.');
      expect(slotProblem(at(9, 45), at(10, 15), booked, now: now), isNotNull);
    });
    test('back to back times are fine (boundary)', () {
      expect(slotProblem(at(10, 30), at(11), booked, now: now), isNull);
      expect(slotProblem(at(9, 30), at(10), booked, now: now), isNull);
    });
  });

  group('ViewingSlot.fromMap', () {
    test('reads start, end, and booked', () {
      final s = ViewingSlot.fromMap('x', {
        'start': Timestamp.fromDate(DateTime(2026, 12, 2, 10)),
        'end': Timestamp.fromDate(DateTime(2026, 12, 2, 10, 30)),
        'status': 'booked',
      })!;
      expect(s.booked, isTrue);
      expect(s.end.minute, 30);
    });
    test('missing times give null', () => expect(ViewingSlot.fromMap('x', {'status': 'open'}), isNull));
  });

  group('format', () {
    test('price', () => expect(formatPrice(350000), '\$350,000'));
    test('home facts skip missing sq ft', () {
      expect(formatHomeFacts(sample), '3 bd · 2.5 ba');
      const big = Listing(sellerId: 's', status: ListingStatus.draft, title: 'Big', price: 1,
          type: HomeType.house, beds: 4, baths: 2, sqft: 1600, city: 'A', zip: '30303');
      expect(formatHomeFacts(big), '4 bd · 2 ba · 1,600 sq ft');
    });
    test('listed date', () {
      final now = DateTime(2026, 12, 8, 15);
      expect(formatListed(DateTime(2026, 12, 8, 9), now: now), 'Listed today');
      expect(formatListed(DateTime(2026, 12, 7, 23), now: now), 'Listed yesterday');
      expect(formatListed(DateTime(2026, 12, 1), now: now), 'Listed 7 days ago');
      expect(formatListed(DateTime(2026, 10, 2), now: now), 'Listed Oct 2');
    });
    test('price per sq ft, or null with no sq ft', () {
      const withSize = Listing(sellerId: 's', status: ListingStatus.draft, title: 'Big', price: 300000,
          type: HomeType.house, beds: 3, baths: 2, sqft: 1600, city: 'A', zip: '30303');
      expect(formatPricePerSqft(withSize), '\$188/sq ft');
      expect(formatPricePerSqft(sample), isNull);
    });
    test('slot time', () {
      expect(formatSlot(DateTime(2026, 12, 5, 10), DateTime(2026, 12, 5, 10, 30)),
          'Sat, Dec 5 · 10:00 AM - 10:30 AM');
    });
  });
}

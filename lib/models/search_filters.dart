import 'listing.dart';

// What the buyer picked on the search screen. Null means "any".
class SearchFilters {
  const SearchFilters({this.city, this.zip, this.minPrice, this.maxPrice, this.minBeds, this.type});

  final String? city;
  final String? zip;
  final int? minPrice;
  final int? maxPrice;
  final int? minBeds;
  final HomeType? type;

  // True if the listing fits every filter that was picked.
  bool matches(Listing l) {
    if (city != null && l.city.toLowerCase() != city!.toLowerCase()) return false;
    if (zip != null && l.zip != zip) return false;
    if (minPrice != null && l.price < minPrice!) return false;
    if (maxPrice != null && l.price > maxPrice!) return false;
    if (minBeds != null && l.beds < minBeds!) return false;
    if (type != null && l.type != type) return false;
    return true;
  }
}

// "atlanta" -> "Atlanta", so it matches how cities are saved.
String cityCase(String city) => city
    .trim()
    .split(RegExp(r'\s+'))
    .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1).toLowerCase())
    .join(' ');

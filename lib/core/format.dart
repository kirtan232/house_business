import 'package:intl/intl.dart';

import '../models/listing.dart';

final _money = NumberFormat.simpleCurrency(locale: 'en_US', decimalDigits: 0);
final _day = DateFormat('EEE, MMM d');
final _time = DateFormat('h:mm a');

// 350000 -> "$350,000"
String formatPrice(int price) => _money.format(price);

// 2.0 -> "2", 2.5 -> "2.5"
String formatNumber(num n) => n == n.roundToDouble() ? n.toInt().toString() : n.toString();

// "3 bd · 2.5 ba · 1,600 sq ft"
String formatHomeFacts(Listing l) => [
      '${l.beds} bd',
      '${formatNumber(l.baths)} ba',
      if (l.sqft != null) '${NumberFormat.decimalPattern('en_US').format(l.sqft)} sq ft',
    ].join(' · ');

// "Sat, Dec 5 · 10:00 AM - 10:30 AM"
String formatSlot(DateTime start, DateTime end) =>
    '${_day.format(start)} · ${_time.format(start)} - ${_time.format(end)}';

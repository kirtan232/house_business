import 'package:flutter/material.dart' show DateUtils;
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

// "Listed today", "Listed 3 days ago", "Listed Nov 2"
String formatListed(DateTime created, {DateTime? now}) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final days = today.difference(DateUtils.dateOnly(created)).inDays;
  if (days <= 0) return 'Listed today';
  if (days == 1) return 'Listed yesterday';
  if (days < 30) return 'Listed $days days ago';
  return 'Listed ${DateFormat('MMM d').format(created)}';
}

// "$187/sq ft", or null when sq ft is missing.
String? formatPricePerSqft(Listing l) =>
    l.sqft == null || l.sqft == 0 ? null : '${formatPrice((l.price / l.sqft!).round())}/sq ft';

// Chat times: "3:15 PM" for today, "Dec 5" for older.
String formatChatTime(DateTime time, {DateTime? now}) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  return DateUtils.dateOnly(time) == today ? _time.format(time) : DateFormat('MMM d').format(time);
}

// "Sat, Dec 5 · 10:00 AM - 10:30 AM"
String formatSlot(DateTime start, DateTime end) =>
    '${_day.format(start)} · ${_time.format(start)} - ${_time.format(end)}';

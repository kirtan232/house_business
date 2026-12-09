import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/widgets/listing_card.dart';
import '../../core/widgets/save_button.dart';
import '../../data/listing_repository.dart';
import '../../models/listing.dart';
import '../../models/search_filters.dart';

// Price choices for the min and max dropdowns.
const _prices = [100000, 200000, 300000, 400000, 500000, 750000, 1000000];

// Screen 5. Search by city or ZIP, price, beds, and type.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _city = TextEditingController();
  final _zip = TextEditingController();
  int? _minPrice;
  int? _maxPrice;
  int? _minBeds;
  HomeType? _type;
  int _clears = 0; // changes the dropdown keys so Clear resets them on screen

  List<Listing>? _results; // null until the first search
  bool _loading = false;
  String? _error;

  Future<void> _search() async {
    FocusScope.of(context).unfocus();
    final zip = _zip.text.trim();
    if (zip.isNotEmpty && zip.length != 5) {
      setState(() => _error = 'ZIP must be 5 digits.');
      return;
    }
    if (_minPrice != null && _maxPrice != null && _minPrice! > _maxPrice!) {
      setState(() => _error = 'Min price is higher than max price.');
      return;
    }

    final city = _city.text.trim();
    final filters = SearchFilters(
      city: city.isEmpty ? null : city,
      zip: zip.isEmpty ? null : zip,
      minPrice: _minPrice,
      maxPrice: _maxPrice,
      minBeds: _minBeds,
      type: _type,
    );
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await ref.read(listingRepositoryProvider).search(filters);
      setState(() => _results = results);
    } on ListingFailure catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _clear() {
    setState(() {
      _city.clear();
      _zip.clear();
      _minPrice = null;
      _maxPrice = null;
      _minBeds = null;
      _type = null;
      _results = null;
      _error = null;
      _clears++;
    });
  }

  @override
  void dispose() {
    _city.dispose();
    _zip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Search'),
        actions: [TextButton(onPressed: _clear, child: const Text('Clear'))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _city,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'City'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _zip,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
                  decoration: const InputDecoration(labelText: 'ZIP'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _priceDropdown('Min price', _minPrice, (v) => setState(() => _minPrice = v))),
              const SizedBox(width: 12),
              Expanded(child: _priceDropdown('Max price', _maxPrice, (v) => setState(() => _maxPrice = v))),
            ],
          ),
          const SizedBox(height: 16),
          Text('Beds', style: theme.textTheme.titleSmall),
          Wrap(
            spacing: 8,
            children: [
              for (final beds in [null, 1, 2, 3, 4])
                ChoiceChip(
                  label: Text(beds == null ? 'Any' : '$beds+'),
                  selected: _minBeds == beds,
                  onSelected: (_) => setState(() => _minBeds = beds),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text('Type', style: theme.textTheme.titleSmall),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(label: const Text('Any'), selected: _type == null, onSelected: (_) => setState(() => _type = null)),
              for (final t in HomeType.values)
                ChoiceChip(label: Text(t.label), selected: _type == t, onSelected: (_) => setState(() => _type = t)),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _loading ? null : _search,
            icon: const Icon(Icons.search),
            label: const Text('Search'),
          ),
          const SizedBox(height: 16),
          if (_loading) const Center(child: CircularProgressIndicator()),
          if (_error != null)
            Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.error)),
          if (!_loading && _results != null) ..._resultList(theme),
        ],
      ),
    );
  }

  List<Widget> _resultList(ThemeData theme) {
    final results = _results!;
    if (results.isEmpty) {
      return [const Text('No homes match. Try fewer filters.', textAlign: TextAlign.center)];
    }
    return [
      Text('${results.length} ${results.length == 1 ? 'home' : 'homes'}, lowest price first',
          style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      for (final l in results)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: ListingCard(
            listing: l,
            onTap: () => context.push('/listing/${l.id}'),
            trailing: SaveButton(listingId: l.id!),
          ),
        ),
    ];
  }

  Widget _priceDropdown(String label, int? value, ValueChanged<int?> onChanged) {
    return DropdownButtonFormField<int?>(
      key: ValueKey('$label $_clears'),
      isExpanded: true, // so "$1,000,000" fits next to the other dropdown on a phone
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: [
        const DropdownMenuItem(value: null, child: Text('Any')),
        for (final p in _prices) DropdownMenuItem(value: p, child: Text(formatPrice(p))),
      ],
      onChanged: onChanged,
    );
  }
}

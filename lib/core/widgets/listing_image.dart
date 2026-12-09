import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

// A listing photo. Saved on the phone after the first load, so scrolling back up
// and opening the app offline still shows photos.
class ListingImage extends StatelessWidget {
  const ListingImage(this.url, {super.key, this.cacheWidth});

  final String? url;
  final int? cacheWidth; // decode smaller for list cards to save memory

  // Widget tests can't use the photo cache (it needs the phone's file system),
  // so tests turn this on to use a plain network image.
  static bool useSimpleImageForTests = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final empty = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(child: Icon(Icons.home_outlined, size: 40, color: colors.onSurfaceVariant)),
    );
    final broken = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(child: Icon(Icons.broken_image_outlined, color: colors.onSurfaceVariant)),
    );
    if (url == null) return empty;

    if (useSimpleImageForTests) {
      return Image.network(url!, fit: BoxFit.cover, errorBuilder: (_, _, _) => broken);
    }
    return CachedNetworkImage(
      imageUrl: url!,
      fit: BoxFit.cover,
      memCacheWidth: cacheWidth,
      fadeInDuration: const Duration(milliseconds: 200),
      placeholder: (_, _) => ColoredBox(color: colors.surfaceContainerHighest),
      errorWidget: (_, _, _) => broken,
    );
  }
}

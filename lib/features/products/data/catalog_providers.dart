import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/providers.dart';
import '../../delivery/data/delivery_providers.dart';
import '../../moderation/data/moderation_providers.dart';
import '../domain/gift.dart';
import '../domain/shop.dart';
import 'catalog_repository.dart';

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return CatalogRepository(ref.watch(apiClientProvider));
});

/// The full marketplace catalog, shared by home, explore and detail screens.
final catalogProvider = FutureProvider<List<Gift>>((ref) {
  return ref.watch(catalogRepositoryProvider).loadCatalog();
});

/// The catalog as the shelves show it: without shops the customer blocked.
final shelfProvider = Provider<AsyncValue<List<Gift>>>((ref) {
  final blocked = ref.watch(blockedShopIdsProvider);
  final catalog = ref.watch(catalogProvider);
  if (blocked.isEmpty) return catalog;
  return catalog.whenData((gifts) => withoutBlockedShops(gifts, blocked));
});

/// Drops gifts sold by any of [blockedShopIds].
List<Gift> withoutBlockedShops(List<Gift> gifts, Set<String> blockedShopIds) {
  if (blockedShopIds.isEmpty) return gifts;
  return gifts
      .where((gift) => !blockedShopIds.contains(gift.shopId))
      .toList(growable: false);
}

/// Looks a gift up for a detail screen. The loaded catalog answers this in the
/// normal case; a product reached from a reel may not be on it, so the
/// repository falls back to the public product endpoint.
final giftByIdProvider = FutureProvider.family<Gift?, String>((ref, id) {
  return ref.watch(catalogRepositoryProvider).giftById(id);
});

/// Active search text on the explore screen.
final exploreQueryProvider = StateProvider<String>((ref) => '');

/// Active category filter on the explore screen; `all` means unfiltered.
final exploreCategoryProvider = StateProvider<String>((ref) => 'all');

/// Catalog narrowed by the current query and category filters.
///
/// A picked delivery address owns the shelf: only gifts a shop's delivery
/// zones can bring there in time are listed, the same as the web.
final filteredGiftsProvider = Provider<AsyncValue<List<Gift>>>((ref) {
  final deliverable = ref.watch(deliverableGiftsProvider);
  final catalog = switch (deliverable) {
    AsyncData(value: final gifts?) => AsyncValue.data(gifts),
    AsyncData() => ref.watch(catalogProvider),
    AsyncError(:final error, :final stackTrace) => AsyncValue<List<Gift>>.error(
      error,
      stackTrace,
    ),
    _ => const AsyncValue<List<Gift>>.loading(),
  };
  final query = ref.watch(exploreQueryProvider);
  final category = ref.watch(exploreCategoryProvider);
  final blocked = ref.watch(blockedShopIdsProvider);

  return catalog.whenData((gifts) {
    return gifts
        .where((gift) {
          if (blocked.contains(gift.shopId)) return false;
          final matchesCategory =
              category == 'all' || gift.inCategory(category);
          return matchesCategory && gift.matchesQuery(query);
        })
        .toList(growable: false);
  });
});

/// A shop and its published gifts, for the shop page.
final shopPageProvider = FutureProvider.autoDispose
    .family<(Shop, List<Gift>)?, String>((ref, id) async {
      final repository = ref.watch(catalogRepositoryProvider);
      final shop = await repository.shop(id);
      if (shop == null) return null;
      return (shop, await repository.shopGifts(shop));
    });

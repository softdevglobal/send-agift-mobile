import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/providers.dart';
import '../../auth/data/auth_controller.dart';
import '../domain/moderation.dart';
import 'moderation_repository.dart';

final moderationRepositoryProvider = Provider<ModerationRepository>((ref) {
  return ModerationRepository(ref.watch(apiClientProvider));
});

/// Everyone the signed-in customer blocked. Empty for a guest, and read
/// again when someone else signs in.
///
/// A block or unblock updates the list at once, so blocked content leaves
/// the screen without waiting for the API to be asked again.
class BlockedUsersController extends AsyncNotifier<List<BlockedUser>> {
  /// Blocks and unblocks made since the list was last read. Kept on top of
  /// a read that is still in flight, so it cannot bring a block back or
  /// lose one.
  final _added = <String, BlockedUser>{};
  final _removed = <String>{};

  @override
  Future<List<BlockedUser>> build() async {
    // A fresh read (or another account) starts from what the API says.
    _added.clear();
    _removed.clear();
    final account = ref.watch(
      authProvider.select(
        (auth) => auth.isSignedIn
            ? (auth.customer?['id'] as String? ?? auth.email ?? 'signed-in')
            : null,
      ),
    );
    if (account == null) return const [];
    final loaded = await ref.watch(moderationRepositoryProvider).listBlocked();
    return _merged(loaded);
  }

  List<BlockedUser> _merged(List<BlockedUser> base) => [
    ..._added.values,
    for (final user in base)
      if (!_removed.contains(user.id) && !_added.containsKey(user.id)) user,
  ];

  void added(BlockedUser user) {
    _removed.remove(user.id);
    _added[user.id] = user;
    state = AsyncData(_merged(state.valueOrNull ?? const []));
  }

  void removed(String blockId) {
    _added.remove(blockId);
    _removed.add(blockId);
    state = AsyncData(_merged(state.valueOrNull ?? const []));
  }
}

final blockedUsersProvider =
    AsyncNotifierProvider<BlockedUsersController, List<BlockedUser>>(
      BlockedUsersController.new,
    );

/// Shops the customer blocked. Their gifts are kept off every shelf, even
/// one the API answered before the block.
final blockedShopIdsProvider = Provider<Set<String>>((ref) {
  final blocked = ref.watch(blockedUsersProvider).valueOrNull ?? const [];
  return {for (final user in blocked) ...user.shopIds};
});

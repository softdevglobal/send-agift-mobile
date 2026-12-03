import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/empty_state.dart';
import '../data/moderation_providers.dart';
import '../domain/moderation.dart';
import 'moderation_actions.dart';

/// People and shops the customer blocked, each with a way to unblock.
class BlockedUsersScreen extends ConsumerWidget {
  const BlockedUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocked = ref.watch(blockedUsersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Blocked people')),
      body: SafeArea(
        child: blocked.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Something went wrong',
            description: error is AppException
                ? error.message
                : 'Could not load the people you blocked.',
            action: OutlinedButton(
              onPressed: () => ref.invalidate(blockedUsersProvider),
              child: const Text('Retry'),
            ),
          ),
          data: (items) => RefreshIndicator(
            onRefresh: () => ref.refresh(blockedUsersProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 40),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.gutter,
                    4,
                    AppTheme.gutter,
                    12,
                  ),
                  child: Text(
                    "People and shops you block can't message you, and you "
                    "won't see their comments, reviews, reels or gifts. "
                    "They aren't told that you blocked them.",
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.mutedForeground,
                    ),
                  ),
                ),
                if (items.isEmpty)
                  const EmptyState(
                    icon: Icons.block_rounded,
                    title: "You haven't blocked anyone",
                    description:
                        'To block someone, tap ••• next to their comment, '
                        'review, reel or shop.',
                  )
                else
                  for (final user in items) _BlockedTile(user: user),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BlockedTile extends ConsumerStatefulWidget {
  const _BlockedTile({required this.user});

  final BlockedUser user;

  @override
  ConsumerState<_BlockedTile> createState() => _BlockedTileState();
}

class _BlockedTileState extends ConsumerState<_BlockedTile> {
  bool _busy = false;

  Future<void> _unblock() async {
    final user = widget.user;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Unblock ${user.displayName}?'),
        content: Text(
          user.isShop
              ? 'Their gifts and reels will show again, and you can message '
                    'each other.'
              : 'Their comments and reviews will show again, and you can '
                    'message each other.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const Key('unblock-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Unblock'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final container = ProviderScope.containerOf(context, listen: false);
    setState(() => _busy = true);
    try {
      await ref.read(moderationRepositoryProvider).unblock(user.id);
      applyUnblock(container, user);
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('You unblocked ${user.displayName}.')),
          );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              error is AppException
                  ? error.message
                  : 'Could not unblock. Try again.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final since = user.createdAt == null
        ? null
        : DateFormat.yMMMd().format(user.createdAt!.toLocal());

    return ListTile(
      key: Key('blocked-${user.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: AppTheme.gutter),
      leading: CircleAvatar(
        backgroundColor: AppColors.muted,
        foregroundColor: AppColors.foreground,
        child: Icon(
          user.isShop ? Icons.storefront_outlined : Icons.person_outline,
        ),
      ),
      title: Text(user.displayName),
      subtitle: Text(
        [user.isShop ? 'Shop' : 'Person', ?since].join(' · Blocked '),
      ),
      trailing: _busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : TextButton(
              key: Key('unblock-${user.id}'),
              onPressed: _unblock,
              child: const Text('Unblock'),
            ),
    );
  }
}

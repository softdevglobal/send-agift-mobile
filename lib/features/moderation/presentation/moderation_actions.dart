import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/sheet_header.dart';
import '../../auth/data/auth_controller.dart';
import '../../messages/data/messages_providers.dart';
import '../../products/data/catalog_providers.dart';
import '../../reels/data/reels_providers.dart';
import '../data/moderation_providers.dart';
import '../domain/moderation.dart';

/// What the customer did from the Report / Block menu, so the screen can
/// drop blocked content straight away.
class ModerationResult {
  const ModerationResult({this.message, this.blocked});

  /// The thank-you line after a report; null when nothing was reported.
  final String? message;

  /// Who was blocked, when someone was.
  final BlockedUser? blocked;

  bool get reported => message != null;
  bool get didBlock => blocked != null;
}

/// The "more" icon used wherever someone else's content can be reported.
class ContentActionsButton extends StatelessWidget {
  const ContentActionsButton({
    super.key,
    required this.target,
    this.onDone,
    this.color,
    this.size = 20,
    this.tooltip = 'Report or block',
  });

  final ContentRef target;
  final ValueChanged<ModerationResult>? onDone;
  final Color? color;
  final double size;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: Key('content-actions-${target.type}-${target.id}'),
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      color: color ?? AppColors.mutedForeground,
      icon: Icon(Icons.more_horiz_rounded, size: size),
      onPressed: () async {
        final result = await showContentActions(context, target);
        if (result != null && context.mounted) onDone?.call(result);
      },
    );
  }
}

/// Opens the Report / Block menu for something someone else posted.
///
/// A guest is asked to sign in first. Returns what was done, or null when
/// the customer backed out.
Future<ModerationResult?> showContentActions(
  BuildContext context,
  ContentRef target,
) async {
  if (!await _signedIn(context) || !context.mounted) return null;

  final choice = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
            child: SheetHeader(
              title: 'Report or block',
              titleStyle: Theme.of(sheetContext).textTheme.titleMedium,
              showHandle: false,
            ),
          ),
          ListTile(
            key: const Key('moderation-report'),
            leading: const Icon(Icons.flag_outlined),
            title: Text('Report ${target.noun}'),
            subtitle: const Text(
              'Our team reviews every report within 24 hours',
            ),
            onTap: () => Navigator.of(sheetContext).pop('report'),
          ),
          if (target.canBlock)
            ListTile(
              key: const Key('moderation-block'),
              leading: const Icon(
                Icons.block_rounded,
                color: AppColors.destructive,
              ),
              title: Text(
                'Block ${target.authorLabel}',
                style: const TextStyle(color: AppColors.destructive),
              ),
              subtitle: Text(
                target.blocksShop
                    ? 'Hide their gifts and reels, and stop their messages'
                    : 'Hide their comments and reviews, and stop their messages',
              ),
              onTap: () => Navigator.of(sheetContext).pop('block'),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return null;
  return choice == 'block'
      ? blockAuthor(context, target)
      : reportContent(context, target);
}

/// Asks why [target] is being reported, sends it, and confirms that the
/// team will look at it. The customer can block the author in the same step.
Future<ModerationResult?> reportContent(
  BuildContext context,
  ContentRef target,
) async {
  if (!await _signedIn(context) || !context.mounted) return null;
  final container = ProviderScope.containerOf(context, listen: false);

  final result = await showModalBottomSheet<ModerationResult>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ReportSheet(target: target),
  );
  if (result == null) return null;
  if (result.blocked case final blocked?) applyBlock(container, blocked);
  if (!context.mounted) return result;

  final blockedLine = result.didBlock
      ? '\n\nYou also blocked ${target.blockTarget.authorName ?? result.blocked!.displayName}. '
            'You can unblock them in Account › Blocked people.'
      : '';
  await showDialog<void>(
    context: context,
    useRootNavigator: true,
    builder: (dialogContext) => AlertDialog(
      key: const Key('report-sent'),
      icon: const Icon(
        Icons.check_circle_outline_rounded,
        color: AppColors.accentForeground,
      ),
      title: const Text('Report sent'),
      content: Text('${result.message}$blockedLine'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
  return result;
}

/// Confirms, then blocks whoever posted [target]. Their content leaves the
/// screen at once, and SendAGift's team is told so they can review it.
Future<ModerationResult?> blockAuthor(
  BuildContext context,
  ContentRef target,
) async {
  if (!await _signedIn(context) || !context.mounted) return null;
  final container = ProviderScope.containerOf(context, listen: false);
  final who = target.authorLabel;

  final confirmed = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (dialogContext) => AlertDialog(
      title: Text('Block $who?'),
      content: Text(
        target.blocksShop
            ? "You won't see their gifts or reels, and you can't message "
                  "each other. We'll let our team know so they can review "
                  'this shop.\n\nYou can unblock them in Account › Blocked people.'
            : "You won't see their comments or reviews, and you can't "
                  "message each other. We'll let our team know so they can "
                  'review this account.\n\nYou can unblock them in Account › '
                  'Blocked people.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('block-confirm'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: TextButton.styleFrom(foregroundColor: AppColors.destructive),
          child: const Text('Block'),
        ),
      ],
    ),
  );
  if (confirmed != true) return null;

  try {
    final blocked = await container
        .read(moderationRepositoryProvider)
        .block(target.blockTarget);
    applyBlock(container, blocked);
    if (context.mounted) {
      _toast(
        context,
        'You blocked ${target.authorName ?? blocked.displayName}. '
        'Our team has been told.',
      );
    }
    return ModerationResult(blocked: blocked);
  } catch (error) {
    if (context.mounted) {
      _toast(
        context,
        error is AppException ? error.message : 'Could not block. Try again.',
      );
    }
    return null;
  }
}

/// Takes a blocked account's content off every screen that is already open.
void applyBlock(ProviderContainer container, BlockedUser blocked) {
  container.read(blockedUsersProvider.notifier).added(blocked);

  final shops = blocked.shopIds.toSet();
  if (shops.isNotEmpty) {
    container.read(catalogRepositoryProvider).clearCache();
    container.invalidate(catalogProvider);
  }
  if (container.exists(reelFeedProvider)) {
    final feed = container.read(reelFeedProvider.notifier);
    if (shops.isNotEmpty) {
      feed.removeWhere((reel) => shops.contains(reel.shopId));
    }
    // Comment previews on the feed come back without the blocked person.
    feed.refreshViewCounts();
  }
  if (container.exists(inboxProvider)) {
    container.read(inboxProvider.notifier).refresh();
  }
}

/// Brings an unblocked account's content back.
void applyUnblock(ProviderContainer container, BlockedUser unblocked) {
  container.read(blockedUsersProvider.notifier).removed(unblocked.id);
  if (unblocked.shopIds.isNotEmpty) {
    container.read(catalogRepositoryProvider).clearCache();
    container.invalidate(catalogProvider);
    if (container.exists(reelFeedProvider)) {
      container.read(reelFeedProvider.notifier).refresh();
    }
  }
  if (container.exists(inboxProvider)) {
    container.read(inboxProvider.notifier).refresh();
  }
}

/// True for a signed-in customer. A guest is asked to sign in, in a dialog
/// so the prompt shows even over a bottom sheet.
Future<bool> _signedIn(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  if (container.read(authProvider).isSignedIn) return true;
  final signIn = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Sign in to report or block'),
      content: const Text(
        'Reports and blocks are tied to your account, so our team can follow '
        'up and your blocks stay in place.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Not now'),
        ),
        TextButton(
          key: const Key('moderation-sign-in'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Sign in'),
        ),
      ],
    ),
  );
  if (signIn == true && context.mounted) context.push(AppRoutes.login);
  return false;
}

void _toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.target});

  final ContentRef target;

  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  final _details = TextEditingController();
  String? _reason;
  bool _alsoBlock = false;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reason;
    if (reason == null || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final repository = ref.read(moderationRepositoryProvider);
    try {
      final message = await repository.report(
        widget.target,
        reason: reason,
        details: _details.text,
      );
      BlockedUser? blocked;
      if (_alsoBlock && widget.target.canBlock) {
        blocked = await repository.block(
          widget.target.blockTarget,
          reason: reason,
        );
      }
      if (!mounted) return;
      Navigator.of(
        context,
      ).pop(ModerationResult(message: message, blocked: blocked));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = error is AppException
            ? error.message
            : 'Could not send the report. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.target;
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetHeader(
                title: 'Report ${target.noun}',
                subtitle:
                    'Why are you reporting this? Our team reviews every report '
                    'within 24 hours and removes anything that breaks our rules.',
                showHandle: false,
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: RadioGroup<String>(
                  groupValue: _reason,
                  onChanged: (value) {
                    if (!_sending) setState(() => _reason = value);
                  },
                  child: Column(
                    children: [
                      for (final reason in ReportReason.all)
                        RadioListTile<String>(
                          key: Key('report-reason-${reason.code}'),
                          value: reason.code,
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(reason.label),
                          subtitle: reason.hint.isEmpty
                              ? null
                              : Text(reason.hint),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextField(
                  key: const Key('report-details'),
                  controller: _details,
                  enabled: !_sending,
                  maxLength: 1000,
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Anything else we should know? (optional)',
                    alignLabelWithHint: true,
                  ),
                ),
              ),
              if (target.canBlock)
                SwitchListTile.adaptive(
                  key: const Key('report-also-block'),
                  value: _alsoBlock,
                  contentPadding: const EdgeInsets.only(right: 8),
                  onChanged: _sending
                      ? null
                      : (value) => setState(() => _alsoBlock = value),
                  title: Text('Also block ${target.authorLabel}'),
                  subtitle: Text(
                    target.blocksShop
                        ? 'Hide their gifts and reels, and stop their messages'
                        : 'Hide their comments and reviews, and stop their messages',
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.destructive,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilledButton(
                  key: const Key('report-submit'),
                  onPressed: _reason == null || _sending ? null : _submit,
                  child: _sending
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Send report'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

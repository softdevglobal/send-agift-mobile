import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:send_agift_mobile/features/auth/data/auth_controller.dart';
import 'package:send_agift_mobile/features/moderation/data/moderation_providers.dart';
import 'package:send_agift_mobile/features/moderation/data/moderation_repository.dart';
import 'package:send_agift_mobile/features/moderation/domain/moderation.dart';
import 'package:send_agift_mobile/features/moderation/presentation/moderation_actions.dart';
import 'package:send_agift_mobile/features/products/data/catalog_providers.dart';
import 'package:send_agift_mobile/features/products/data/catalog_repository.dart';
import 'package:send_agift_mobile/features/products/domain/gift.dart';

import 'support/fake_auth.dart';

class _FakeModeration implements ModerationRepository {
  final reports = <(String, String, String, String?)>[];
  final blocks = <(String, String, String?)>[];

  @override
  Future<String> report(
    ContentRef target, {
    required String reason,
    String? details,
  }) async {
    reports.add((target.type, target.id, reason, details));
    return 'Thanks for telling us. Our team reviews every report within 24 hours.';
  }

  @override
  Future<BlockedUser> block(ContentRef target, {String? reason}) async {
    blocks.add((target.type, target.id, reason));
    final shop = target.type == 'shop' || target.type == 'product';
    return BlockedUser(
      id: 'block-${blocks.length}',
      blockedType: shop ? 'seller' : 'customer',
      displayName: target.authorName ?? 'Anonymous',
      shopIds: shop ? const ['shop-1'] : const [],
    );
  }

  @override
  Future<List<BlockedUser>> listBlocked() async => const [];

  @override
  Future<void> unblock(String blockId) async {}
}

class _FakeCatalog implements CatalogRepository {
  int clears = 0;

  @override
  void clearCache() => clears++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  required ContentRef target,
  required _FakeModeration moderation,
  _FakeCatalog? catalog,
  bool signedIn = true,
}) async {
  tester.view.physicalSize = const Size(390 * 3, 900 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      fakeAuth(
        customer: signedIn ? {'id': 'c1', 'email': 'jane@example.test'} : null,
      ),
      moderationRepositoryProvider.overrideWithValue(moderation),
      catalogRepositoryProvider.overrideWithValue(catalog ?? _FakeCatalog()),
    ],
  );
  addTearDown(container.dispose);
  container.read(authProvider);
  await tester.pump();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: Center(child: ContentActionsButton(target: target)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  group('models', () {
    test('a blocked shop carries its shop ids', () {
      final user = BlockedUser.fromJson({
        'id': 'b1',
        'blocked_type': 'seller',
        'display_name': ' Rose & Co ',
        'shop_ids': ['s1', 's2'],
        'created_at': '2026-12-01T10:00:00Z',
      });
      expect(user.isShop, isTrue);
      expect(user.displayName, 'Rose & Co');
      expect(user.shopIds, ['s1', 's2']);
      expect(user.createdAt, isNotNull);
    });

    test('a nameless block reads as Anonymous', () {
      final user = BlockedUser.fromJson({'id': 'b2', 'display_name': ''});
      expect(user.displayName, 'Anonymous');
      expect(user.isShop, isFalse);
      expect(user.shopIds, isEmpty);
    });

    test('a message blocks the shop it came from', () {
      const shop = ContentRef.shop('s1', authorName: 'Rose & Co');
      const message = ContentRef.message('m1', blockVia: shop);
      expect(message.canBlock, isTrue);
      expect(message.blocksShop, isTrue);
      expect(message.blockTarget.type, 'shop');
      expect(const ContentRef.message('m2').canBlock, isFalse);
      expect(const ContentRef.reelComment('c1').authorLabel, 'this person');
    });

    test('blocked shops drop off the shelf', () {
      Gift gift(String id, String shop) => Gift(
        id: id,
        name: id,
        priceAmount: 1000,
        currency: 'USD',
        image: '',
        shopId: shop,
      );
      final shelf = withoutBlockedShops(
        [gift('a', 's1'), gift('b', 's2')],
        {'s1'},
      );
      expect(shelf.map((g) => g.id), ['b']);
    });
  });

  testWidgets('a guest is asked to sign in, and nothing is sent', (
    tester,
  ) async {
    final moderation = _FakeModeration();
    await _pump(
      tester,
      target: const ContentRef.reelComment('c1', authorName: 'Sam'),
      moderation: moderation,
      signedIn: false,
    );

    await tester.tap(find.byKey(const Key('content-actions-reel_comment-c1')));
    await tester.pumpAndSettle();

    expect(find.text('Sign in to report or block'), findsOneWidget);
    expect(find.byKey(const Key('moderation-report')), findsNothing);
    expect(moderation.reports, isEmpty);
  });

  testWidgets('reporting a comment, and blocking its author in one step', (
    tester,
  ) async {
    final moderation = _FakeModeration();
    final container = await _pump(
      tester,
      target: const ContentRef.reelComment('c1', authorName: 'Sam'),
      moderation: moderation,
    );

    await tester.tap(find.byKey(const Key('content-actions-reel_comment-c1')));
    await tester.pumpAndSettle();
    expect(find.text('Report comment'), findsOneWidget);
    expect(find.text('Block Sam'), findsOneWidget);

    await tester.tap(find.byKey(const Key('moderation-report')));
    await tester.pumpAndSettle();

    // Nothing can be sent before a reason is picked.
    final submit = find.byKey(const Key('report-submit'));
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);

    await tester.tap(find.byKey(const Key('report-reason-harassment')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('report-details')),
      'Keeps insulting people',
    );
    await tester.ensureVisible(find.byKey(const Key('report-also-block')));
    await tester.tap(find.byKey(const Key('report-also-block')));
    await tester.pump();
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(moderation.reports, [
      ('reel_comment', 'c1', 'harassment', 'Keeps insulting people'),
    ]);
    expect(moderation.blocks, [('reel_comment', 'c1', 'harassment')]);
    expect(find.text('Report sent'), findsOneWidget);
    expect(find.textContaining('within 24 hours'), findsOneWidget);
    expect(find.textContaining('You also blocked Sam'), findsOneWidget);
    expect(container.read(blockedUsersProvider).valueOrNull?.map((u) => u.id), [
      'block-1',
    ]);
  });

  testWidgets('blocking the shop behind a gift hides its gifts at once', (
    tester,
  ) async {
    final moderation = _FakeModeration();
    final catalog = _FakeCatalog();
    final container = await _pump(
      tester,
      target: const ContentRef.product('p1', authorName: 'Rose & Co'),
      moderation: moderation,
      catalog: catalog,
    );

    await tester.tap(find.byKey(const Key('content-actions-product-p1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('moderation-block')));
    await tester.pumpAndSettle();

    expect(find.text('Block Rose & Co?'), findsOneWidget);
    expect(
      find.textContaining("won't see their gifts or reels"),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('block-confirm')));
    await tester.pumpAndSettle();

    expect(moderation.blocks, [('product', 'p1', null)]);
    expect(moderation.reports, isEmpty);
    expect(container.read(blockedShopIdsProvider), {'shop-1'});
    expect(catalog.clears, 1);
    expect(find.textContaining('You blocked Rose & Co'), findsOneWidget);
  });
}

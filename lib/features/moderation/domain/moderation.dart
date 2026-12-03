/// Something someone else posted that can be reported, and whose author can
/// be blocked.
class ContentRef {
  const ContentRef({
    required this.type,
    required this.id,
    required this.noun,
    this.authorName,
    this.canBlock = true,
    this.blockVia,
  });

  /// A comment on a reel.
  const ContentRef.reelComment(this.id, {this.authorName})
    : type = 'reel_comment',
      noun = 'comment',
      canBlock = true,
      blockVia = null;

  /// A product review.
  const ContentRef.review(this.id, {this.authorName})
    : type = 'review',
      noun = 'review',
      canBlock = true,
      blockVia = null;

  /// A shop's reel. Blocking blocks the shop.
  const ContentRef.reel(this.id, {this.authorName})
    : type = 'reel',
      noun = 'reel',
      canBlock = true,
      blockVia = null;

  /// A gift. Blocking blocks the shop that sells it.
  const ContentRef.product(this.id, {this.authorName})
    : type = 'product',
      noun = 'gift',
      canBlock = true,
      blockVia = null;

  /// A shop.
  const ContentRef.shop(this.id, {this.authorName})
    : type = 'shop',
      noun = 'shop',
      canBlock = true,
      blockVia = null;

  /// A chat message from the other person. [blockVia] names who a block
  /// applies to, such as the shop on the other side of the chat.
  const ContentRef.message(this.id, {this.authorName, this.blockVia})
    : type = 'message',
      noun = 'message',
      canBlock = blockVia != null;

  /// The API's target_type.
  final String type;
  final String id;

  /// What the content is called in copy: "Report comment".
  final String noun;

  /// Who posted it, as the viewer sees them. Null hides the name in copy.
  final String? authorName;

  final bool canBlock;

  /// Blocks go through this target instead, when set.
  final ContentRef? blockVia;

  /// What a block is sent for.
  ContentRef get blockTarget => blockVia ?? this;

  /// Whether a block hides a shop (its gifts and reels) rather than a person.
  bool get blocksShop => switch (blockTarget.type) {
    'reel' || 'product' || 'shop' => true,
    _ => false,
  };

  /// "Rob", or a fallback that still reads well.
  String get authorLabel {
    final name = authorName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    return blocksShop ? 'this shop' : 'this person';
  }
}

/// A reason to report, as the API names it.
class ReportReason {
  const ReportReason(this.code, this.label, this.hint);

  final String code;
  final String label;
  final String hint;

  static const all = <ReportReason>[
    ReportReason(
      'harassment',
      'Harassment or bullying',
      'Insults, threats or targeting someone',
    ),
    ReportReason(
      'hate',
      'Hate speech',
      'Attacks on race, religion, gender, sexuality or disability',
    ),
    ReportReason('sexual', 'Nudity or sexual content', ''),
    ReportReason('violence', 'Violence or dangerous acts', ''),
    ReportReason(
      'spam',
      'Spam or misleading',
      'Ads, fake reviews or repeated posts',
    ),
    ReportReason(
      'scam',
      'Scam or fraud',
      'Asking for payment or details off SendAGift',
    ),
    ReportReason('illegal', 'Illegal or prohibited item', ''),
    ReportReason('other', 'Something else', ''),
  ];
}

/// Someone the signed-in customer blocked.
class BlockedUser {
  const BlockedUser({
    required this.id,
    required this.blockedType,
    required this.displayName,
    required this.shopIds,
    this.sellerId,
    this.createdAt,
  });

  final String id;

  /// customer, seller or guest.
  final String blockedType;
  final String displayName;
  final String? sellerId;

  /// The blocked seller's shops, so their gifts and reels can be hidden.
  final List<String> shopIds;
  final DateTime? createdAt;

  bool get isShop => blockedType == 'seller';

  factory BlockedUser.fromJson(Map<String, dynamic> json) {
    final shops = json['shop_ids'];
    return BlockedUser(
      id: json['id'] as String? ?? '',
      blockedType: json['blocked_type'] as String? ?? 'customer',
      displayName: (json['display_name'] as String?)?.trim().isNotEmpty == true
          ? (json['display_name'] as String).trim()
          : 'Anonymous',
      sellerId: json['seller_id'] as String?,
      shopIds: shops is List
          ? shops.whereType<String>().toList(growable: false)
          : const [],
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
    );
  }
}

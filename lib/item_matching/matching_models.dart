/// Data shapes returned by the Django item-matching API (`/item-matching/api/`).
/// Decimal fields stay as strings so prices keep their exact server value.
library;

/// Dashboard tabs, same keys as `item_matching/tabs.py` on the web.
enum MatchingTab {
  incoming('incoming', 'Incoming Requests'),
  sent('sent', 'Sent Requests'),
  offersReceived('offers_received', 'Incoming Offers'),
  offersSent('offers_sent', 'Sent Offers');

  const MatchingTab(this.key, this.label);

  final String key;
  final String label;

  /// Request tabs hold [ItemRequest]; offer tabs hold [ItemOffer].
  bool get isRequestTab => this == incoming || this == sent;

  /// The user is the receiving party here, so accept/reject apply.
  bool get isActionable => this == incoming || this == offersReceived;

  /// Subtitle in the navbar Activity popover (`short` in tabs.py).
  String get short => switch (this) {
    incoming => 'People asking for your items',
    sent => 'Items you asked for',
    offersReceived => 'Items offered for your wanted posts',
    offersSent => 'Your items offered to wanted posts',
  };
}

/// Shared by requests and offers: pending, accepted, rejected,
/// cancelled (request) or withdrawn (offer).
enum MatchingStatus {
  pending,
  accepted,
  rejected,
  cancelled,
  withdrawn,
  unknown;

  static MatchingStatus parse(Object? value) {
    return MatchingStatus.values.firstWhere(
      (status) => status.name == value,
      orElse: () => MatchingStatus.unknown,
    );
  }

  String get label => switch (this) {
    MatchingStatus.pending => 'Pending',
    MatchingStatus.accepted => 'Accepted',
    MatchingStatus.rejected => 'Rejected',
    MatchingStatus.cancelled => 'Cancelled',
    MatchingStatus.withdrawn => 'Withdrawn',
    MatchingStatus.unknown => 'Unknown',
  };

  bool get isPending => this == MatchingStatus.pending;
}

/// Buttons on a dashboard card. Same rules as the web dashboard:
/// only pending rows have buttons.
enum MatchingAction {
  accept('Accept'),
  reject('Reject'),
  cancel('Cancel'),
  withdraw('Withdraw');

  const MatchingAction(this.label);

  final String label;

  static List<MatchingAction> forRow(MatchingTab tab, MatchingStatus status) {
    if (!status.isPending) return const [];
    return switch (tab) {
      MatchingTab.incoming ||
      MatchingTab.offersReceived => const [accept, reject],
      MatchingTab.sent => const [cancel],
      MatchingTab.offersSent => const [withdraw],
    };
  }

  /// Accept and reject decide for the other person; cancel and withdraw
  /// only undo the user's own request or offer.
  bool get isPrimary => this == accept;
}

/// Footer text of a card, following `templates/item_matching/dashboard.html`.
/// Accepted rows show the contact block instead, so this returns null.
String? matchingStatusMessage(MatchingTab tab, MatchingStatus status) {
  final isRequest = tab.isRequestTab;
  return switch (status) {
    MatchingStatus.pending => switch (tab) {
      MatchingTab.incoming ||
      MatchingTab.offersReceived => 'Waiting for your decision.',
      MatchingTab.sent => 'Waiting for the item owner\u2019s decision.',
      MatchingTab.offersSent =>
        'Waiting for the wanted post owner\u2019s decision.',
    },
    MatchingStatus.accepted || MatchingStatus.unknown => null,
    MatchingStatus.rejected =>
      isRequest ? 'This request was rejected.' : 'This offer was rejected.',
    MatchingStatus.cancelled =>
      isRequest ? 'This request was cancelled.' : 'This offer was cancelled.',
    MatchingStatus.withdrawn => 'This offer was withdrawn.',
  };
}

/// Counterpart phone number. The server only sends it once a match is
/// accepted, and only when that person has filled it in their profile.
/// The server's `wa_url` field is ignored on purpose.
class MatchingContact {
  const MatchingContact({required this.phone});

  final String phone;

  static MatchingContact? maybe(Object? json) {
    if (json is! Map) return null;
    final phone = json['phone']?.toString().trim() ?? '';
    return phone.isEmpty ? null : MatchingContact(phone: phone);
  }
}

/// Someone asks an owner for one of their catalogue items.
class ItemRequest {
  const ItemRequest({
    required this.id,
    required this.itemId,
    required this.itemTitle,
    required this.ownerUsername,
    required this.requesterId,
    required this.requesterUsername,
    required this.offeredItemId,
    required this.offerPrice,
    required this.message,
    required this.status,
    required this.contact,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ItemRequest.fromJson(Map<String, dynamic> json) {
    return ItemRequest(
      id: _int(json['id'])!,
      itemId: _int(json['item'])!,
      itemTitle: json['item_title']?.toString() ?? '',
      ownerUsername: json['owner_username']?.toString() ?? '',
      requesterId: _int(json['requester']),
      requesterUsername: json['requester_username']?.toString() ?? '',
      offeredItemId: _int(json['offered_item']),
      offerPrice: json['offer_price']?.toString(),
      message: json['message']?.toString() ?? '',
      status: MatchingStatus.parse(json['status']),
      contact: MatchingContact.maybe(json['contact']),
      createdAt: _date(json['created_at']),
      updatedAt: _date(json['updated_at']),
    );
  }

  final int id;
  final int itemId;
  final String itemTitle;
  final String ownerUsername;
  final int? requesterId;
  final String requesterUsername;

  /// Set for swap listings.
  final int? offeredItemId;

  /// Set for sale listings, e.g. "45000.00".
  final String? offerPrice;
  final String message;
  final MatchingStatus status;
  final MatchingContact? contact;
  final DateTime? createdAt;
  final DateTime? updatedAt;
}

/// Someone offers an item (or a photo) for a wanted post.
class ItemOffer {
  const ItemOffer({
    required this.id,
    required this.wantedPostId,
    required this.wantedTitle,
    required this.itemId,
    required this.title,
    required this.imageUrl,
    required this.offeredPrice,
    required this.priceDisplay,
    required this.offererId,
    required this.offererUsername,
    required this.message,
    required this.status,
    required this.contact,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ItemOffer.fromJson(Map<String, dynamic> json) {
    return ItemOffer(
      id: _int(json['id'])!,
      wantedPostId: json['wanted_post']?.toString() ?? '',
      wantedTitle: json['wanted_title']?.toString() ?? '',
      itemId: _int(json['item']),
      title: json['title']?.toString() ?? '',
      imageUrl: _blankToNull(json['image_url']),
      offeredPrice: json['offered_price']?.toString(),
      priceDisplay: json['price_display']?.toString() ?? '',
      offererId: _int(json['offerer']),
      offererUsername: json['offerer_username']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
      status: MatchingStatus.parse(json['status']),
      contact: MatchingContact.maybe(json['contact']),
      createdAt: _date(json['created_at']),
      updatedAt: _date(json['updated_at']),
    );
  }

  final int id;
  final String wantedPostId;
  final String wantedTitle;

  /// Null for photo offers.
  final int? itemId;
  final String title;
  final String? imageUrl;
  final String? offeredPrice;
  final String priceDisplay;
  final int? offererId;
  final String offererUsername;
  final String message;
  final MatchingStatus status;
  final MatchingContact? contact;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isPhotoOffer => itemId == null;
}

/// A suggested item ↔ wanted post pairing with its score and reasons.
class MatchSuggestion {
  const MatchSuggestion({
    required this.score,
    required this.reasons,
    required this.itemId,
    required this.itemTitle,
    required this.itemPriceDisplay,
    required this.wantedId,
    required this.wantedTitle,
    required this.wantedBudget,
  });

  factory MatchSuggestion.fromJson(Map<String, dynamic> json) {
    final reasons = json['reasons'];
    return MatchSuggestion(
      score: _int(json['score']) ?? 0,
      reasons: reasons is List
          ? reasons.map((reason) => reason.toString()).toList()
          : const [],
      itemId: _int(json['item_id'])!,
      itemTitle: json['item_title']?.toString() ?? '',
      itemPriceDisplay: json['item_price_display']?.toString() ?? '',
      wantedId: json['wanted_id']?.toString() ?? '',
      wantedTitle: json['wanted_title']?.toString() ?? '',
      wantedBudget: json['wanted_budget']?.toString(),
    );
  }

  final int score;
  final List<String> reasons;
  final int itemId;
  final String itemTitle;
  final String itemPriceDisplay;
  final String wantedId;
  final String wantedTitle;
  final String? wantedBudget;
}

/// One of the user's own listings, offered to a wanted post.
class OwnItem {
  const OwnItem({
    required this.id,
    required this.title,
    required this.priceDisplay,
    required this.imageUrl,
    required this.status,
  });

  factory OwnItem.fromJson(Map<String, dynamic> json) {
    return OwnItem(
      id: _int(json['id'])!,
      title: json['title']?.toString() ?? '',
      priceDisplay: json['price_display']?.toString() ?? '',
      imageUrl: _blankToNull(json['image_url']),
      status: json['status']?.toString() ?? '',
    );
  }

  final int id;
  final String title;
  final String priceDisplay;
  final String? imageUrl;
  final String status;

  /// Only available items can be offered (same rule as the web form).
  bool get isAvailable => status == 'available';
}

/// Total and pending rows of one tab, for the navbar Activity popover.
class MatchingTabStat {
  const MatchingTabStat({
    required this.tab,
    required this.total,
    required this.pending,
  });

  final MatchingTab tab;
  final int total;
  final int pending;
}

/// Same numbers as the web navbar: rows that need the user's action
/// (pending incoming requests/offers) and rows waiting for the other side.
class MatchingSummary {
  const MatchingSummary(this.tabs);

  factory MatchingSummary.fromDashboards(List<MatchingDashboard> dashboards) {
    return MatchingSummary([
      for (final dashboard in dashboards)
        MatchingTabStat(
          tab: dashboard.tab,
          total: dashboard.requests.length + dashboard.offers.length,
          pending: [
            ...dashboard.requests.map((row) => row.status),
            ...dashboard.offers.map((row) => row.status),
          ].where((status) => status.isPending).length,
        ),
    ]);
  }

  final List<MatchingTabStat> tabs;

  int get total => tabs.fold(0, (sum, tab) => sum + tab.total);
  int get actionNeeded => tabs
      .where((tab) => tab.tab.isActionable)
      .fold(0, (sum, tab) => sum + tab.pending);
  int get waiting => tabs
      .where((tab) => !tab.tab.isActionable)
      .fold(0, (sum, tab) => sum + tab.pending);
}

/// One dashboard tab. Exactly one of the lists is filled, by [tab].
class MatchingDashboard {
  const MatchingDashboard({
    required this.tab,
    this.requests = const [],
    this.offers = const [],
  });

  factory MatchingDashboard.fromJson(Map<String, dynamic> json) {
    final tab = MatchingTab.values.firstWhere(
      (value) => value.key == json['tab'],
      orElse: () => MatchingTab.incoming,
    );
    final results = (json['results'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    return tab.isRequestTab
        ? MatchingDashboard(
            tab: tab,
            requests: results.map(ItemRequest.fromJson).toList(),
          )
        : MatchingDashboard(
            tab: tab,
            offers: results.map(ItemOffer.fromJson).toList(),
          );
  }

  final MatchingTab tab;
  final List<ItemRequest> requests;
  final List<ItemOffer> offers;

  bool get isEmpty => requests.isEmpty && offers.isEmpty;
}

int? _int(Object? value) =>
    value is int ? value : int.tryParse(value?.toString() ?? '');

DateTime? _date(Object? value) =>
    value == null ? null : DateTime.tryParse(value.toString());

String? _blankToNull(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

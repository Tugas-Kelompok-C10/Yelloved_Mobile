import 'package:flutter/material.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_fonts.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';
import 'package:yelloved_mobile/widgets/top_nav.dart';

import 'matching_api.dart';
import 'matching_models.dart';

/// The Activity page (Item Matching & Exchange), laid out like the web's
/// `templates/item_matching/dashboard.html`: heading, pill tabs, a tab intro
/// card, then one card per request/offer (or an empty card).
class MatchingPage extends StatefulWidget {
  const MatchingPage({
    super.key,
    this.api,
    this.initialTab = MatchingTab.incoming,
  });

  /// Injected in tests. When null the page builds and closes its own client.
  final MatchingApi? api;

  /// Tab opened first, e.g. from the navbar Activity popover.
  final MatchingTab initialTab;

  @override
  State<MatchingPage> createState() => _MatchingPageState();
}

class _MatchingPageState extends State<MatchingPage> {
  MatchingApi? _api;
  late MatchingTab _tab = widget.initialTab;

  /// All four tabs, loaded together so the pills can show pending counts.
  Future<List<MatchingDashboard>>? _data;
  String? _authorization;

  /// Ids of rows with an action in progress, so buttons can't be tapped twice.
  final _busy = <int>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = AppSessionScope.of(context);
    _api ??= widget.api ?? MatchingApi(session: session);
    // Reload when the account changes (login, logout, switch).
    if (session.authorizationHeader != _authorization) {
      _authorization = session.authorizationHeader;
      _data = _authorization == null ? null : _load();
    }
  }

  @override
  void dispose() {
    if (widget.api == null) _api?.close();
    super.dispose();
  }

  Future<List<MatchingDashboard>> _load() =>
      Future.wait(MatchingTab.values.map(_api!.fetchDashboard));

  /// One action can change rows in other tabs too (accepting rejects the
  /// other requests), so every tab is reloaded.
  Future<void> _refresh() async {
    if (!mounted || _authorization == null) return;
    final future = _load();
    setState(() => _data = future);
    try {
      await future;
    } catch (_) {
      // Shown by the FutureBuilder.
    }
  }

  Future<void> _run(MatchingAction action, int id) async {
    final tab = _tab;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.lightYellow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSizes.radius),
        ),
        title: Text(_confirmTitle(tab, action)),
        content: Text(_confirmBody(tab, action)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action.label),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy.add(id));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _call(tab, action, id);
      messenger.showSnackBar(
        SnackBar(content: Text(_doneMessage(tab, action))),
      );
      await _refresh();
    } on MatchingApiException catch (error) {
      if (!mounted) return;
      if (error.isUnauthorized) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Your session has expired. Please log in again.'),
          ),
        );
        AppSessionScope.of(context).signOut();
        return;
      }
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
      // 409: someone else changed this row first; show the latest state.
      if (error.isConflict) await _refresh();
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('$error')));
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  Future<Object> _call(MatchingTab tab, MatchingAction action, int id) {
    final api = _api!;
    if (tab.isRequestTab) {
      return switch (action) {
        MatchingAction.accept => api.acceptRequest(id),
        MatchingAction.reject => api.rejectRequest(id),
        MatchingAction.cancel => api.cancelRequest(id),
        MatchingAction.withdraw => throw StateError(
          'Requests cannot be withdrawn',
        ),
      };
    }
    return switch (action) {
      MatchingAction.accept => api.acceptOffer(id),
      MatchingAction.reject => api.rejectOffer(id),
      MatchingAction.withdraw => api.withdrawOffer(id),
      MatchingAction.cancel => throw StateError('Use withdraw for offers'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final session = AppSessionScope.of(context);
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          const CustomTopNav(),
          Expanded(
            child: session.isAuthenticated
                ? FutureBuilder<List<MatchingDashboard>>(
                    future: _data,
                    builder: (context, snapshot) => _body(snapshot),
                  )
                : ListView(
                    padding: _pagePadding,
                    children: const [_Heading(), _LoginPrompt()],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _body(AsyncSnapshot<List<MatchingDashboard>> snapshot) {
    final dashboards = snapshot.connectionState == ConnectionState.done
        ? snapshot.data
        : null;
    final current = dashboards?.firstWhere((d) => d.tab == _tab);
    final children = <Widget>[
      const _Heading(),
      _TabPills(
        selected: _tab,
        pending: {
          for (final dashboard in dashboards ?? const <MatchingDashboard>[])
            dashboard.tab: _pendingOf(dashboard),
        },
        onSelected: (tab) => setState(() => _tab = tab),
      ),
      const SizedBox(height: 20),
      _TabIntro(
        tab: _tab,
        total: current == null ? null : _totalOf(current),
        pending: current == null ? 0 : _pendingOf(current),
      ),
      const SizedBox(height: 16),
    ];

    if (snapshot.connectionState != ConnectionState.done) {
      children.add(
        const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    } else if (snapshot.hasError) {
      children.add(_ErrorState(error: snapshot.error!, onRetry: _refresh));
    } else if (_totalOf(current!) == 0) {
      children.add(_EmptyCard(text: _tabInfo[_tab]!.empty));
    } else if (_tab.isRequestTab) {
      for (final request in current.requests) {
        children.add(
          _RequestCard(
            request: request,
            tab: _tab,
            busy: _busy.contains(request.id),
            onAction: (action) => _run(action, request.id),
          ),
        );
      }
    } else {
      for (final offer in current.offers) {
        children.add(
          _OfferCard(
            offer: offer,
            tab: _tab,
            imageUrl: _api!.absoluteUrl(offer.imageUrl),
            busy: _busy.contains(offer.id),
            onAction: (action) => _run(action, offer.id),
          ),
        );
      }
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: _pagePadding,
        children: children,
      ),
    );
  }
}

const _pagePadding = EdgeInsets.fromLTRB(20, 16, 20, 32);

int _totalOf(MatchingDashboard dashboard) =>
    dashboard.requests.length + dashboard.offers.length;

int _pendingOf(MatchingDashboard dashboard) => [
  ...dashboard.requests.map((row) => row.status),
  ...dashboard.offers.map((row) => row.status),
].where((status) => status.isPending).length;

/// "Activity" + subtitle, like the web's `.orders-heading`.
class _Heading extends StatelessWidget {
  const _Heading();

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (canPop) ...[
            IconButton(
              tooltip: 'Back',
              onPressed: () => Navigator.maybePop(context),
              icon: const Icon(Icons.arrow_back),
              color: AppColors.violet,
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 4),
          ],
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Activity',
                  style: TextStyle(
                    fontFamily: AppFonts.heading,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: AppColors.violet,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Manage item requests and offers for wanted posts in one '
                  'place.',
                  style: TextStyle(color: AppColors.gray),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pill tabs, like the web's `.orders-tabs` (dark pill = active).
class _TabPills extends StatelessWidget {
  const _TabPills({
    required this.selected,
    required this.pending,
    required this.onSelected,
  });

  final MatchingTab selected;
  final Map<MatchingTab, int> pending;
  final ValueChanged<MatchingTab> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final tab in MatchingTab.values) ...[
            _Pill(
              label: tab.label,
              pending: pending[tab] ?? 0,
              active: tab == selected,
              onTap: () => onSelected(tab),
            ),
            if (tab != MatchingTab.values.last) const SizedBox(width: 10),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.pending,
    required this.active,
    required this.onTap,
  });

  final String label;
  final int pending;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = active ? AppColors.lightPaper : AppColors.violet;
    return Semantics(
      selected: active,
      button: true,
      child: Material(
        color: active ? AppColors.violet : AppColors.lightPaper,
        shape: const StadiumBorder(
          side: BorderSide(color: AppColors.violet),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (pending > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: active ? AppColors.lightYellow : AppColors.violet,
                      borderRadius: BorderRadius.circular(AppSizes.radiusPill),
                    ),
                    child: Text(
                      '$pending',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: active ? AppColors.violet : AppColors.lightPaper,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bordered card used by the intro, empty state and rows.
BoxDecoration _cardDecoration() => BoxDecoration(
  color: AppColors.lightPaper,
  borderRadius: BorderRadius.circular(AppSizes.radius + 4),
  border: Border.all(color: AppColors.border),
);

/// Tab title, count and description, like the web's `.matching-tab-intro`.
class _TabIntro extends StatelessWidget {
  const _TabIntro({
    required this.tab,
    required this.total,
    required this.pending,
  });

  final MatchingTab tab;
  final int? total;
  final int pending;

  @override
  Widget build(BuildContext context) {
    final count = total == null
        ? ''
        : '$total total${pending > 0 ? ' · $pending pending' : ''}';
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  tab.label,
                  style: const TextStyle(
                    fontFamily: AppFonts.heading,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.violet,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                count,
                style: const TextStyle(fontSize: 13, color: AppColors.gray),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _tabInfo[tab]!.description,
            style: const TextStyle(color: AppColors.gray, height: 1.5),
          ),
        ],
      ),
    );
  }
}

/// "Nothing here yet." card, like the web's `.orders-empty`.
class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          const CircleAvatar(
            radius: 32,
            backgroundColor: AppColors.lightBlue,
            child: Icon(Icons.schedule, size: 28, color: AppColors.violet),
          ),
          const SizedBox(height: 20),
          const Text(
            'Nothing here yet.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppFonts.heading,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.violet,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.gray, fontSize: 15),
          ),
        ],
      ),
    );
  }
}

class _LoginPrompt extends StatelessWidget {
  const _LoginPrompt();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          const CircleAvatar(
            radius: 32,
            backgroundColor: AppColors.lightBlue,
            child: Icon(Icons.lock_outline, size: 28, color: AppColors.violet),
          ),
          const SizedBox(height: 16),
          const Text(
            'Login to see your requests and offers.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.pushNamed(context, '/account'),
            child: const Text('Login'),
          ),
        ],
      ),
    );
  }
}

/// Copy taken from `item_matching/tabs.py` on the web. The web's mention of
/// "Continue to Transaction" is left out until the app has that step.
const _tabInfo = <MatchingTab, ({String description, String empty})>{
  MatchingTab.incoming: (
    description:
        'People who asked for your items. Accept a request to mark the item '
        'as unavailable and reveal the requester\'s contact, or reject it if '
        'it is not a good fit. Once a request is accepted, other requests for '
        'the same item are rejected automatically.',
    empty: 'Requests from other people for your items will appear here.',
  ),
  MatchingTab.sent: (
    description:
        'Items owned by other people that you requested. Track their status '
        'here, cancel while a request is still pending, and see the owner\'s '
        'contact once it is accepted.',
    empty: 'Requests you send to item owners will appear here.',
  ),
  MatchingTab.offersReceived: (
    description:
        'Items other people offered for your wanted posts. Accept the best '
        'match and your wanted post becomes matched, while the other offers '
        'are rejected.',
    empty: 'Item offers for your wanted posts will appear here.',
  ),
  MatchingTab.offersSent: (
    description:
        'Your items that you offered to other people\'s wanted posts. '
        'Withdraw an offer while it is still pending, and see the wanted post '
        'owner\'s contact once it is accepted.',
    empty: 'Items you offer to other people\'s wanted posts will appear here.',
  ),
};

String _confirmTitle(MatchingTab tab, MatchingAction action) {
  final noun = tab.isRequestTab ? 'request' : 'offer';
  return '${action.label} this $noun?';
}

String _confirmBody(MatchingTab tab, MatchingAction action) {
  return switch ((tab, action)) {
    (MatchingTab.incoming, MatchingAction.accept) =>
      'Your item will be marked as unavailable and other pending requests '
          'for it will be rejected. The requester’s contact will be shown.',
    (MatchingTab.offersReceived, MatchingAction.accept) =>
      'Your wanted post will be marked as matched and other pending offers '
          'will be rejected. The offerer’s contact will be shown.',
    (_, MatchingAction.reject) => 'The other person will see it as rejected.',
    (_, MatchingAction.cancel) =>
      'The item owner will no longer see it as pending.',
    (_, MatchingAction.withdraw) =>
      'The wanted post owner will no longer see it as pending.',
    _ => 'This cannot be undone.',
  };
}

String _doneMessage(MatchingTab tab, MatchingAction action) {
  final noun = tab.isRequestTab ? 'Request' : 'Offer';
  final verb = switch (action) {
    MatchingAction.accept => 'accepted',
    MatchingAction.reject => 'rejected',
    MatchingAction.cancel => 'cancelled',
    MatchingAction.withdraw => 'withdrawn',
  };
  return '$noun $verb.';
}

/// Whose phone number an accepted card shows.
String _contactLabel(MatchingTab tab) => switch (tab) {
  MatchingTab.incoming => 'Requester’s contact',
  MatchingTab.sent => 'Owner’s contact',
  MatchingTab.offersReceived => 'Offerer’s contact',
  MatchingTab.offersSent => 'Wanted post owner’s contact',
};

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.tab,
    required this.busy,
    required this.onAction,
  });

  final ItemRequest request;
  final MatchingTab tab;
  final bool busy;
  final ValueChanged<MatchingAction> onAction;

  @override
  Widget build(BuildContext context) {
    final offer = formatRupiah(request.offerPrice);
    return _ActivityCard(
      reference: 'RQ-${request.id.toString().padLeft(4, '0')}',
      referenceLabel: 'Request ID',
      date: request.createdAt,
      image: null,
      placeholderIcon: Icons.inventory_2_outlined,
      title: request.itemTitle,
      meta: tab == MatchingTab.incoming
          ? ('Requested by ', request.requesterUsername)
          : ('Owner: ', request.ownerUsername),
      notes: [
        if (request.offeredItemId != null)
          'Swap offer: one of their items in exchange',
      ],
      message: request.message,
      status: request.status,
      priceLabel: offer == null ? null : 'Offer',
      price: offer,
      footer: _CardFooter(
        tab: tab,
        status: request.status,
        contact: request.contact,
        busy: busy,
        onAction: onAction,
      ),
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.offer,
    required this.tab,
    required this.imageUrl,
    required this.busy,
    required this.onAction,
  });

  final ItemOffer offer;
  final MatchingTab tab;
  final String? imageUrl;
  final bool busy;
  final ValueChanged<MatchingAction> onAction;

  @override
  Widget build(BuildContext context) {
    return _ActivityCard(
      reference: 'OF-${offer.id.toString().padLeft(4, '0')}',
      referenceLabel: 'Offer ID',
      date: offer.createdAt,
      image: imageUrl,
      placeholderIcon: offer.isPhotoOffer
          ? Icons.photo_camera_outlined
          : Icons.inventory_2_outlined,
      title: offer.title,
      meta: tab == MatchingTab.offersReceived
          ? ('Offered by ', offer.offererUsername)
          : null,
      notes: ['For wanted post: ${offer.wantedTitle}'],
      message: offer.message,
      status: offer.status,
      priceLabel: offer.priceDisplay.isEmpty ? null : 'Price',
      price: offer.priceDisplay.isEmpty ? null : offer.priceDisplay,
      footer: _CardFooter(
        tab: tab,
        status: offer.status,
        contact: offer.contact,
        busy: busy,
        onAction: onAction,
      ),
    );
  }
}

/// One request/offer, like the web's `.order-card`: ID and date on top,
/// item and status in the middle, decision or contact and buttons below.
class _ActivityCard extends StatelessWidget {
  const _ActivityCard({
    required this.reference,
    required this.referenceLabel,
    required this.date,
    required this.image,
    required this.placeholderIcon,
    required this.title,
    required this.meta,
    required this.notes,
    required this.message,
    required this.status,
    required this.priceLabel,
    required this.price,
    required this.footer,
  });

  final String reference;
  final String referenceLabel;
  final DateTime? date;
  final String? image;
  final IconData placeholderIcon;
  final String title;

  /// Label and username, e.g. ('Requested by ', 'cindy').
  final (String, String)? meta;
  final List<String> notes;
  final String message;
  final MatchingStatus status;
  final String? priceLabel;
  final String? price;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 18,
                  backgroundColor: AppColors.lightYellow,
                  child: Icon(
                    Icons.swap_horiz,
                    size: 20,
                    color: AppColors.violet,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        referenceLabel,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.gray,
                        ),
                      ),
                      Text(
                        reference,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.violet,
                        ),
                      ),
                    ],
                  ),
                ),
                if (date != null)
                  Text(
                    formatDate(date!),
                    style: const TextStyle(fontSize: 12, color: AppColors.gray),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Thumbnail(url: image, icon: placeholderIcon),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: AppColors.violet,
                        ),
                      ),
                      if (meta != null) ...[
                        const SizedBox(height: 4),
                        Text.rich(
                          TextSpan(
                            text: meta!.$1,
                            children: [
                              TextSpan(
                                text: meta!.$2,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.gray,
                          ),
                        ),
                      ],
                      for (final note in notes) ...[
                        const SizedBox(height: 4),
                        Text(note, style: const TextStyle(fontSize: 13)),
                      ],
                      if (message.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.paper,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            message,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      StatusBadge(status: status),
                    ],
                  ),
                ),
                if (price != null) ...[
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        priceLabel ?? '',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.gray,
                        ),
                      ),
                      Text(
                        price!,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.violet,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Padding(padding: const EdgeInsets.all(16), child: footer),
        ],
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.url, required this.icon});

  final String? url;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: AppColors.lightBlue,
      child: Icon(icon, color: AppColors.violet),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox.square(
        dimension: 64,
        child: url == null
            ? placeholder
            : Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => placeholder,
              ),
      ),
    );
  }
}

/// Status message or contact, plus the action buttons of a pending row.
class _CardFooter extends StatelessWidget {
  const _CardFooter({
    required this.tab,
    required this.status,
    required this.contact,
    required this.busy,
    required this.onAction,
  });

  final MatchingTab tab;
  final MatchingStatus status;
  final MatchingContact? contact;
  final bool busy;
  final ValueChanged<MatchingAction> onAction;

  @override
  Widget build(BuildContext context) {
    final actions = MatchingAction.forRow(tab, status);
    final message = matchingStatusMessage(tab, status);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (status == MatchingStatus.accepted)
          _ContactBox(label: _contactLabel(tab), contact: contact)
        else if (message != null)
          Text(
            message,
            style: const TextStyle(fontSize: 13, color: AppColors.gray),
          ),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 12),
          if (busy)
            const SizedBox(
              height: 40,
              child: Align(
                alignment: Alignment.centerRight,
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final action in actions)
                    action.isPrimary
                        ? FilledButton(
                            onPressed: () => onAction(action),
                            child: Text(action.label),
                          )
                        : OutlinedButton(
                            onPressed: () => onAction(action),
                            child: Text(action.label),
                          ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// Phone number of the other party. Plain text that can be selected and
/// copied; no WhatsApp link on purpose.
class _ContactBox extends StatelessWidget {
  const _ContactBox({required this.label, required this.contact});

  final String label;
  final MatchingContact? contact;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.lightBlue,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.phone_outlined, size: 18, color: AppColors.violet),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 12, color: AppColors.gray),
                ),
                if (contact == null)
                  const Text(
                    'Contact not set yet.',
                    style: TextStyle(fontSize: 13),
                  )
                else
                  SelectableText(
                    contact!.phone,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.violet,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Status: Pending" pill, like the web's `.order-status`.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  final MatchingStatus status;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (status) {
      MatchingStatus.pending => (AppColors.lightYellow, AppColors.violet),
      MatchingStatus.accepted => (AppColors.success, Colors.white),
      MatchingStatus.rejected => (AppColors.error, Colors.white),
      _ => (AppColors.violetLightHover, AppColors.gray),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppSizes.radiusPill),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        'Status: ${status.label}',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.error, required this.onRetry});

  final Object error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final expired =
        error is MatchingApiException &&
        (error as MatchingApiException).isUnauthorized;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          const Icon(Icons.error_outline, size: 40, color: AppColors.error),
          const SizedBox(height: 12),
          Text(
            expired
                ? 'Your session has expired. Please log in again.'
                : '$error',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          if (expired)
            FilledButton(
              onPressed: () {
                AppSessionScope.of(context).signOut();
                Navigator.pushNamed(context, '/account');
              },
              child: const Text('Login'),
            )
          else
            OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

/// "45000.00" -> "Rp45.000". Returns null for null/invalid input.
String? formatRupiah(String? value) {
  final number = double.tryParse(value ?? '');
  if (number == null) return null;
  final digits = number.round().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return 'Rp$buffer';
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Local date like the web's "d M Y, H:i", e.g. "07 Dec 2026, 20:30".
String formatDate(DateTime date) {
  final local = date.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(local.day)} ${_months[local.month - 1]} ${local.year}, '
      '${two(local.hour)}:${two(local.minute)}';
}

import 'package:flutter/material.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_fonts.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';
import 'package:yelloved_mobile/widgets/top_nav.dart';

import 'matching_api.dart';
import 'matching_models.dart';

/// Item matching dashboard: the four tabs from the web.
class MatchingPage extends StatefulWidget {
  const MatchingPage({super.key, this.api});

  /// Injected in tests. When null the page builds and closes its own client.
  final MatchingApi? api;

  @override
  State<MatchingPage> createState() => _MatchingPageState();
}

class _MatchingPageState extends State<MatchingPage> {
  MatchingApi? _api;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _api ??= widget.api ?? MatchingApi(session: AppSessionScope.of(context));
  }

  @override
  void dispose() {
    if (widget.api == null) _api?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = AppSessionScope.of(context);
    return DefaultTabController(
      length: MatchingTab.values.length,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        body: Column(
          children: [
            const CustomTopNav(),
            const _Header(),
            if (session.isAuthenticated) ...[
              const _Tabs(),
              Expanded(
                child: TabBarView(
                  children: [
                    for (final tab in MatchingTab.values)
                      _TabContent(
                        // Rebuild lists when the account changes.
                        key: ValueKey(
                          '${tab.key}-${session.authorizationHeader.hashCode}',
                        ),
                        tab: tab,
                        api: _api!,
                      ),
                  ],
                ),
              ),
            ] else
              const Expanded(child: _LoginPrompt()),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back),
            color: AppColors.violet,
          ),
          const SizedBox(width: 4),
          const Expanded(
            child: Text(
              'Item Matching',
              style: TextStyle(
                fontFamily: AppFonts.heading,
                fontSize: 26,
                fontWeight: FontWeight.w700,
                color: AppColors.violet,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs();

  @override
  Widget build(BuildContext context) {
    return TabBar(
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      labelColor: AppColors.violet,
      unselectedLabelColor: AppColors.gray,
      indicatorColor: AppColors.violet,
      labelStyle: const TextStyle(
        fontFamily: AppFonts.body,
        fontWeight: FontWeight.w600,
      ),
      tabs: [for (final tab in MatchingTab.values) Tab(text: tab.label)],
    );
  }
}

class _LoginPrompt extends StatelessWidget {
  const _LoginPrompt();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 40, color: AppColors.violet),
            const SizedBox(height: 12),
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
      ),
    );
  }
}

/// One tab. Loads once, keeps its data when switching tabs,
/// and reloads on pull-to-refresh.
class _TabContent extends StatefulWidget {
  const _TabContent({super.key, required this.tab, required this.api});

  final MatchingTab tab;
  final MatchingApi api;

  @override
  State<_TabContent> createState() => _TabContentState();
}

class _TabContentState extends State<_TabContent>
    with AutomaticKeepAliveClientMixin {
  late Future<MatchingDashboard> _future;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _future = widget.api.fetchDashboard(widget.tab);
  }

  Future<void> _refresh() async {
    final future = widget.api.fetchDashboard(widget.tab);
    setState(() {
      _future = future;
    });
    try {
      await future;
    } catch (_) {
      // The error is shown by the FutureBuilder.
    }
  }

  bool _updating = false;

  Future<void> _transition(
    String label,
    Future<Object> Function() update,
  ) async {
    if (_updating) return;
    setState(() => _updating = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('$label this match?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Go back'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(label),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await update();
      if (mounted) await _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
        await _refresh();
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Widget _actions(
    Widget card,
    MatchingStatus status,
    Map<String, Future<Object> Function()> actions,
  ) {
    if (status != MatchingStatus.pending) return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        card,
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          children: [
            for (final entry in actions.entries)
              OutlinedButton(
                onPressed: _updating
                    ? null
                    : () => _transition(entry.key, entry.value),
                child: Text(entry.key),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<MatchingDashboard>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _ErrorState(error: snapshot.error!, onRetry: _refresh);
        }
        final dashboard = snapshot.data!;
        final cards = <Widget>[
          if (widget.tab.isRequestTab)
            for (final request in dashboard.requests)
              _actions(
                _RequestCard(request: request, tab: widget.tab),
                request.status,
                {
                  if (widget.tab.isActionable) ...{
                    'Accept': () => widget.api.acceptRequest(request.id),
                    'Reject': () => widget.api.rejectRequest(request.id),
                  } else
                    'Cancel request': () =>
                        widget.api.cancelRequest(request.id),
                },
              )
          else
            for (final offer in dashboard.offers)
              _actions(
                _OfferCard(offer: offer, tab: widget.tab, api: widget.api),
                offer.status,
                {
                  if (widget.tab.isActionable) ...{
                    'Accept': () => widget.api.acceptOffer(offer.id),
                    'Reject': () => widget.api.rejectOffer(offer.id),
                  } else
                    'Withdraw': () => widget.api.withdrawOffer(offer.id),
                },
              ),
        ];
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Text(
                _tabInfo[widget.tab]!.description,
                style: const TextStyle(color: AppColors.gray),
              ),
              const SizedBox(height: 16),
              if (cards.isEmpty)
                _EmptyState(text: _tabInfo[widget.tab]!.empty)
              else
                ...cards,
            ],
          ),
        );
      },
    );
  }
}

/// Copy taken from `item_matching/tabs.py` on the web.
const _tabInfo = <MatchingTab, ({String description, String empty})>{
  MatchingTab.incoming: (
    description: 'People asking for your items.',
    empty: 'Requests from other people for your items will appear here.',
  ),
  MatchingTab.sent: (
    description: 'Items you asked for from other people.',
    empty: 'Requests you send to item owners will appear here.',
  ),
  MatchingTab.offersReceived: (
    description: 'Items offered for your wanted posts.',
    empty: 'Item offers for your wanted posts will appear here.',
  ),
  MatchingTab.offersSent: (
    description: 'Your items offered to other people\'s wanted posts.',
    empty: 'Items you offer to other people\'s wanted posts will appear here.',
  ),
};

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, required this.tab});

  final ItemRequest request;
  final MatchingTab tab;

  @override
  Widget build(BuildContext context) {
    final who = tab == MatchingTab.incoming
        ? 'From @${request.requesterUsername}'
        : 'Owner @${request.ownerUsername}';
    final price = formatRupiah(request.offerPrice);
    return _CardShell(
      leading: const _IconBox(icon: Icons.inventory_2_outlined),
      title: request.itemTitle,
      status: request.status,
      lines: [
        who,
        if (price != null) 'Offer: $price',
        if (request.offeredItemId != null) 'Swap offer with one of their items',
        if (request.message.isNotEmpty) '"${request.message}"',
      ],
      date: request.createdAt,
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.offer, required this.tab, required this.api});

  final ItemOffer offer;
  final MatchingTab tab;
  final MatchingApi api;

  @override
  Widget build(BuildContext context) {
    final who = tab == MatchingTab.offersReceived
        ? 'From @${offer.offererUsername}'
        : 'Your offer';
    final imageUrl = api.absoluteUrl(offer.imageUrl);
    return _CardShell(
      leading: imageUrl == null
          ? _IconBox(
              icon: offer.isPhotoOffer
                  ? Icons.photo_camera_outlined
                  : Icons.swap_horiz,
            )
          : ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                imageUrl,
                width: 56,
                height: 56,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    const _IconBox(icon: Icons.broken_image_outlined),
              ),
            ),
      title: offer.title,
      status: offer.status,
      lines: [
        'For: ${offer.wantedTitle}',
        who,
        if (offer.priceDisplay.isNotEmpty) offer.priceDisplay,
        if (offer.message.isNotEmpty) '"${offer.message}"',
      ],
      date: offer.createdAt,
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({
    required this.leading,
    required this.title,
    required this.status,
    required this.lines,
    required this.date,
  });

  final Widget leading;
  final String title;
  final MatchingStatus status;
  final List<String> lines;
  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.lightPaper,
        borderRadius: BorderRadius.circular(AppSizes.radius),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          color: AppColors.violet,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusBadge(status: status),
                  ],
                ),
                const SizedBox(height: 6),
                for (final line in lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(line, style: const TextStyle(fontSize: 13)),
                  ),
                if (date != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      formatDate(date!),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.gray,
                      ),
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

class _IconBox extends StatelessWidget {
  const _IconBox({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: AppColors.lightBlue,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: AppColors.violet),
    );
  }
}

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
        status.label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          const Icon(Icons.inbox_outlined, size: 40, color: AppColors.gray),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.gray),
          ),
        ],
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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

/// Local date, e.g. "7 Dec 2026, 20:30".
String formatDate(DateTime date) {
  final local = date.toLocal();
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.day} ${_months[local.month - 1]} ${local.year}, '
      '${local.hour}:$minute';
}

import 'package:flutter/material.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';

import 'item_matching.dart';
import 'matching_api.dart';
import 'matching_models.dart';

/// Navbar "Activity" button, like the clock icon in the web navbar
/// (`templates/base.html`, `.nav-matching`): a badge with the number of
/// requests/offers that need the user's action, and a popover with a summary
/// per tab.
class ActivityNavButton extends StatefulWidget {
  const ActivityNavButton({super.key, this.api, this.color = AppColors.text});

  /// Injected in tests. When null the button builds its own client
  /// (without a client-side timeout, so it never leaves a timer behind).
  final MatchingApi? api;
  final Color color;

  @override
  State<ActivityNavButton> createState() => _ActivityNavButtonState();
}

class _ActivityNavButtonState extends State<ActivityNavButton> {
  AppSession? _session;
  MatchingApi? _api;
  String? _authorization;
  int _actionNeeded = 0;
  int _request = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Read the scope without asserting: some tests render the navbar alone.
    final session = context
        .dependOnInheritedWidgetOfExactType<AppSessionScope>()
        ?.notifier;
    final authorization = session?.authorizationHeader;
    if (session == _session && authorization == _authorization) return;
    _session = session;
    _authorization = authorization;
    if (widget.api == null) {
      _api?.close();
      _api = session == null
          ? null
          : MatchingApi(session: session, timeout: null);
    } else {
      _api = widget.api;
    }
    _actionNeeded = 0;
    if (authorization != null) _refreshBadge();
  }

  @override
  void dispose() {
    if (widget.api == null) _api?.close();
    super.dispose();
  }

  Future<void> _refreshBadge() async {
    final api = _api;
    if (api == null) return;
    final request = ++_request;
    try {
      final summary = await api.fetchSummary();
      if (mounted && request == _request) {
        setState(() => _actionNeeded = summary.actionNeeded);
      }
    } catch (_) {
      // The badge is optional; the popover shows the error with a retry.
    }
  }

  Future<void> _open() async {
    final api = _api;
    if (api == null || _authorization == null) {
      await Navigator.of(context).pushNamed<void>('/account');
      return;
    }
    final tab = await showGeneralDialog<MatchingTab>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close activity',
      barrierColor: Colors.black12,
      pageBuilder: (dialogContext, animation, secondaryAnimation) => _ActivityPopover(api: api),
    );
    if (!mounted) return;
    if (tab != null) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => MatchingPage(initialTab: tab)),
      );
    }
    if (mounted) await _refreshBadge();
  }

  @override
  Widget build(BuildContext context) {
    final count = _authorization == null ? 0 : _actionNeeded;
    return IconButton(
      tooltip: count > 0
          ? 'Item Matching & Exchange, $count need your action'
          : 'Item Matching & Exchange',
      color: widget.color,
      onPressed: _open,
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text(count > 9 ? '9+' : '$count'),
        backgroundColor: AppColors.error,
        child: const Icon(Icons.schedule),
      ),
    );
  }
}

/// The dropdown under the navbar. Pops the chosen tab, or nothing.
class _ActivityPopover extends StatefulWidget {
  const _ActivityPopover({required this.api});

  final MatchingApi api;

  @override
  State<_ActivityPopover> createState() => _ActivityPopoverState();
}

class _ActivityPopoverState extends State<_ActivityPopover> {
  late Future<MatchingSummary> _summary = widget.api.fetchSummary();

  void _retry() => setState(() => _summary = widget.api.fetchSummary());

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return SafeArea(
      child: Align(
        alignment: Alignment.topRight,
        child: Padding(
          // Just below the 72 px navbar, like the web popover.
          padding: const EdgeInsets.fromLTRB(12, 64, 12, 12),
          child: Material(
            color: AppColors.lightPaper,
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSizes.radius),
              side: const BorderSide(color: AppColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 380,
                maxHeight: media.size.height * .75,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(context),
                  const Divider(height: 1, color: AppColors.border),
                  Flexible(
                    child: FutureBuilder<MatchingSummary>(
                      future: _summary,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState != ConnectionState.done) {
                          return const Padding(
                            padding: EdgeInsets.all(32),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        if (snapshot.hasError) {
                          return _Empty(
                            icon: Icons.error_outline,
                            title: 'Could not load activity',
                            text: snapshot.error is MatchingApiException
                                ? (snapshot.error as MatchingApiException)
                                      .message
                                : 'Check your connection and try again.',
                            action: OutlinedButton(
                              onPressed: _retry,
                              child: const Text('Retry'),
                            ),
                          );
                        }
                        final summary = snapshot.data!;
                        if (summary.total == 0) {
                          return const _Empty(
                            icon: Icons.swap_horiz,
                            title: 'No activity yet',
                            text: 'Request an item or offer yours to a '
                                'wanted post to get started.',
                          );
                        }
                        return _summaryList(summary);
                      },
                    ),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  TextButton(
                    onPressed: () =>
                        Navigator.pop(context, MatchingTab.incoming),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.violet,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: const Text('Open Item Matching & Exchange'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Activity',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.violet,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Open Item Matching & Exchange',
            color: AppColors.violet,
            onPressed: () => Navigator.pop(context, MatchingTab.incoming),
            icon: const Icon(Icons.arrow_forward),
          ),
        ],
      ),
    );
  }

  Widget _summaryList(MatchingSummary summary) {
    const bold = TextStyle(
      fontWeight: FontWeight.w800,
      color: AppColors.violet,
    );
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 12),
          child: Text.rich(
            TextSpan(
              children: [
                if (summary.actionNeeded > 0) ...[
                  TextSpan(text: '${summary.actionNeeded}', style: bold),
                  const TextSpan(text: ' need your action'),
                ] else
                  const TextSpan(text: 'Nothing needs your action'),
                if (summary.waiting > 0) ...[
                  const TextSpan(text: ' · '),
                  TextSpan(text: '${summary.waiting}', style: bold),
                  const TextSpan(text: ' awaiting a response'),
                ],
              ],
            ),
            style: const TextStyle(fontSize: 13, color: AppColors.gray),
          ),
        ),
        for (final stat in summary.tabs) ...[
          _TabCard(stat: stat),
          if (stat != summary.tabs.last) const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// One tab as a rounded card, like the web popover's summary list:
/// icon, label and subtitle, then the "N action needed"/"N pending" pill
/// and the total. Tapping it opens that tab.
class _TabCard extends StatelessWidget {
  const _TabCard({required this.stat});

  final MatchingTabStat stat;

  static IconData _icon(MatchingTab tab) => switch (tab) {
    MatchingTab.incoming => Icons.move_to_inbox_outlined,
    MatchingTab.sent => Icons.outbox_outlined,
    MatchingTab.offersReceived => Icons.local_offer_outlined,
    MatchingTab.offersSent => Icons.sell_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final actionable = stat.tab.isActionable;
    final needsAction = actionable && stat.pending > 0;
    return Material(
      color: needsAction ? AppColors.lightYellow : AppColors.paper,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSizes.radius + 4),
        side: BorderSide(
          color: needsAction ? AppColors.violet : AppColors.border,
          width: needsAction ? 1.2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.pop(context, stat.tab),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: needsAction
                    ? AppColors.violet
                    : AppColors.lightBlue,
                child: Icon(
                  _icon(stat.tab),
                  size: 20,
                  color: needsAction ? AppColors.lightPaper : AppColors.violet,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stat.tab.label,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: AppColors.violet,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      stat.tab.short,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.gray,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (stat.pending > 0) ...[
                          _CountPill(
                            text: actionable
                                ? '${stat.pending} action needed'
                                : '${stat.pending} pending',
                            strong: actionable,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          '${stat.total} total',
                          style: const TextStyle(
                            fontSize: 15,
                            fontStyle: FontStyle.italic,
                            color: AppColors.violet,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.gray),
            ],
          ),
        ),
      ),
    );
  }
}

/// "3 action needed" (dark) or "1 pending" (light) pill.
class _CountPill extends StatelessWidget {
  const _CountPill({required this.text, required this.strong});

  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: strong ? AppColors.violet : AppColors.lightBlue,
        borderRadius: BorderRadius.circular(AppSizes.radiusPill),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: strong ? AppColors.lightPaper : AppColors.violet,
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({
    required this.icon,
    required this.title,
    required this.text,
    this.action,
  });

  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: AppColors.paper,
            child: Icon(icon, size: 24, color: AppColors.violet),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.violet,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.gray),
          ),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}

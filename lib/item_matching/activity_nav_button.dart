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
                maxWidth: 360,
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
    final lead = summary.actionNeeded > 0
        ? '${summary.actionNeeded} need your action'
        : 'Nothing needs your action';
    final waiting = summary.waiting > 0
        ? ' · ${summary.waiting} awaiting a response'
        : '';
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            '$lead$waiting',
            style: const TextStyle(color: AppColors.gray),
          ),
        ),
        for (final stat in summary.tabs) _TabRow(stat: stat),
      ],
    );
  }
}

class _TabRow extends StatelessWidget {
  const _TabRow({required this.stat});

  final MatchingTabStat stat;

  @override
  Widget build(BuildContext context) {
    final actionable = stat.tab.isActionable;
    return InkWell(
      onTap: () => Navigator.pop(context, stat.tab),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stat.tab.label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.violet,
                    ),
                  ),
                  Text(
                    stat.tab.short,
                    style: const TextStyle(fontSize: 12, color: AppColors.gray),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (stat.pending > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: actionable
                          ? AppColors.lightYellow
                          : AppColors.lightBlue,
                      borderRadius: BorderRadius.circular(AppSizes.radiusPill),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      actionable
                          ? '${stat.pending} action needed'
                          : '${stat.pending} pending',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.violet,
                      ),
                    ),
                  ),
                Text(
                  '${stat.total} total',
                  style: const TextStyle(
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                    color: AppColors.gray,
                  ),
                ),
              ],
            ),
          ],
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
          Icon(icon, size: 36, color: AppColors.violet),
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

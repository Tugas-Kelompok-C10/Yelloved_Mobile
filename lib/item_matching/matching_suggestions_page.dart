import 'package:flutter/material.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/items/catalogue_api.dart';
import 'package:yelloved_mobile/items/item_detail_page.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_fonts.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';
import 'package:yelloved_mobile/widgets/top_nav.dart';

import 'item_matching.dart' show formatRupiah;
import 'matching_api.dart';
import 'matching_models.dart';

/// Suggested matches, like `item_matching/suggestions.html` on the web.
///
/// * [MatchSuggestionsPage.forWanted]: items that fit the user's wanted post.
///   Tapping one opens the item detail, where the user can request it.
/// * [MatchSuggestionsPage.forItem]: wanted posts that fit the user's item,
///   each with an Offer button that offers this item to that post.
///
/// Only the owner of the wanted post / item can open it (403 otherwise).
class MatchSuggestionsPage extends StatefulWidget {
  const MatchSuggestionsPage.forWanted({
    super.key,
    required String this.wantedId,
    required this.title,
    this.api,
  }) : itemId = null;

  const MatchSuggestionsPage.forItem({
    super.key,
    required int this.itemId,
    required this.title,
    this.api,
  }) : wantedId = null;

  final String? wantedId;
  final int? itemId;

  /// Title of the wanted post or item the suggestions are for.
  final String title;

  /// Injected in tests. When null the page builds and closes its own client.
  final MatchingApi? api;

  bool get isForWanted => wantedId != null;

  @override
  State<MatchSuggestionsPage> createState() => _MatchSuggestionsPageState();
}

class _MatchSuggestionsPageState extends State<MatchSuggestionsPage> {
  MatchingApi? _api;
  CatalogueApi? _catalogue;
  Future<List<MatchSuggestion>>? _future;

  /// Wanted post ids this item was offered to during this visit.
  final _offered = <String>{};
  String? _sending;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_api == null) {
      _api =
          widget.api ?? MatchingApi(session: AppSessionScope.of(context));
      _future = _load();
    }
  }

  @override
  void dispose() {
    if (widget.api == null) _api?.close();
    _catalogue?.close();
    super.dispose();
  }

  Future<List<MatchSuggestion>> _load() {
    final api = _api!;
    return widget.isForWanted
        ? api.fetchWantedSuggestions(widget.wantedId!)
        : api.fetchItemSuggestions(widget.itemId!);
  }

  Future<void> _refresh() async {
    final future = _load();
    setState(() => _future = future);
    try {
      await future;
    } catch (_) {
      // Shown by the FutureBuilder.
    }
  }

  void _openItem(int itemId) {
    final catalogue = _catalogue ??= CatalogueApi(baseUrl: _api!.baseUrl);
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ItemDetailPage(itemId: itemId, api: catalogue),
      ),
    );
  }

  Future<void> _offer(MatchSuggestion match) async {
    final message = await showDialog<String>(
      context: context,
      builder: (_) => _OfferDialog(
        itemTitle: widget.title,
        wantedTitle: match.wantedTitle,
      ),
    );
    if (message == null || !mounted) return;

    setState(() => _sending = match.wantedId);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _api!.createOffer(
        wantedId: match.wantedId,
        itemId: widget.itemId!,
        message: message,
      );
      if (!mounted) return;
      setState(() => _offered.add(match.wantedId));
      messenger.showSnackBar(const SnackBar(content: Text('Offer sent.')));
    } on MatchingApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('$error')));
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Column(
        children: [
          const CustomTopNav(),
          _Header(
            heading: widget.isForWanted
                ? 'Matching items'
                : 'Matching wanted posts',
            subtitle: 'For "${widget.title}"',
          ),
          Expanded(
            child: FutureBuilder<List<MatchSuggestion>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return _Message(
                    icon: Icons.error_outline,
                    text: _errorText(snapshot.error!),
                    action: OutlinedButton(
                      onPressed: _refresh,
                      child: const Text('Retry'),
                    ),
                  );
                }
                final matches = snapshot.data!;
                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    children: [
                      Text(
                        widget.isForWanted
                            ? 'Available items that fit your wanted post, '
                                  'best match first. Tap one to see it.'
                            : 'Open wanted posts that your item could fill, '
                                  'best match first.',
                        style: const TextStyle(color: AppColors.gray),
                      ),
                      const SizedBox(height: 16),
                      if (matches.isEmpty)
                        _Message(
                          icon: Icons.search_off,
                          text: widget.isForWanted
                              ? 'No matching items yet. Check again later.'
                              : 'No matching wanted posts yet. '
                                    'Check again later.',
                        )
                      else
                        for (final match in matches)
                          widget.isForWanted
                              ? _SuggestionCard(
                                  title: match.itemTitle,
                                  subtitle: match.itemPriceDisplay,
                                  match: match,
                                  onTap: () => _openItem(match.itemId),
                                )
                              : _SuggestionCard(
                                  title: match.wantedTitle,
                                  subtitle: _budget(match.wantedBudget),
                                  match: match,
                                  action: _offerButton(match),
                                ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _offerButton(MatchSuggestion match) {
    if (_offered.contains(match.wantedId)) {
      return const OutlinedButton(onPressed: null, child: Text('Offered'));
    }
    if (_sending == match.wantedId) {
      return const SizedBox.square(
        dimension: 24,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    return FilledButton(
      onPressed: _sending == null ? () => _offer(match) : null,
      child: const Text('Offer'),
    );
  }
}

String _budget(String? budget) {
  final formatted = formatRupiah(budget);
  return formatted == null ? 'No budget set' : 'Budget $formatted';
}

String _errorText(Object error) {
  if (error is MatchingApiException) {
    if (error.isUnauthorized) return 'Please log in to see suggestions.';
    if (error.isForbidden) {
      return 'Only the owner can see these suggestions.';
    }
    return error.message;
  }
  return '$error';
}

class _Header extends StatelessWidget {
  const _Header({required this.heading, required this.subtitle});

  final String heading;
  final String subtitle;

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
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  heading,
                  style: const TextStyle(
                    fontFamily: AppFonts.heading,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: AppColors.violet,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.gray),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({
    required this.title,
    required this.subtitle,
    required this.match,
    this.onTap,
    this.action,
  });

  final String title;
  final String subtitle;
  final MatchSuggestion match;
  final VoidCallback? onTap;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.lightPaper,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSizes.radius),
          side: const BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ScoreBadge(score: match.score),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          color: AppColors.violet,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(subtitle, style: const TextStyle(fontSize: 13)),
                      ],
                      if (match.reasons.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final reason in match.reasons)
                              _ReasonChip(text: reason),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (action != null) ...[const SizedBox(width: 8), action!],
                if (onTap != null)
                  const Icon(Icons.chevron_right, color: AppColors.gray),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The server's match score, shown like the web's "N pts" label.
class _ScoreBadge extends StatelessWidget {
  const _ScoreBadge({required this.score});

  final int score;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.lightYellow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Text(
            '$score',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.violet,
            ),
          ),
          const Text(
            'pts',
            style: TextStyle(fontSize: 11, color: AppColors.gray),
          ),
        ],
      ),
    );
  }
}

class _ReasonChip extends StatelessWidget {
  const _ReasonChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.lightBlue,
        borderRadius: BorderRadius.circular(AppSizes.radiusPill),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12, color: AppColors.violet),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: AppColors.gray),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.gray),
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

/// Confirms an offer and lets the user add a short message.
/// Pops the message ('' allowed) or null when cancelled.
class _OfferDialog extends StatefulWidget {
  const _OfferDialog({required this.itemTitle, required this.wantedTitle});

  final String itemTitle;
  final String wantedTitle;

  @override
  State<_OfferDialog> createState() => _OfferDialogState();
}

class _OfferDialogState extends State<_OfferDialog> {
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.lightYellow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSizes.radius),
      ),
      title: const Text('Offer this item?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '"${widget.itemTitle}" will be offered to "${widget.wantedTitle}".',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _message,
            maxLength: 500,
            maxLines: 3,
            minLines: 1,
            decoration: const InputDecoration(
              labelText: 'Message (optional)',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Back'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _message.text.trim()),
          child: const Text('Offer'),
        ),
      ],
    );
  }
}

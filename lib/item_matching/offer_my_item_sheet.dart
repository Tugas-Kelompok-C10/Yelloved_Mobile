import 'package:flutter/material.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';

import 'matching_api.dart';
import 'matching_models.dart';

/// "Offer one of my items" for a wanted post, like the web's offer-item form.
/// The photo offer ("I have it!") stays in the Wanted Board module.
///
/// Returns true when an offer was sent.
Future<bool> showOfferMyItemSheet(
  BuildContext context, {
  required String wantedId,
  required String wantedTitle,
  MatchingApi? api,
}) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.paper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppSizes.radius + 8),
      ),
    ),
    builder: (_) => OfferMyItemSheet(
      wantedId: wantedId,
      wantedTitle: wantedTitle,
      api: api,
    ),
  );
  return sent == true;
}

class OfferMyItemSheet extends StatefulWidget {
  const OfferMyItemSheet({
    super.key,
    required this.wantedId,
    required this.wantedTitle,
    this.api,
  });

  final String wantedId;
  final String wantedTitle;

  /// Injected in tests. When null the sheet builds and closes its own client.
  final MatchingApi? api;

  @override
  State<OfferMyItemSheet> createState() => _OfferMyItemSheetState();
}

class _OfferMyItemSheetState extends State<OfferMyItemSheet> {
  MatchingApi? _api;
  Future<List<OwnItem>>? _items;
  final _message = TextEditingController();
  int? _selected;
  bool _sending = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_api == null) {
      _api =
          widget.api ?? MatchingApi(session: AppSessionScope.of(context));
      _items = _api!.fetchMyAvailableItems();
    }
  }

  @override
  void dispose() {
    if (widget.api == null) _api?.close();
    _message.dispose();
    super.dispose();
  }

  void _reload() => setState(() => _items = _api!.fetchMyAvailableItems());

  Future<void> _send() async {
    final itemId = _selected;
    if (itemId == null || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await _api!.createOffer(
        wantedId: widget.wantedId,
        itemId: itemId,
        message: _message.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } on MatchingApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Offer one of my items',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.violet,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: _sending ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              'For "${widget.wantedTitle}"',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.gray),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: FutureBuilder<List<OwnItem>>(
                future: _items,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError) {
                    return _Info(
                      text: snapshot.error is MatchingApiException
                          ? (snapshot.error as MatchingApiException).message
                          : 'Could not load your items.',
                      action: OutlinedButton(
                        onPressed: _reload,
                        child: const Text('Retry'),
                      ),
                    );
                  }
                  final items = snapshot.data!;
                  if (items.isEmpty) {
                    return const _Info(
                      text: 'You have no available items yet. Post an item '
                          'first, or use "I have it!" to offer with a photo.',
                    );
                  }
                  return _form(items);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form(List<OwnItem> items) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final item in items)
                _ItemOption(
                  item: item,
                  selected: _selected == item.id,
                  imageUrl: _api!.absoluteUrl(item.imageUrl),
                  onTap: _sending
                      ? null
                      : () => setState(() => _selected = item.id),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _message,
          enabled: !_sending,
          maxLength: 500,
          minLines: 1,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Message (optional)'),
        ),
        if (_error != null) ...[
          Text(_error!, style: const TextStyle(color: AppColors.error)),
          const SizedBox(height: 8),
        ],
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: _selected == null || _sending ? null : _send,
            child: _sending
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Send offer'),
          ),
        ),
      ],
    );
  }
}

class _ItemOption extends StatelessWidget {
  const _ItemOption({
    required this.item,
    required this.selected,
    required this.imageUrl,
    required this.onTap,
  });

  final OwnItem item;
  final bool selected;
  final String? imageUrl;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? AppColors.lightYellow : AppColors.lightPaper,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSizes.radius),
          side: BorderSide(
            color: selected ? AppColors.violet : AppColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox.square(
                    dimension: 48,
                    child: imageUrl == null
                        ? const ColoredBox(
                            color: AppColors.lightBlue,
                            child: Icon(
                              Icons.inventory_2_outlined,
                              color: AppColors.violet,
                            ),
                          )
                        : Image.network(
                            imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                const ColoredBox(
                                  color: AppColors.lightBlue,
                                  child: Icon(
                                    Icons.broken_image_outlined,
                                    color: AppColors.violet,
                                  ),
                                ),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (item.priceDisplay.isNotEmpty)
                        Text(
                          item.priceDisplay,
                          style: const TextStyle(fontSize: 13),
                        ),
                    ],
                  ),
                ),
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: AppColors.violet,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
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

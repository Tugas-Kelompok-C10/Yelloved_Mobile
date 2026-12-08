import 'package:flutter/material.dart';
import 'package:yelloved_mobile/item_matching/matching_api.dart';

import 'catalogue_api.dart';

class ItemOfferDialog extends StatefulWidget {
  const ItemOfferDialog({super.key, required this.detail, required this.api});

  final CatalogueItemDetail detail;
  final MatchingApi api;

  @override
  State<ItemOfferDialog> createState() => _ItemOfferDialogState();
}

class _ItemOfferDialogState extends State<ItemOfferDialog> {
  final _form = GlobalKey<FormState>();
  final _price = TextEditingController();
  final _message = TextEditingController();
  late Future<List<({int id, String title})>> _items;
  int? _offeredItem;
  bool _sending = false;
  String? _error;

  bool get _sale => widget.detail.listingType == 'sale';
  bool get _swap => widget.detail.listingType == 'swap';

  @override
  void initState() {
    super.initState();
    if (_swap) _loadItems();
  }

  void _loadItems() {
    _items = widget.api.fetchOfferItems(widget.detail.item.id);
  }

  @override
  void dispose() {
    _price.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || !_form.currentState!.validate()) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.api.createRequest(
        itemId: widget.detail.item.id,
        message: _message.text.trim(),
        offerPrice: _sale ? _price.text.trim() : null,
        offeredItemId: _swap ? _offeredItem : null,
      );
      if (mounted) Navigator.pop(context, true);
    } on MatchingApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not confirm your offer. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_sending,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Make an offer'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_sale)
              TextFormField(
                controller: _price,
                enabled: !_sending,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Offer amount (Rp)',
                ),
                validator: (value) {
                  final amount = value?.trim() ?? '';
                  return RegExp(r'^\d{1,12}(\.\d{1,2})?$').hasMatch(amount) &&
                          double.parse(amount) >= 1
                      ? null
                      : 'Enter an amount of at least Rp1, e.g. 45000.';
                },
              ),
            if (_swap)
              FutureBuilder<List<({int id, String title})>>(
                future: _items,
                builder: (context, snapshot) {
                  final items = snapshot.data ?? const [];
                  if (snapshot.hasError) {
                    return TextButton(
                      onPressed: () => setState(_loadItems),
                      child: const Text('Could not load your items. Try again'),
                    );
                  }
                  if (!snapshot.hasData) return const LinearProgressIndicator();
                  if (items.isEmpty) {
                    return const Text(
                      'You need an available listing to offer an exchange.',
                    );
                  }
                  return DropdownButtonFormField<int>(
                    initialValue: _offeredItem,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Item to exchange',
                    ),
                    items: [
                      for (final item in items)
                        DropdownMenuItem(
                          value: item.id,
                          child: Text(item.title),
                        ),
                    ],
                    onChanged: _sending
                        ? null
                        : (value) => setState(() => _offeredItem = value),
                  );
                },
              ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _message,
              enabled: !_sending,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Message'),
            ),
            if (_error case final error?)
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _sending || (_swap && _offeredItem == null) ? null : _send,
          child: Text(_sending ? 'Sending…' : 'Send offer'),
        ),
      ],
    ),
  );
}

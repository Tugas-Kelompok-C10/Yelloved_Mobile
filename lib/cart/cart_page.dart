import 'package:flutter/material.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/items/catalogue_filters.dart';
import 'package:yelloved_mobile/items/catalogue_widgets.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_fonts.dart';

import 'package:yelloved_mobile/transactions/buy_payment_dialog.dart';
import 'package:yelloved_mobile/transactions/direct_checkout_api.dart';

import 'cart_api.dart';
import 'cart_checkout_dialog.dart';

class CartPage extends StatefulWidget {
  const CartPage({super.key, this.api, this.onContinueShopping});

  static const routeName = '/cart';

  final CartApi? api;
  final VoidCallback? onContinueShopping;

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  late final _api = widget.api ?? CartApi();
  late AppSession _session;
  String? _authorization;
  List<CartEntry> _entries = [];
  final _selected = <int>{};
  bool _loading = false;
  bool _busy = false;
  bool _needsSignIn = false;
  bool _loadFailed = false;
  int _loadId = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _session = AppSessionScope.of(context);
    final authorization = _session.authorizationHeader;
    if (authorization == _authorization) return;
    _authorization = authorization;
    _entries = [];
    _selected.clear();
    _busy = false;
    _loadFailed = false;
    _needsSignIn = false;
    _loading = authorization != null;
    if (authorization != null) _load(authorization);
  }

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    super.dispose();
  }

  bool _isCurrent(String authorization) =>
      mounted && _session.authorizationHeader == authorization;

  Future<void> _load(String authorization) async {
    final loadId = ++_loadId;
    try {
      final entries = await _api.fetchCart(authorization);
      if (!_isCurrent(authorization) || loadId != _loadId) return;
      setState(() {
        _entries = entries;
        _selected.retainAll(entries.map((entry) => entry.id));
        _loadFailed = false;
        _loading = false;
      });
    } catch (error) {
      if (!_isCurrent(authorization) || loadId != _loadId) return;
      setState(() {
        _needsSignIn = error is CartApiException && error.needsSignIn;
        _loadFailed = true;
        _loading = false;
      });
    }
  }

  void _retry() {
    setState(() => _loading = true);
    _load(_authorization!);
  }

  Future<void> _refresh() async {
    final authorization = _authorization;
    if (authorization == null) return;
    await _load(authorization);
  }

  void _signIn() {
    if (_needsSignIn) _session.signOut();
    Navigator.of(context).pushNamed<void>('/account');
  }

  void _notice(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _remove(List<int> ids) async {
    final authorization = _authorization;
    if (_busy || authorization == null) return;
    setState(() => _busy = true);
    try {
      for (final id in ids) {
        await _api.remove(authorization, id);
        if (!_isCurrent(authorization)) return;
        setState(() {
          _entries.removeWhere((entry) => entry.id == id);
          _selected.remove(id);
        });
      }
    } catch (_) {
      if (!_isCurrent(authorization)) return;
      await _load(authorization);
      if (_isCurrent(authorization) && !_loadFailed) {
        _notice(
          'Could not remove all requested items. Check your cart and try again.',
        );
      }
    } finally {
      if (_isCurrent(authorization)) setState(() => _busy = false);
    }
  }

  Future<void> _checkout(String total) async {
    final authorization = _authorization;
    if (_busy || authorization == null) return;
    final ids = _selected.toList();
    final addressApi = DirectCheckoutApi(baseUrl: _api.baseUrl);
    BuyPaymentSelection? payment;
    try {
      var addresses = <CheckoutAddressOption>[];
      try {
        addresses = await addressApi.fetchAddresses(authorization: authorization);
      } catch (_) {}
      if (!mounted || !_isCurrent(authorization)) return;
      payment = await showDialog<BuyPaymentSelection>(
        context: context,
        builder: (_) => BuyPaymentDialog(total: total, addresses: addresses),
      );
    } finally {
      addressApi.close();
    }
    if (payment == null || !_isCurrent(authorization) || _busy) return;
    final selection = payment;
    ({String location, DateTime time})? meetup;
    if (selection.paymentMethod == 'cod') {
      meetup = await showDialog<({String location, DateTime time})>(
        context: context,
        builder: (_) => CartCheckoutDialog(total: total),
      );
      if (meetup == null || !_isCurrent(authorization) || _busy) return;
    }
    if (selection.paymentMethod != 'cod' && selection.addressId == null) return;
    setState(() => _busy = true);
    try {
      if (selection.paymentMethod == 'cod') {
        final orderId = await _api.checkoutCod(
          authorization: authorization,
          cartItemIds: ids,
          meetingLocation: meetup!.location,
          meetingTime: meetup.time,
        );
        if (!_isCurrent(authorization)) return;
        setState(() {
          _entries.removeWhere((entry) => ids.contains(entry.id));
          _selected.removeAll(ids);
        });
        _notice('Order placed: $orderId');
      } else if (selection.paymentMethod == 'qris') {
        await _api.checkoutQris(
          authorization: authorization,
          cartItemIds: ids,
          addressId: selection.addressId!,
        );
        if (_isCurrent(authorization)) _notice('QRIS checkout created.');
      } else {
        await _api.checkoutVa(
          authorization: authorization,
          cartItemIds: ids,
          addressId: selection.addressId!,
          bankCode: selection.bankCode ?? 'bca',
        );
        if (_isCurrent(authorization)) _notice('Virtual account checkout created.');
      }
      if (!_isCurrent(authorization)) return;
      setState(() {
        _entries.removeWhere((entry) => ids.contains(entry.id));
        _selected.removeAll(ids);
      });
    } catch (error) {
      if (!_isCurrent(authorization)) return;
      await _load(authorization);
      if (_isCurrent(authorization) && !_loadFailed) {
        final rejected = error is CartApiException && error.statusCode == 400;
        _notice(
          rejected
              ? 'Some items can no longer be checked out. Review your cart.'
              : 'Checkout could not be confirmed. Check your cart and order history.',
        );
      }
    } finally {
      if (_isCurrent(authorization)) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selection = _entries
        .where((entry) => _selected.contains(entry.id))
        .toList();
    final canCheckout =
        !_busy &&
        selection.isNotEmpty &&
        selection.every((entry) => entry.canCheckout);
    final hasUnknownTotal = selection.any(
      (entry) =>
          entry.listingType != 'free' &&
          (entry.currency != 'IDR' || entry.priceInMinorUnits == null),
    );
    final total = hasUnknownTotal
        ? '—'
        : _rupiah(
            selection.fold<int>(
              0,
              (sum, entry) =>
                  sum +
                  (entry.listingType == 'free'
                      ? 0
                      : entry.priceInMinorUnits ?? 0),
            ),
          );
    final showCart = _authorization != null && !_loading && !_loadFailed;
    return Scaffold(
      backgroundColor: AppColors.lightPaper,
      appBar: AppBar(
        centerTitle: true,
        scrolledUnderElevation: 0,
        title: const Text(
          'My Cart',
          style: TextStyle(fontFamily: AppFonts.brand, fontSize: 24),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: _buildBody(selection),
            ),
          ),
        ),
      ),
      bottomNavigationBar: showCart
          ? _CheckoutBar(
              total: total,
              count: selection.length,
              busy: _busy,
              onCheckout: canCheckout ? () => _checkout(total) : null,
            )
          : null,
    );
  }

  Widget _buildBody(List<CartEntry> selection) {
    if (_authorization == null || _needsSignIn) {
      return _status(
        Icons.lock_outline,
        'Sign in to see your cart.',
        action: FilledButton(onPressed: _signIn, child: const Text('Sign in')),
      );
    }
    if (_loading) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(
            height: 240,
            child: Center(
              child: CircularProgressIndicator(semanticsLabel: 'Loading cart'),
            ),
          ),
        ],
      );
    }
    if (_loadFailed) {
      return _status(
        Icons.cloud_off_outlined,
        'Could not load your cart.',
        action: FilledButton(onPressed: _retry, child: const Text('Try again')),
      );
    }
    if (_entries.isEmpty) {
      return _status(Icons.shopping_cart_outlined, 'Your cart is empty.');
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
      children: [
        const Text('Review your items before checkout.'),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _CartCheckbox(
              label: 'Select all (${_entries.length})',
              showLabel: true,
              value: selection.isEmpty
                  ? false
                  : selection.length == _entries.length
                  ? true
                  : null,
              onChanged: _busy
                  ? null
                  : (_) => setState(() {
                      if (selection.length == _entries.length) {
                        _selected.clear();
                      } else {
                        _selected.addAll(_entries.map((entry) => entry.id));
                      }
                    }),
            ),
            TextButton(
              onPressed: _busy || selection.isEmpty
                  ? null
                  : () => _remove(_selected.toList()),
              child: const Text(
                'Remove selected',
                style: TextStyle(decoration: TextDecoration.underline),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.violetLightHover),
            borderRadius: BorderRadius.circular(18),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  color: AppColors.lightYellow,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: const Text(
                    'Cart items',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                for (final entry in _entries) ...[
                  const Divider(height: 1, color: AppColors.violetLightHover),
                  _CartRow(
                    entry: entry,
                    selected: _selected.contains(entry.id),
                    onToggle: _busy
                        ? null
                        : (checked) => setState(() {
                            if (checked == true) {
                              _selected.add(entry.id);
                            } else {
                              _selected.remove(entry.id);
                            }
                          }),
                    onRemove: _busy ? null : () => _remove([entry.id]),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Align(alignment: Alignment.centerLeft, child: _continueShopping()),
      ],
    );
  }

  Widget _status(IconData icon, String message, {Widget? action}) => Center(
    child: SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36, color: AppColors.violet),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 12), action],
          _continueShopping(),
        ],
      ),
    ),
  );

  Widget _continueShopping() => TextButton(
    onPressed: _busy
        ? null
        : widget.onContinueShopping ?? () => Navigator.of(context).pop(),
    child: const Text(
      'Continue shopping',
      style: TextStyle(decoration: TextDecoration.underline),
    ),
  );
}

class _CartCheckbox extends StatelessWidget {
  const _CartCheckbox({
    required this.label,
    required this.value,
    required this.onChanged,
    this.showLabel = false,
  });

  final String label;
  final bool? value;
  final ValueChanged<bool?>? onChanged;
  final bool showLabel;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: showLabel ? null : label,
          child: Checkbox(
            value: value,
            onChanged: onChanged,
            tristate: showLabel,
          ),
        ),
        if (showLabel)
          InkWell(
            onTap: onChanged == null ? null : () => onChanged!(value != true),
            child: Text(label),
          ),
      ],
    ),
  );
}

class _CartRow extends StatelessWidget {
  const _CartRow({
    required this.entry,
    required this.selected,
    required this.onToggle,
    required this.onRemove,
  });

  final CartEntry entry;
  final bool selected;
  final ValueChanged<bool?>? onToggle;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final category =
        catalogueSearchFilters['category']!.options[entry.category];
    final condition =
        catalogueSearchFilters['condition']!.options[entry.condition];
    final description = [?category, ?condition].join(' · ');
    final price = switch (entry.listingType) {
      'free' => 'Free',
      'swap' => 'Exchange',
      _ =>
        entry.priceInMinorUnits == null
            ? 'Price unavailable'
            : entry.item.price,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 12, 6, 12),
      child: Row(
        children: [
          _CartCheckbox(
            label: 'Select ${entry.item.title}',
            value: selected,
            onChanged: onToggle,
          ),
          SizedBox.square(
            dimension: 60,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Semantics(
                label: 'Item photo',
                excludeSemantics: true,
                child: CataloguePhoto(photoUrl: entry.item.photoUrl),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.item.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (description.isNotEmpty)
                  Text(
                    description,
                    style: const TextStyle(fontSize: 12, color: AppColors.gray),
                  ),
                const SizedBox(height: 4),
                Text(
                  price,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                if (entry.listingType == 'sale')
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.text,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Text(
                      'For sale',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (!entry.canCheckout)
                  const Text(
                    'Unavailable for checkout',
                    style: TextStyle(fontSize: 11, color: AppColors.gray),
                  ),
              ],
            ),
          ),
          IconButton.outlined(
            tooltip: 'Remove ${entry.item.title}',
            onPressed: onRemove,
            icon: const Icon(Icons.delete_outline, size: 20),
            style: IconButton.styleFrom(
              side: const BorderSide(color: AppColors.violetLightHover),
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckoutBar extends StatelessWidget {
  const _CheckoutBar({
    required this.total,
    required this.count,
    required this.busy,
    required this.onCheckout,
  });

  final String total;
  final int count;
  final bool busy;
  final VoidCallback? onCheckout;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppColors.lightYellow,
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    child: SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Total',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        total,
                        style: const TextStyle(
                          fontFamily: AppFonts.brand,
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: FilledButton(
                    onPressed: onCheckout,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    child: busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              semanticsLabel: 'Updating cart',
                            ),
                          )
                        : Text(
                            'Checkout ($count)',
                            textAlign: TextAlign.center,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

String _rupiah(int minorUnits) {
  final whole = (minorUnits ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  final remainder = minorUnits % 100;
  return 'Rp$whole${remainder == 0 ? '' : ',${remainder.toString().padLeft(2, '0')}'}';
}

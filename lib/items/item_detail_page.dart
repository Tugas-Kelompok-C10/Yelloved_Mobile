import 'package:flutter/material.dart';
import 'package:yelloved_mobile/cart/cart_api.dart';
import 'package:yelloved_mobile/cart/cart_page.dart';
import 'package:yelloved_mobile/cart/cart_checkout_dialog.dart';
import 'package:yelloved_mobile/chat/chat_api.dart';
import 'package:yelloved_mobile/chat/chat_page.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/item_matching/matching_api.dart';
import 'package:yelloved_mobile/item_matching/matching_suggestions_page.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';

import 'catalogue_api.dart';
import 'catalogue_filters.dart';
import 'catalogue_widgets.dart';
import 'item_create_page.dart';
import 'item_offer_dialog.dart';

class ItemDetailPage extends StatefulWidget {
  const ItemDetailPage({
    super.key,
    required this.itemId,
    required this.api,
    this.cartApi,
    this.onItemsChanged,
  });

  final int itemId;
  final CatalogueApi api;
  final CartApi? cartApi;
  final VoidCallback? onItemsChanged;

  @override
  State<ItemDetailPage> createState() => _ItemDetailPageState();
}

class _ItemDetailPageState extends State<ItemDetailPage> {
  late Future<CatalogueItemDetail> _detail;
  late final _cartApi = widget.cartApi ?? CartApi();
  String? _cartAuthorization;
  int _cartRequest = 0;
  Future<bool?>? _favorite;
  bool _savingFavorite = false;
  int _cartCount = 0;
  bool _addingToCart = false;
  bool _deleting = false;
  bool _openingAction = false;

  @override
  void initState() {
    super.initState();
    _detail = widget.api.fetchItem(widget.itemId);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final authorization = AppSessionScope.of(context).authorizationHeader;
    if (authorization == _cartAuthorization) return;
    _cartAuthorization = authorization;
    _cartCount = 0;
    _favorite = authorization == null
        ? null
        : _loadFavorite(authorization)
              .then<bool?>((value) => value, onError: (Object _) => null);
    if (authorization != null) _refreshCartCount(authorization);
  }

  @override
  void dispose() {
    if (widget.cartApi == null) _cartApi.close();
    super.dispose();
  }

  Future<bool> _loadFavorite(String authorization) =>
      widget.api.itemFavorite(widget.itemId, authorization: authorization);

  Future<void> _changeFavorite(bool? current) async {
    if (_savingFavorite) return;
    final session = AppSessionScope.of(context);
    setState(() => _savingFavorite = true);
    try {
      if (!session.isAuthenticated) {
        await Navigator.of(context).pushNamed<void>('/account');
        return;
      }
      final authorization = session.authorizationHeader!;
      final saved = await widget.api.itemFavorite(
        widget.itemId,
        authorization: authorization,
        favorite: current != true,
      );
      if (mounted && session.authorizationHeader == authorization) {
        setState(() => _favorite = Future.value(saved));
      }
    } catch (_) {
      if (mounted) _showFeedback('Could not update favorites. Try again.');
    } finally {
      if (mounted) setState(() => _savingFavorite = false);
    }
  }

  Future<void> _refreshCartCount(String authorization) async {
    final request = ++_cartRequest;
    try {
      final cart = await _cartApi.fetchCart(authorization);
      if (!mounted ||
          authorization != _cartAuthorization ||
          request != _cartRequest) {
        return;
      }
      setState(() => _cartCount = cart.length);
    } catch (_) {
      // Cart has its own retry screen. Keep the last confirmed count here.
    }
  }

  Future<void> _openCart() async {
    await Navigator.of(context).pushNamed<void>(CartPage.routeName);
    if (!mounted) return;
    final authorization = AppSessionScope.of(context).authorizationHeader;
    if (authorization != null) await _refreshCartCount(authorization);
  }

  Future<void> _addToCart(CatalogueItemDetail detail) async {
    if (_addingToCart) return;
    final session = AppSessionScope.of(context);
    setState(() => _addingToCart = true);
    try {
      if (!session.isAuthenticated) {
        await Navigator.of(context).pushNamed<void>('/account');
      }
      if (!mounted) return;
      final authorization = session.authorizationHeader;
      if (authorization == null || _owns(detail, session)) {
        return;
      }
      final result = await widget.api.addItemToCart(
        detail.item.id,
        authorization: authorization,
      );
      if (!mounted || session.authorizationHeader != authorization) return;
      if (result.created && _cartAuthorization == authorization) {
        // A cart read started before the write can still be in flight.
        _cartRequest++;
        setState(() => _cartCount = result.count);
      }
      _showFeedback(result.message);
    } on CatalogueCartFailure catch (error) {
      if (mounted) _showFeedback(error.message);
    } catch (_) {
      if (mounted) _showFeedback('Keranjang gagal diperbarui. Coba lagi.');
    } finally {
      if (mounted) setState(() => _addingToCart = false);
    }
  }

  bool _owns(CatalogueItemDetail detail, AppSession session) {
    final accountId = session.profile?['id'];
    return widget.api.canManageItem(
          detail.item.id,
          session.authorizationHeader,
        ) ||
        (session.isAuthenticated &&
            detail.sellerId != null &&
            detail.sellerId == accountId);
  }

  Future<void> _openBuyerAction(
    CatalogueItemDetail detail,
    Future<void> Function(AppSession session) open,
  ) async {
    if (_openingAction) return;
    _openingAction = true;
    final session = AppSessionScope.of(context);
    try {
      if (!session.isAuthenticated) {
        await Navigator.of(context).pushNamed<void>('/account');
      }
      if (!mounted || !session.isAuthenticated || _owns(detail, session)) {
        return;
      }
      await open(session);
    } finally {
      _openingAction = false;
    }
  }

  Future<void> _offer(CatalogueItemDetail detail) =>
      _openBuyerAction(detail, (session) async {
        final api = MatchingApi(session: session, baseUrl: widget.api.baseUrl);
        try {
          final sent = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (_) => ItemOfferDialog(detail: detail, api: api),
          );
          if (mounted && sent == true) _showFeedback('Offer sent.');
        } finally {
          api.close();
        }
      });

  Future<void> _chat(CatalogueItemDetail detail) =>
      _openBuyerAction(detail, (session) async {
        final api = ChatApi(session: session, baseUrl: widget.api.baseUrl);
        final authorization = session.authorizationHeader;
        try {
          final conversation = await api.startConversation(
            peerId: detail.sellerId!,
          );
          if (!mounted || session.authorizationHeader != authorization) return;
          await Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) =>
                  ChatThreadPage(api: api, conversation: conversation),
            ),
          );
        } catch (_) {
          if (mounted) {
            _showFeedback(
              'Could not open the seller conversation. Please try again.',
            );
          }
        } finally {
          api.close();
        }
      });

  Future<void> _buy(CatalogueItemDetail detail) => _openBuyerAction(detail, (
    session,
  ) async {
    final authorization = session.authorizationHeader!;
    final meetup = await showDialog<({String location, DateTime time})>(
      context: context,
      builder: (_) => CartCheckoutDialog(total: detail.item.price),
    );
    if (meetup == null ||
        !mounted ||
        session.authorizationHeader != authorization) {
      return;
    }
    try {
      final order = await _cartApi.checkoutCod(
        authorization: authorization,
        itemId: detail.item.id,
        meetingLocation: meetup.location,
        meetingTime: meetup.time,
      );
      if (mounted) _showFeedback('Order placed: $order');
    } on CartApiException catch (error) {
      if (mounted) {
        _showFeedback(
          error.statusCode == 409
              ? 'You already have a pending order for this item.'
              : 'Checkout failed. Confirm the item is still available and try again.',
        );
      }
    } catch (_) {
      if (mounted) {
        _showFeedback('Could not confirm the order. Check your order history.');
      }
    }
  });

  void _retry() {
    final detail = widget.api.fetchItem(widget.itemId);
    setState(() {
      _detail = detail;
    });
  }

  Future<void> _edit(CatalogueItemDetail detail) async {
    final updated = await Navigator.of(context).push<CatalogueItemDetail>(
      MaterialPageRoute<CatalogueItemDetail>(
        builder: (_) => ItemCreatePage(api: widget.api, item: detail),
      ),
    );
    if (!mounted) return;
    if (updated == null) {
      // Recheck ownership in case the server rejected an edit.
      setState(() {});
      return;
    }
    setState(() {
      _detail = Future.value(updated);
    });
    widget.onItemsChanged?.call();
    _showFeedback('Perubahan barang disimpan.');
  }

  Future<void> _confirmDelete(CatalogueItemDetail detail) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus barang?'),
        content: Text('“${detail.item.title}” akan dihapus dari Catalogue.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ya, hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _deleting) return;

    final authorization = AppSessionScope.of(context).authorizationHeader;
    if (authorization == null ||
        !widget.api.canManageItem(widget.itemId, authorization)) {
      return;
    }
    setState(() => _deleting = true);
    try {
      await widget.api.deleteItem(widget.itemId, authorization: authorization);
      if (!mounted) return;
      widget.onItemsChanged?.call();
      _showFeedback('Barang berhasil dihapus.');
      Navigator.of(context).pop();
    } on CatalogueWriteException catch (error) {
      if (mounted) _showFeedback(error.message);
    } catch (_) {
      if (mounted) {
        _showFeedback('Barang gagal dihapus. Periksa koneksi, lalu coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  void _showFeedback(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final session = AppSessionScope.of(context);
    final authorization = session.authorizationHeader;
    return PopScope(
      canPop: !_deleting,
      child: FutureBuilder<CatalogueItemDetail>(
        future: _detail,
        builder: (context, snapshot) {
          final detail = snapshot.connectionState == ConnectionState.done
              ? snapshot.data
              : null;
          final actions = detail == null ? null : _actions(detail, session);

          return Scaffold(
            backgroundColor: AppColors.lightPaper,
            appBar: AppBar(
              title: const Text('Item detail'),
              centerTitle: true,
              toolbarHeight: 64,
              scrolledUnderElevation: 0,
              actions: [
                IconButton(
                  tooltip: 'My Cart',
                  onPressed: _openCart,
                  icon: Badge.count(
                    count: _cartCount,
                    isLabelVisible: authorization != null && _cartCount > 0,
                    backgroundColor: AppColors.text,
                    textColor: AppColors.violet,
                    child: const Icon(Icons.shopping_cart_outlined),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              flexibleSpace: const DecoratedBox(
                decoration: BoxDecoration(gradient: AppColors.gradient),
              ),
            ),
            body: SafeArea(
              top: false,
              bottom: actions == null,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: _body(snapshot, detail, session),
                ),
              ),
            ),
            bottomNavigationBar: actions == null
                ? null
                : _DetailActionBar(child: actions),
          );
        },
      ),
    );
  }

  Widget _body(
    AsyncSnapshot<CatalogueItemDetail> snapshot,
    CatalogueItemDetail? detail,
    AppSession session,
  ) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const Center(
        child: CircularProgressIndicator(
          semanticsLabel: 'Memuat detail barang',
        ),
      );
    }
    if (detail != null) {
      return _ItemDetails(
        detail: detail,
        favoriteButton: FutureBuilder<bool?>(
          future: _favorite,
          builder: (context, snapshot) {
            final selected = snapshot.data == true;
            return IconButton.filled(
              tooltip: selected ? 'Remove from favorites' : 'Add to favorites',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.lightPaper,
                foregroundColor: AppColors.violet,
              ),
              onPressed:
                  _savingFavorite ||
                      snapshot.connectionState == ConnectionState.waiting
                  ? null
                  : () => _changeFavorite(snapshot.data),
              icon: Icon(selected ? Icons.favorite : Icons.favorite_border),
            );
          },
        ),
        onChat:
            detail.status == 'available' &&
                detail.acceptsOffers &&
                detail.sellerId != null &&
                !_owns(detail, session)
            ? () => _chat(detail)
            : null,
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (snapshot.error is CatalogueItemUnavailable)
          const CatalogueMessage(
            icon: Icons.inventory_2_outlined,
            title: 'Barang sudah tidak tersedia.',
            detail: 'Barang mungkin sudah terjual atau ditarik dari Catalogue.',
          )
        else
          CatalogueMessage(
            icon: Icons.cloud_off_outlined,
            title: 'Detail barang gagal dimuat.',
            detail: 'Periksa koneksi, lalu coba lagi.',
            action: FilledButton(
              onPressed: _retry,
              child: const Text('Coba Lagi'),
            ),
          ),
      ],
    );
  }

  // Item matching: wanted posts this item could fill (owner only).
  Widget _findMatchesButton(CatalogueItemDetail detail) => OutlinedButton.icon(
    onPressed: () => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MatchSuggestionsPage.forItem(
          itemId: detail.item.id,
          title: detail.item.title,
        ),
      ),
    ),
    icon: const Icon(Icons.auto_awesome_outlined),
    label: const Text('Find matches'),
    style: OutlinedButton.styleFrom(
      foregroundColor: AppColors.violet,
      side: const BorderSide(color: AppColors.violet),
      minimumSize: const Size(110, 48),
    ),
  );

  Widget? _actions(CatalogueItemDetail detail, AppSession session) {
    final authorization = session.authorizationHeader;
    if (widget.api.canManageItem(detail.item.id, authorization)) {
      return Wrap(
        alignment: WrapAlignment.center,
        spacing: 10,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            onPressed: _deleting ? null : () => _edit(detail),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit'),
            style: _primaryActionStyle,
          ),
          _findMatchesButton(detail),
          OutlinedButton.icon(
            onPressed: _deleting ? null : () => _confirmDelete(detail),
            icon: const Icon(Icons.delete_outline),
            label: Text(_deleting ? 'Menghapus…' : 'Hapus'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.text,
              side: const BorderSide(color: AppColors.text),
              minimumSize: const Size(110, 48),
            ),
          ),
        ],
      );
    }
    if (_owns(detail, session)) return _findMatchesButton(detail);
    if (detail.status != 'available') return null;
    final forSale = detail.listingType == 'sale';
    return Row(
      spacing: 10,
      children: [
        IconButton.outlined(
          tooltip: forSale && authorization == null
              ? 'Log in to add to cart'
              : 'Add to cart',
          onPressed: _addingToCart
              ? null
              : () => forSale
                    ? _addToCart(detail)
                    : _showFeedback(
                        'Only items for sale can be added to cart.',
                      ),
          icon: _addingToCart
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.text,
                  ),
                )
              : const Icon(Icons.shopping_cart_outlined),
          style: IconButton.styleFrom(
            foregroundColor: AppColors.text,
            side: const BorderSide(color: AppColors.text),
            fixedSize: const Size.square(48),
            shape: const CircleBorder(),
          ),
        ),
        Expanded(
          child: OutlinedButton(
            onPressed: () => detail.acceptsOffers
                ? _offer(detail)
                : _showFeedback('This listing does not accept offers.'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.text,
              side: const BorderSide(color: AppColors.text),
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Make an offer', textAlign: TextAlign.center),
          ),
        ),
        Expanded(
          child: FilledButton(
            onPressed: () {
              if (!forSale) {
                _showFeedback('Only items for sale can be purchased.');
              } else if (detail.sellerId == null) {
                _showFeedback('Checkout is unavailable for this listing.');
              } else {
                _buy(detail);
              }
            },
            style: _primaryActionStyle.copyWith(
              minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
            ),
            child: const Text('Buy'),
          ),
        ),
      ],
    );
  }
}

final _primaryActionStyle = FilledButton.styleFrom(
  backgroundColor: AppColors.text,
  foregroundColor: AppColors.violet,
  minimumSize: const Size(110, 48),
  textStyle: const TextStyle(fontWeight: FontWeight.w700),
);

class _DetailActionBar extends StatelessWidget {
  const _DetailActionBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppColors.gradient),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 648),
            child: SizedBox(width: double.infinity, child: child),
          ),
        ),
      ),
    );
  }
}

class _ItemDetails extends StatelessWidget {
  const _ItemDetails({
    required this.detail,
    required this.favoriteButton,
    this.onChat,
  });

  final Widget favoriteButton;

  final VoidCallback? onChat;

  final CatalogueItemDetail detail;

  static const _categories = {
    'electronics': 'Electronics',
    'books': 'Books & Study',
    'home': 'Dorm essentials',
    'kitchen_houseware': 'Kitchen & Houseware',
    'accessories': 'Accessories',
  };

  @override
  Widget build(BuildContext context) {
    final item = detail.item;
    final textTheme = Theme.of(context).textTheme;
    final condition = switch (detail.condition) {
      'like_new' => 'Very good',
      'good' => 'Good',
      'fair' => 'Well used',
      _ => detail.condition,
    };
    final conditionChip = switch (detail.condition) {
      'like_new' => 'Very good condition',
      'good' => 'Good condition',
      _ => condition,
    };
    final category =
        _categories[detail.category] ??
        catalogueFilters['category']!.options[detail.category] ??
        detail.category;
    final listingType = switch (detail.listingType) {
      'sale' => 'For sale',
      'free' => 'Free',
      'swap' => 'Exchange',
      _ => detail.listingType,
    };
    final status = switch (detail.status) {
      'available' => 'Available',
      'sold' => 'Sold',
      'unavailable' => 'Unavailable',
      _ => detail.status,
    };
    final price = switch (item.price) {
      'Gratis' => 'Free',
      'Tukar' => 'Exchange',
      _ => item.price,
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppSizes.radius + 4),
                child: ColoredBox(
                  color: AppColors.text,
                  child: CataloguePhoto(photoUrl: item.photoUrl),
                ),
              ),
              Positioned(top: 12, right: 12, child: favoriteButton),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _DetailChip(label: listingType, color: AppColors.text),
                  _DetailChip(
                    label: category,
                    color: AppColors.violetLightHover,
                  ),
                  _DetailChip(label: conditionChip, color: AppColors.lightBlue),
                ],
              ),
              const SizedBox(height: 12),
              Semantics(
                header: true,
                child: Text(
                  item.title,
                  style: textTheme.titleLarge?.copyWith(
                    fontSize: 24,
                    letterSpacing: -.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                price,
                style: textTheme.titleLarge?.copyWith(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: AppColors.violet,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.location_on_outlined, size: 19),
                  const SizedBox(width: 6),
                  Expanded(child: Text(item.location)),
                ],
              ),
            ],
          ),
        ),
        const _DetailDivider(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              const CircleAvatar(
                backgroundColor: AppColors.text,
                foregroundColor: AppColors.violet,
                radius: 25,
                child: Icon(Icons.person_outline),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Seller',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text('Profil penjual belum tersedia.'),
                  ],
                ),
              ),
              if (onChat != null)
                IconButton.outlined(
                  tooltip: 'Chat with seller',
                  onPressed: onChat,
                  icon: const Icon(Icons.chat_bubble_outline),
                ),
            ],
          ),
        ),
        const _DetailDivider(),
        _DetailSection(
          title: 'Item details',
          children: [
            Text(
              detail.description,
              style: textTheme.bodyMedium?.copyWith(height: 1.55),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(color: AppColors.border, height: 1),
            ),
            _ItemSpec(label: 'Condition', value: Text(condition)),
            _ItemSpec(label: 'Category', value: Text(category)),
            _ItemSpec(label: 'Location', value: Text(item.location)),
            _ItemSpec(
              label: 'Status',
              value: _DetailChip(label: status, color: AppColors.text),
            ),
          ],
        ),
        const _DetailDivider(),
        const _DetailSection(
          title: 'Seller reviews',
          children: [
            _UnavailableDetail(
              message: 'Ulasan penjual belum terhubung di aplikasi.',
            ),
          ],
        ),
        const _DetailDivider(),
        const _DetailSection(
          title: 'More from this seller',
          children: [
            _UnavailableDetail(
              message:
                  'Barang lain dari penjual ini belum tersedia di aplikasi.',
            ),
          ],
        ),
        const _DetailDivider(),
        ExpansionTile(
          title: Text(
            'Seller information and socials',
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          tilePadding: const EdgeInsets.symmetric(horizontal: 4),
          childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          shape: const Border(),
          collapsedShape: const Border(),
          children: [
            Text('Meet the seller', style: textTheme.titleSmall),
            const SizedBox(height: 4),
            const Text(
              'Profil dan kontak penjual belum terhubung di aplikasi.',
            ),
          ],
        ),
        const Divider(color: AppColors.violetLightHover),
      ],
    );
  }
}

class _DetailChip extends StatelessWidget {
  const _DetailChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppSizes.radiusPill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: AppColors.violet,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _DetailDivider extends StatelessWidget {
  const _DetailDivider();

  @override
  Widget build(BuildContext context) =>
      const Divider(height: 40, color: AppColors.violetLightHover);
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700, fontSize: 18),
            ),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

class _UnavailableDetail extends StatelessWidget {
  const _UnavailableDetail({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.lightYellow,
        borderRadius: BorderRadius.circular(AppSizes.radius),
      ),
      child: Padding(padding: const EdgeInsets.all(14), child: Text(message)),
    );
  }
}

class _ItemSpec extends StatelessWidget {
  const _ItemSpec({required this.label, required this.value});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: style?.copyWith(color: const Color(0xFF625E50)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: DefaultTextStyle.merge(
                style: const TextStyle(fontWeight: FontWeight.w600),
                child: value,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';

import 'catalogue_api.dart';
import 'catalogue_filters.dart';
import 'catalogue_widgets.dart';
import 'item_create_page.dart';

class ItemDetailPage extends StatefulWidget {
  const ItemDetailPage({
    super.key,
    required this.itemId,
    required this.api,
    this.onItemsChanged,
  });

  final int itemId;
  final CatalogueApi api;
  final VoidCallback? onItemsChanged;

  @override
  State<ItemDetailPage> createState() => _ItemDetailPageState();
}

class _ItemDetailPageState extends State<ItemDetailPage> {
  late Future<CatalogueItemDetail> _detail;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _detail = widget.api.fetchItem(widget.itemId);
  }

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
    final authorization = AppSessionScope.of(context).authorizationHeader;
    final canManage = widget.api.canManageItem(widget.itemId, authorization);
    return PopScope(
      canPop: !_deleting,
      child: Scaffold(
        appBar: AppBar(title: const Text('Detail barang')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: FutureBuilder<CatalogueItemDetail>(
                future: _detail,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(
                      child: CircularProgressIndicator(
                        semanticsLabel: 'Memuat detail barang',
                      ),
                    );
                  }
                  if (snapshot.hasError) {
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
                  final detail = snapshot.requireData;
                  return _ItemDetails(
                    detail: detail,
                    api: widget.api,
                    ownerActions: canManage
                        ? Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _deleting
                                    ? null
                                    : () => _edit(detail),
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Edit'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _deleting
                                    ? null
                                    : () => _confirmDelete(detail),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Theme.of(context)
                                      .colorScheme
                                      .error,
                                ),
                                icon: const Icon(Icons.delete_outline),
                                label: Text(_deleting ? 'Menghapus…' : 'Hapus'),
                              ),
                            ],
                          )
                        : null,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemDetails extends StatelessWidget {
  const _ItemDetails({
    required this.detail,
    required this.api,
    this.ownerActions,
  });

  final CatalogueItemDetail detail;
  final CatalogueApi api;
  final Widget? ownerActions;

  @override
  Widget build(BuildContext context) {
    final session = AppSessionScope.of(context);
    final item = detail.item;
    final textTheme = Theme.of(context).textTheme;
    final condition = _label('condition', detail.condition);
    final category = _label('category', detail.category);
    final listingType = _label('listing_type', detail.listingType);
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
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 4 / 3,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: AppColors.lightYellow,
                      child: CataloguePhoto(
                        photoUrl: item.photoUrl,
                        fit: BoxFit.contain,
                      ),
                    ),
                    if (!session.isAuthenticated)
                      Positioned(
                        right: 10,
                        top: 10,
                        child: IconButton.filledTonal(
                          tooltip: 'Log in to save to favorites',
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.lightPaper,
                            foregroundColor: AppColors.violet,
                          ),
                          onPressed: () => _openLogin(context),
                          icon: const Icon(Icons.favorite_border),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        item.title,
                        style: textTheme.titleLarge?.copyWith(
                          fontSize: 25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      [condition, category, listingType].join(' · '),
                      style: textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      price,
                      style: textTheme.titleLarge?.copyWith(
                        color: AppColors.violet,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Divider(height: 1),
                    const SizedBox(height: 12),
                    if (ownerActions case final actions?)
                      actions
                    else if (!session.isAuthenticated)
                      const _GuestItemActions()
                    else ...[
                      if (detail.status == 'available' &&
                          detail.listingType == 'sale') ...[
                        _AddToCart(itemId: item.id, api: api),
                        const SizedBox(height: 8),
                      ],
                      Text(
                        'Checkout, penawaran, dan chat penjual belum terhubung di aplikasi.',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _DetailSection(
          title: 'Item details',
          children: [
            Text(
              detail.description,
              style: textTheme.bodyMedium?.copyWith(height: 1.55),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1),
            ),
            _ItemSpec(label: 'Condition', value: condition),
            _ItemSpec(label: 'Category', value: category),
            _ItemSpec(label: 'Location', value: item.location),
            _ItemSpec(label: 'Status', value: status),
          ],
        ),
        const SizedBox(height: 14),
        const _DetailSection(
          title: 'Seller reviews',
          children: [Text('Ulasan penjual belum terhubung di aplikasi.')],
        ),
        const SizedBox(height: 14),
        const _DetailSection(
          title: 'More from this seller',
          children: [
            Text('Barang lain dari penjual ini belum tersedia di aplikasi.'),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            title: const Text(
              'Seller information and socials',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Text('Meet the seller', style: textTheme.titleMedium),
              const SizedBox(height: 6),
              const Text(
                'Profil dan kontak penjual belum terhubung di aplikasi.',
              ),
              if (!session.isAuthenticated)
                TextButton(
                  onPressed: () => _openLogin(context),
                  child: const Text('Log in'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  String _label(String field, String value) =>
      catalogueFilters[field]?.options[value] ?? value;
}

void _openLogin(BuildContext context) {
  Navigator.of(context).pushNamed<void>('/account');
}

class _GuestItemActions extends StatelessWidget {
  const _GuestItemActions();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: () => _openLogin(context),
                child: const Text('Buy'),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Add to cart',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.text,
                foregroundColor: AppColors.violet,
              ),
              onPressed: () => _openLogin(context),
              icon: const Icon(Icons.shopping_cart_outlined),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            OutlinedButton(
              onPressed: () => _openLogin(context),
              child: const Text('Make an offer'),
            ),
            OutlinedButton(
              onPressed: () => _openLogin(context),
              child: const Text('Chat'),
            ),
          ],
        ),
        Text(
          'Masuk untuk melanjutkan.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _AddToCart extends StatefulWidget {
  const _AddToCart({required this.itemId, required this.api});

  final int itemId;
  final CatalogueApi api;

  @override
  State<_AddToCart> createState() => _AddToCartState();
}

class _AddToCartState extends State<_AddToCart> {
  bool _adding = false;
  bool _inCart = false;
  String? _message;

  Future<void> _add() async {
    final authorization = AppSessionScope.of(context).authorizationHeader;
    if (authorization == null || _adding) return;
    setState(() {
      _adding = true;
      _message = null;
    });
    try {
      final message = await widget.api.addItemToCart(
        widget.itemId,
        authorization: authorization,
      );
      if (!mounted) return;
      setState(() {
        _inCart = true;
        _message = message;
      });
    } on CatalogueCartFailure catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Keranjang gagal diperbarui. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_inCart)
          FilledButton.icon(
            onPressed: _adding ? null : _add,
            icon: const Icon(Icons.shopping_cart_outlined),
            label: Text(_adding ? 'Menambahkan…' : 'Add to cart'),
          ),
        if (_message case final message?)
          Semantics(liveRegion: true, child: Text(message)),
      ],
    );
  }
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _ItemSpec extends StatelessWidget {
  const _ItemSpec({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

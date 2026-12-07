import 'package:flutter/material.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';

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
    return PopScope(
      canPop: !_deleting,
      child: FutureBuilder<CatalogueItemDetail>(
        future: _detail,
        builder: (context, snapshot) {
          final detail = snapshot.connectionState == ConnectionState.done
              ? snapshot.data
              : null;
          final actions = detail == null
              ? null
              : _actions(detail, authorization);

          return Scaffold(
            backgroundColor: AppColors.lightPaper,
            appBar: AppBar(
              title: const Text('Item detail'),
              centerTitle: true,
              toolbarHeight: 64,
              scrolledUnderElevation: 0,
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
                  child: _body(snapshot, detail),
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
  ) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const Center(
        child: CircularProgressIndicator(
          semanticsLabel: 'Memuat detail barang',
        ),
      );
    }
    if (detail != null) return _ItemDetails(detail: detail);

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

  Widget? _actions(CatalogueItemDetail detail, String? authorization) {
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
    if (detail.status != 'available' || detail.listingType != 'sale') {
      return null;
    }
    if (authorization != null) {
      return _AddToCart(itemId: detail.item.id, api: widget.api);
    }

    return FilledButton.icon(
      onPressed: () => Navigator.of(context).pushNamed<void>('/account'),
      icon: const Icon(Icons.shopping_cart_outlined),
      label: const Text('Log in to add to cart'),
      style: _primaryActionStyle,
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
  const _ItemDetails({required this.detail});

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
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppSizes.radius + 4),
            child: ColoredBox(
              color: AppColors.text,
              child: CataloguePhoto(photoUrl: item.photoUrl),
            ),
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
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: AppColors.text,
                foregroundColor: AppColors.violet,
                radius: 25,
                child: Icon(Icons.person_outline),
              ),
              SizedBox(width: 12),
              Expanded(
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
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_inCart)
          FilledButton.icon(
            onPressed: _adding ? null : _add,
            icon: const Icon(Icons.shopping_cart_outlined),
            style: _primaryActionStyle,
            label: Text(_adding ? 'Menambahkan…' : 'Add to cart'),
          ),
        if (_message case final message?)
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.text),
            ),
          ),
      ],
    );
  }
}

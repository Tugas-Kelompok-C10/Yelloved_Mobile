import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:yelloved_mobile/core/account_profile_action.dart';
import 'package:yelloved_mobile/theme/app_assets.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';

import 'catalogue_api.dart';

const _muted = Color(0xFF655067);
const _gap = 12.0;

typedef _Filter = ({String label, Map<String, String> options});

const _filters = <String, _Filter>{
  'category': (
    label: 'Kategori',
    options: {
      'fashion': 'Fashion',
      'electronics': 'Elektronik',
      'books': 'Buku & Keperluan Kuliah',
      'home': 'Perlengkapan Kos',
      'skincare': 'Skincare',
      'kitchen_houseware': 'Alat Masak & Houseware',
      'accessories': 'Aksesoris',
    },
  ),
  'condition': (
    label: 'Kondisi',
    options: {'like_new': 'Sangat Baik', 'good': 'Baik', 'fair': 'Layak Pakai'},
  ),
  'listing_type': (
    label: 'Tipe Listing',
    options: {'sale': 'Jual', 'free': 'Gratis', 'swap': 'Tukar'},
  ),
};

class ItemsPage extends StatefulWidget {
  const ItemsPage({super.key, this.api});

  final CatalogueApi? api;

  @override
  State<ItemsPage> createState() => _ItemsPageState();
}

class _ItemsPageState extends State<ItemsPage> {
  final _search = TextEditingController();
  final _selection = <String, String>{};
  late final _api = widget.api ?? CatalogueApi();
  late Future<List<CatalogueItem>> _items;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _items = _fetchItems();
  }

  Future<List<CatalogueItem>> _fetchItems() =>
      _api.fetchItems(query: _search.text.trim(), filters: _selection);

  void _reload() {
    _debounce?.cancel();
    final items = _fetchItems();
    setState(() {
      _items = items;
    });
  }

  void _reset() {
    _search.clear();
    _selection.clear();
    _reload();
  }

  Future<void> _chooseFilter(
    BuildContext context,
    String parameter,
    _Filter filter,
  ) async {
    FocusScope.of(context).unfocus();
    final current = _selection[parameter] ?? '';
    final options = {
      '': 'Semua ${filter.label.toLowerCase()}',
      ...filter.options,
    };
    final selected = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.lightPaper,
      builder: (context) => SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Text(
                filter.label,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final option in options.entries)
              ListTile(
                title: Text(option.value),
                selected: current == option.key,
                selectedTileColor: AppColors.text,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                trailing: current == option.key
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(context, option.key),
              ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null || selected == current) return;
    if (selected.isEmpty) {
      _selection.remove(parameter);
    } else {
      _selection[parameter] = selected;
    }
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: 64,
        title: Image.asset(
          AppAssets.logo,
          width: 48,
          height: 40,
          fit: BoxFit.contain,
          semanticLabel: 'Yelloved',
        ),
        actions: const [AccountProfileAction()],
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final gutter = width > 1000 ? (width - 960) / 2 : 16.0;
            final largeText = MediaQuery.textScalerOf(context).scale(16) > 21;
            final columns = switch (width) {
              _ when width <= 360 || largeText => 1,
              >= 720 => 3,
              _ => 2,
            };
            return CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 20),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _CatalogueIntro(),
                        const SizedBox(height: 22),
                        Semantics(
                          header: true,
                          child: Text(
                            'Catalogue',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _searchPanel(context),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 20),
                  sliver: FutureBuilder<List<CatalogueItem>>(
                    future: _items,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(
                              child: CircularProgressIndicator(
                                semanticsLabel: 'Memuat barang',
                              ),
                            ),
                          ),
                        );
                      }
                      if (snapshot.hasError) {
                        return SliverToBoxAdapter(
                          child: _CatalogueMessage(
                            icon: Icons.cloud_off_outlined,
                            title: 'Barang gagal dimuat.',
                            detail: 'Periksa koneksi, lalu coba lagi.',
                            action: FilledButton(
                              onPressed: _reload,
                              child: const Text('Coba Lagi'),
                            ),
                          ),
                        );
                      }
                      final items = snapshot.requireData;
                      if (items.isEmpty) {
                        return const SliverToBoxAdapter(
                          child: _CatalogueMessage(
                            icon: Icons.search_off_rounded,
                            title: 'Tidak ada barang ditemukan.',
                            detail: 'Coba kata kunci atau filter lain.',
                          ),
                        );
                      }
                      return _CatalogueResults(items: items, columns: columns);
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _searchPanel(BuildContext context) {
    final searchBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppSizes.radiusPill),
      borderSide: const BorderSide(color: AppColors.border),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.lightPaper,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(AppSizes.radius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    maxLength: 200,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      labelText: 'Cari barang',
                      prefixIcon: const Icon(CupertinoIcons.search, size: 20),
                      suffixIcon: ValueListenableBuilder(
                        valueListenable: _search,
                        builder: (context, value, child) => value.text.isEmpty
                            ? const SizedBox.shrink()
                            : IconButton(
                                tooltip: 'Hapus pencarian',
                                onPressed: () {
                                  _search.clear();
                                  _reload();
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                      counterText: '',
                      floatingLabelBehavior: FloatingLabelBehavior.never,
                      filled: true,
                      fillColor: AppColors.paper,
                      enabledBorder: searchBorder,
                      focusedBorder: searchBorder.copyWith(
                        borderSide: const BorderSide(
                          color: AppColors.violet,
                          width: 1.5,
                        ),
                      ),
                    ),
                    onChanged: (_) {
                      _debounce?.cancel();
                      _debounce = Timer(
                        const Duration(milliseconds: 300),
                        _reload,
                      );
                    },
                    onSubmitted: (_) => _reload(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Reset pencarian dan filter',
                  onPressed: _reset,
                  icon: const Icon(Icons.restart_alt_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final entry in _filters.entries)
                  OutlinedButton.icon(
                    onPressed: () =>
                        _chooseFilter(context, entry.key, entry.value),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(CupertinoIcons.chevron_down, size: 13),
                    label: Text(
                      entry.value.options[_selection[entry.key]] ??
                          entry.value.label,
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: _selection.containsKey(entry.key)
                          ? AppColors.text
                          : AppColors.paper,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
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

class _CatalogueIntro extends StatelessWidget {
  const _CatalogueIntro();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Temukan barang preloved di UI',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontSize: 28,
                      height: 1.2,
                      letterSpacing: -.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Pakaian, buku, elektronik, dan perlengkapan kos dari mahasiswa UI.',
                  style: TextStyle(color: _muted, fontSize: 13, height: 1.4),
                ),
              ],
            ),
          ),
          if (MediaQuery.textScalerOf(context).scale(16) <= 21 &&
              MediaQuery.sizeOf(context).width >= 365) ...[
            const SizedBox(width: 14),
            Transform.rotate(
              angle: .15,
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.text,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(
                  CupertinoIcons.bag,
                  color: AppColors.violet,
                  size: 28,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CatalogueResults extends StatelessWidget {
  const _CatalogueResults({required this.items, required this.columns});

  final List<CatalogueItem> items;
  final int columns;

  @override
  Widget build(BuildContext context) {
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Semantics(
              liveRegion: true,
              child: Text(
                '${items.length} barang ditemukan',
                style: const TextStyle(color: _muted, fontSize: 13),
              ),
            ),
          ),
        ),
        SliverList.builder(
          itemCount: (items.length / columns).ceil(),
          itemBuilder: (context, row) {
            return Padding(
              padding: const EdgeInsets.only(bottom: _gap),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var column = 0; column < columns; column++) ...[
                      if (column > 0) const SizedBox(width: _gap),
                      Expanded(
                        child: row * columns + column < items.length
                            ? _ItemCard(item: items[row * columns + column])
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item});

  final CatalogueItem item;

  @override
  Widget build(BuildContext context) {
    final photo = item.photoUrl;
    const fallback = ColoredBox(
      color: AppColors.text,
      child: Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          color: _muted,
          semanticLabel: 'Foto tidak tersedia',
        ),
      ),
    );
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 6 / 5,
            child: photo == null || photo.path.endsWith('.svg')
                ? fallback
                : Image.network(
                    photo.toString(),
                    fit: BoxFit.cover,
                    webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                    excludeFromSemantics: true,
                    errorBuilder: (context, error, stack) => fallback,
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item.price,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      color: _muted,
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        item.location,
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CatalogueMessage extends StatelessWidget {
  const _CatalogueMessage({
    required this.icon,
    required this.title,
    required this.detail,
    this.action,
  });

  final IconData icon;
  final String title;
  final String detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.lightYellow,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(AppSizes.radius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(icon, color: AppColors.violet, size: 28),
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(detail, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 12), action!],
          ],
        ),
      ),
    );
  }
}

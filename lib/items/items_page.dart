import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_sizes.dart';
import 'package:yelloved_mobile/widgets/top_nav.dart';

import 'catalogue_api.dart';
import 'catalogue_filters.dart';
import 'catalogue_listing_banner.dart';
import 'catalogue_widgets.dart';
import 'item_create_page.dart';
import 'item_detail_page.dart';

const _muted = Color(0xFF655067);
const _gap = 12.0;

class ItemsPage extends StatefulWidget {
  const ItemsPage({super.key, this.api, this.topNav, this.initialQuery = ''});

  final CatalogueApi? api;
  final PreferredSizeWidget? topNav;
  final String initialQuery;

  @override
  State<ItemsPage> createState() => _ItemsPageState();
}

class _ItemsPageState extends State<ItemsPage> {
  late final _search = TextEditingController(text: widget.initialQuery);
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

  Future<void> _refresh() async {
    _debounce?.cancel();
    final items = _fetchItems();
    setState(() => _items = items);
    try {
      await items;
    } catch (_) {
      // Keep the existing error state and let the user retry from the page.
    }
  }

  void _reset() {
    _search.clear();
    _selection.clear();
    _reload();
  }

  void _openItem(int id) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ItemDetailPage(
          itemId: id,
          api: _api,
          onItemsChanged: () {
            if (mounted) _reload();
          },
        ),
      ),
    );
  }

  Future<void> _openCreate() async {
    FocusScope.of(context).unfocus();
    final session = AppSessionScope.of(context);
    if (!session.isAuthenticated) {
      await Navigator.of(context).pushNamed<void>('/account');
      if (!mounted || !session.isAuthenticated) return;
    }

    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => ItemCreatePage(api: _api)),
    );
    if (!mounted || created != true) return;
    _reload();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Item added successfully.')),
    );
  }

  Future<void> _chooseFilter(
    BuildContext context,
    String parameter,
    CatalogueFilter filter,
  ) async {
    FocusScope.of(context).unfocus();
    final current = _selection[parameter] ?? '';
    final options = {
      '': 'Any ${filter.label.toLowerCase()}',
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
      appBar: widget.topNav ?? const CustomTopNav(),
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
            return RefreshIndicator(
              onRefresh: _refresh,
              child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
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
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  'Catalogue',
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              FilledButton.icon(
                                onPressed: _openCreate,
                                icon: const Icon(Icons.add),
                                label: const Text('List your item'),
                              ),
                            ],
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
                                semanticsLabel: 'Loading items',
                              ),
                            ),
                          ),
                        );
                      }
                      if (snapshot.hasError) {
                        return SliverToBoxAdapter(
                          child: CatalogueMessage(
                            icon: Icons.cloud_off_outlined,
                            title: 'Unable to load items.',
                            detail: 'Check your connection and try again.',
                            action: FilledButton(
                              onPressed: _reload,
                              child: const Text('Try Again'),
                            ),
                          ),
                        );
                      }
                      final items = snapshot.requireData;
                      if (items.isEmpty) {
                        return const SliverToBoxAdapter(
                          child: CatalogueMessage(
                            icon: Icons.search_off_rounded,
                            title: 'No items found.',
                            detail:
                                'Try another search or adjust your filters.',
                          ),
                        );
                      }
                      return _CatalogueResults(
                        items: items,
                        columns: columns,
                        onOpenItem: _openItem,
                      );
                    },
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 24),
                  sliver: SliverToBoxAdapter(
                    child: CatalogueListingBanner(onListItem: _openCreate),
                  ),
                ),
              ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _searchPanel(BuildContext context) {
    final searchBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppSizes.radiusPill),
      borderSide: const BorderSide(color: AppColors.violet),
    );
    return Column(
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
                  hintText: 'Search items...',
                  prefixIcon: const Icon(Icons.search, color: AppColors.violet),
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  suffixIconConstraints: const BoxConstraints(),
                  suffixIcon: ValueListenableBuilder(
                    valueListenable: _search,
                    builder: (context, value, child) => value.text.isEmpty
                        ? const SizedBox.shrink()
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _search.clear();
                              _reload();
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                  ),
                  counterText: '',
                  filled: true,
                  fillColor: AppColors.lightPaper,
                  border: searchBorder,
                  enabledBorder: searchBorder,
                  focusedBorder: searchBorder.copyWith(
                    borderSide: const BorderSide(
                      color: AppColors.violet,
                      width: 2,
                    ),
                  ),
                ),
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 300), _reload);
                },
                onSubmitted: (_) => _reload(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Reset search and filters',
              onPressed: _reset,
              icon: const Icon(Icons.restart_alt_rounded),
              style: IconButton.styleFrom(
                foregroundColor: AppColors.violet,
                backgroundColor: AppColors.lightPaper,
                side: const BorderSide(color: AppColors.violet),
                fixedSize: const Size(54, 54),
                shape: const CircleBorder(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 8,
            children: [
              for (final entry in catalogueSearchFilters.entries)
                _filterButton(context, entry.key, entry.value),
            ],
          ),
        ),
      ],
    );
  }

  Widget _filterButton(
    BuildContext context,
    String parameter,
    CatalogueFilter filter,
  ) {
    final selected = _selection[parameter];
    return OutlinedButton.icon(
      onPressed: () => _chooseFilter(context, parameter, filter),
      iconAlignment: IconAlignment.end,
      icon: const Icon(CupertinoIcons.chevron_down, size: 13),
      label: Text(filter.options[selected] ?? filter.label),
      style: OutlinedButton.styleFrom(
        foregroundColor: selected == null ? AppColors.violet : AppColors.text,
        backgroundColor: selected == null
            ? AppColors.lightPaper
            : AppColors.violet,
        side: const BorderSide(color: AppColors.violet),
        shape: const StadiumBorder(),
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        textStyle: Theme.of(context).textTheme.labelMedium
            ?.copyWith(fontWeight: FontWeight.w600),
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
                    'Find preloved items around UI',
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
                  'Clothing, books, electronics, and dorm essentials from UI students.',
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
  const _CatalogueResults({
    required this.items,
    required this.columns,
    required this.onOpenItem,
  });

  final List<CatalogueItem> items;
  final int columns;
  final ValueChanged<int> onOpenItem;

  @override
  Widget build(BuildContext context) {
    final count = items.length;
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Semantics(
              liveRegion: true,
              child: Text(
                count == 1 ? '1 item found' : '$count items found',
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
                            ? _ItemCard(
                                item: items[row * columns + column],
                                onOpenItem: onOpenItem,
                              )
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
  const _ItemCard({required this.item, required this.onOpenItem});

  final CatalogueItem item;
  final ValueChanged<int> onOpenItem;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onOpenItem(item.id),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 6 / 5,
              child: CataloguePhoto(photoUrl: item.photoUrl),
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
      ),
    );
  }
}

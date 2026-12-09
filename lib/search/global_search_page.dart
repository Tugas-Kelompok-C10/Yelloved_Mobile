import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/items/catalogue_api.dart';
import 'package:yelloved_mobile/items/item_detail_page.dart';
import 'package:yelloved_mobile/items/items_page.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/wanted_board/wanted_api.dart';
import 'package:yelloved_mobile/wanted_board/wanted_board_page.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post.dart';

class GlobalSearchPage extends StatefulWidget {
  const GlobalSearchPage({super.key, this.catalogueApi, this.wantedApi});

  final CatalogueApi? catalogueApi;
  final WantedApi? wantedApi;

  @override
  State<GlobalSearchPage> createState() => _GlobalSearchPageState();
}

class _GlobalSearchPageState extends State<GlobalSearchPage> {
  static const _historyKey = 'yelloved.recent-searches';
  final _query = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  late final CatalogueApi _catalogue = widget.catalogueApi ?? CatalogueApi();
  WantedApi? _wanted;
  List<CatalogueItem> _items = const [];
  List<WantedPost> _posts = const [];
  List<String> _history = const [];
  String? _error;
  bool _loading = false;
  bool _expanded = false;
  int _version = 0;
  int _emptyTab = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _wanted ??=
        widget.wantedApi ?? WantedApi(session: AppSessionScope.of(context));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _expanded = true);
      _focus.requestFocus();
    });
    unawaited(_loadHistory());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _version++;
    _query.dispose();
    _focus.dispose();
    if (widget.catalogueApi == null) _catalogue.close();
    if (widget.wantedApi == null) _wanted?.close();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() => _history = prefs.getStringList(_historyKey) ?? const []);
      }
    } catch (_) {
      // Search still works when local history is unavailable.
    }
  }

  Future<void> _remember(String query) async {
    final text = query.trim();
    if (text.isEmpty) return;
    final next = [
      text,
      ..._history.where((value) => value.toLowerCase() != text.toLowerCase()),
    ].take(6).toList();
    if (mounted) setState(() => _history = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_historyKey, next);
    } catch (_) {
      // Keep recent searches in memory for this session.
    }
  }

  Future<void> _clearHistory() async {
    if (mounted) setState(() => _history = const []);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_historyKey);
    } catch (_) {}
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final version = ++_version;
    final query = value.trim();
    setState(() {
      _error = null;
      _loading = query.isNotEmpty;
      _emptyTab = 0;
      if (query.isEmpty) {
        _items = const [];
        _posts = const [];
      }
    });
    if (query.isNotEmpty) {
      _debounce = Timer(
        const Duration(milliseconds: 300),
        () => _search(query, version),
      );
    }
  }

  Future<void> _search(String query, int version) async {
    try {
      final results = await Future.wait<Object>([
        _catalogue.fetchItems(query: query, filters: const {}),
        _wanted!.fetchWantedPage(search: query),
      ]);
      if (!mounted || version != _version || _query.text.trim() != query) {
        return;
      }
      final items = results[0] as List<CatalogueItem>;
      final posts = results[1] as WantedPostPage;
      setState(() {
        _items = items.take(4).toList();
        _posts = posts.results.take(4).toList();
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted || version != _version) return;
      setState(() {
        _loading = false;
        _error = 'Search is taking a moment. Check your connection and retry.';
      });
    }
  }

  void _retry() {
    final query = _query.text.trim();
    if (query.isEmpty) return;
    _debounce?.cancel();
    final version = ++_version;
    setState(() {
      _loading = true;
      _error = null;
    });
    unawaited(_search(query, version));
  }

  Future<void> _openItem(CatalogueItem item) async {
    await _remember(_query.text);
    if (!mounted) return;
    _focus.unfocus();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ItemDetailPage(itemId: item.id, api: _catalogue),
      ),
    );
  }

  Future<void> _openWanted(WantedPost post) async {
    await _remember(_query.text);
    if (!mounted) return;
    _focus.unfocus();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => WantedBoardPage(
          api: _wanted,
          initialSearch: _query.text.trim(),
          initialPost: post,
        ),
      ),
    );
  }

  Future<void> _seeAll({required bool wanted}) async {
    await _remember(_query.text);
    if (!mounted) return;
    _focus.unfocus();
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => wanted
            ? WantedBoardPage(api: _wanted, initialSearch: _query.text.trim())
            : ItemsPage(api: _catalogue, initialQuery: _query.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.text.trim();
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: AppColors.violet,
              padding: const EdgeInsets.fromLTRB(8, 10, 16, 10),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.pop(context),
                    color: AppColors.text,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) => Align(
                        alignment: Alignment.centerLeft,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                          width: _expanded ? constraints.maxWidth : 48,
                          height: 48,
                          clipBehavior: Clip.hardEdge,
                          decoration: BoxDecoration(
                            color: AppColors.lightPaper,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: TextField(
                            controller: _query,
                            focusNode: _focus,
                            maxLength: 70,
                            onChanged: _onQueryChanged,
                            onSubmitted: (_) {
                              unawaited(_remember(_query.text));
                              _retry();
                            },
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              counterText: '',
                              hintText: 'Search items or wanted posts...',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: query.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear search',
                                      icon: const Icon(Icons.close),
                                      onPressed: () {
                                        _query.clear();
                                        _onQueryChanged('');
                                      },
                                    ),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 13,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(16),
                children: [
                  if (query.isEmpty) ...[
                    Row(
                      children: [
                        const Expanded(child: Text('Recent searches')),
                        if (_history.isNotEmpty)
                          TextButton(
                            onPressed: _clearHistory,
                            child: const Text('Clear all'),
                          ),
                      ],
                    ),
                    if (_history.isEmpty) const Text('No recent searches yet.'),
                    for (final recent in _history)
                      ListTile(
                        leading: const Icon(Icons.history),
                        title: Text(recent),
                        onTap: () {
                          _query.text = recent;
                          _query.selection = TextSelection.collapsed(
                            offset: recent.length,
                          );
                          _onQueryChanged(recent);
                        },
                      ),
                  ] else if (_loading) ...[
                    const Center(child: CircularProgressIndicator()),
                    const SizedBox(height: 12),
                    const Center(
                      child: Text('Finding items and wanted posts…'),
                    ),
                  ] else if (_error != null) ...[
                    Text(_error!),
                    TextButton.icon(
                      onPressed: _retry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ] else if (_items.isEmpty && _posts.isEmpty) ...[
                    Text(
                      'Results for “$query”',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (index, label) in const [
                          (0, 'All'),
                          (1, 'Items  0'),
                          (2, 'Wanted Posts  0'),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: _emptyTab == index,
                            showCheckmark: false,
                            selectedColor: AppColors.violet,
                            labelStyle: TextStyle(
                              color: _emptyTab == index
                                  ? AppColors.text
                                  : AppColors.violet,
                            ),
                            onSelected: (_) =>
                                setState(() => _emptyTab = index),
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    CustomPaint(
                      painter: const _EmptySearchBorder(),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'No matches for “$query”.',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Try another keyword, or pin what you need and let the community help you find it.',
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: () => _seeAll(wanted: true),
                              icon: const Icon(Icons.push_pin_outlined),
                              label: const Text('Pin What You Wanted'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ] else ...[
                    Text(
                      'Items for sale or free',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (_items.isEmpty) ...[
                      const Text(
                        'No matching items. Pin what you need on the Wanted Board.',
                      ),
                      TextButton.icon(
                        onPressed: () => _seeAll(wanted: true),
                        icon: const Icon(Icons.push_pin_outlined),
                        label: const Text('Pin what you need'),
                      ),
                    ],
                    for (final item in _items)
                      ListTile(
                        title: Text(item.title),
                        subtitle: Text(item.location),
                        onTap: () => _openItem(item),
                      ),
                    TextButton(
                      onPressed: () => _seeAll(wanted: false),
                      child: const Text('See all items'),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Wanted posts',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (_posts.isEmpty)
                      const Text('No matching wanted posts yet.'),
                    for (final post in _posts)
                      ListTile(
                        title: Text(post.title),
                        subtitle: Text(post.location),
                        onTap: () => _openWanted(post),
                      ),
                    TextButton(
                      onPressed: () => _seeAll(wanted: true),
                      child: const Text('See all wanted posts'),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptySearchBorder extends CustomPainter {
  const _EmptySearchBorder();

  @override
  void paint(Canvas canvas, Size size) {
    final border = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.5),
          const Radius.circular(20),
        ),
      );
    final paint = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke;
    for (final metric in border.computeMetrics()) {
      for (double offset = 0; offset < metric.length; offset += 8) {
        canvas.drawPath(metric.extractPath(offset, offset + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_EmptySearchBorder oldDelegate) => false;
}

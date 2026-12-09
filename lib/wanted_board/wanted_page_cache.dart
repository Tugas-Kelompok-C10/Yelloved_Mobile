import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post.dart';

class WantedPageCache {
  WantedPageCache({required String source})
    : _namespace = 'wanted_page_v2_${base64Url.encode(utf8.encode(source))}_';

  final String _namespace;
  String get _indexKey => '${_namespace}index';
  static const _maxPages = 20;

  Future<WantedPostPage?> read({
    required int page,
    required String search,
    required String category,
    required String sort,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final value = preferences.getString(
      _cacheKey(page: page, search: search, category: category, sort: sort),
    );
    if (value == null) return null;
    try {
      return WantedPostPage.fromJson(jsonDecode(value) as Map<String, dynamic>);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<void> write({
    required int page,
    required String search,
    required String category,
    required String sort,
    required WantedPostPage value,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final key = _cacheKey(
      page: page,
      search: search,
      category: category,
      sort: sort,
    );
    await preferences.setString(key, jsonEncode(value.toJson()));

    final keys = preferences.getStringList(_indexKey) ?? <String>[];
    keys.remove(key);
    keys.insert(0, key);
    for (final staleKey in keys.skip(_maxPages)) {
      await preferences.remove(staleKey);
    }
    await preferences.setStringList(_indexKey, keys.take(_maxPages).toList());
  }

  Future<void> removePost(String postId) async {
    final preferences = await SharedPreferences.getInstance();
    final keys = preferences.getStringList(_indexKey) ?? <String>[];
    for (final key in keys) {
      final encoded = preferences.getString(key);
      if (encoded == null) continue;
      try {
        final page = jsonDecode(encoded) as Map<String, dynamic>;
        final results = (page['results'] as List<dynamic>?) ?? <dynamic>[];
        final filtered = results.where((item) {
          return item is! Map<String, dynamic> ||
              item['id']?.toString() != postId;
        }).toList();
        if (filtered.length == results.length) continue;
        final count = page['count'] as int? ?? results.length;
        page['count'] = count > 0 ? count - 1 : 0;
        page['results'] = filtered;
        await preferences.setString(key, jsonEncode(page));
      } on FormatException {
        continue;
      } on TypeError {
        continue;
      }
    }
  }

  String _cacheKey({
    required int page,
    required String search,
    required String category,
    required String sort,
  }) {
    final queryKey = base64Url.encode(
      utf8.encode('$search\u0000$category\u0000$sort\u0000$page'),
    );
    return '$_namespace$queryKey';
  }
}

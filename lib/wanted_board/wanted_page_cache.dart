import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post.dart';

class WantedPageCache {
  static const _cachePrefix = 'wanted_page_v1_';
  static const _indexKey = 'wanted_page_v1_index';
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

  String _cacheKey({
    required int page,
    required String search,
    required String category,
    required String sort,
  }) {
    final queryKey = base64Url.encode(
      utf8.encode('$search\u0000$category\u0000$sort\u0000$page'),
    );
    return '$_cachePrefix$queryKey';
  }
}

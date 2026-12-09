import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:yelloved_mobile/account_profile/account_api.dart'
    show AccountApi;
import 'package:yelloved_mobile/core/api_config.dart';
import 'package:yelloved_mobile/core/app_session.dart';

import 'matching_models.dart';

/// Client for `/item-matching/api/`. Every endpoint needs login, so each call
/// sends the token from [AppSession]. Constructing it makes no request.
class MatchingApi {
  MatchingApi({
    required this.session,
    http.Client? client,
    String baseUrl = ApiConfig.baseUrl,
    this.timeout = const Duration(seconds: 15),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _baseUri = Uri.parse(baseUrl);

  static const _path = '/item-matching/api/';

  final AppSession session;
  final http.Client _client;
  final bool _ownsClient;
  final Uri _baseUri;

  /// Server root, so pages opened from here can talk to the same server.
  String get baseUrl => _baseUri.toString();
  /// Null means no client-side timeout (used by the navbar badge, which
  /// should never leave a timer behind).
  final Duration? timeout;

  // ---- Dashboard ----

  Future<MatchingDashboard> fetchDashboard(MatchingTab tab) async {
    final data = await _request('GET', _path, query: {'tab': tab.key});
    return MatchingDashboard.fromJson(data as Map<String, dynamic>);
  }

  /// Counts for the navbar Activity popover, like the web's
  /// `matching_summary` (item_matching/context_processors.py).
  Future<MatchingSummary> fetchSummary() async {
    final dashboards = await Future.wait(
      MatchingTab.values.map(fetchDashboard),
    );
    return MatchingSummary.fromDashboards(dashboards);
  }

  // ---- Create ----

  Future<List<({int id, String title})>> fetchOfferItems(int itemId) async {
    final data = await _request('GET', '${_path}item/$itemId/request/');
    return [
      for (final item in (data['offered_items'] as List))
        (id: item['id'] as int, title: item['title'] as String),
    ];
  }

  /// [offerPrice] is required for sale listings, [offeredItemId] for swap
  /// listings. Leave both null for free items.
  Future<ItemRequest> createRequest({
    required int itemId,
    String message = '',
    String? offerPrice,
    int? offeredItemId,
  }) async {
    final data = await _request(
      'POST',
      '${_path}item/$itemId/request/',
      body: {
        'message': message,
        'offer_price': ?offerPrice,
        'offered_item': ?offeredItemId,
      },
    );
    return ItemRequest.fromJson(data as Map<String, dynamic>);
  }

  /// Offers one of the user's own available items for a wanted post.
  /// Photo offers stay in `WantedApi.sendPhotoOffer`.
  Future<ItemOffer> createOffer({
    required String wantedId,
    required int itemId,
    String message = '',
  }) async {
    final data = await _request(
      'POST',
      '${_path}wanted/${Uri.encodeComponent(wantedId)}/offer-item/',
      body: {'item': itemId, 'message': message},
    );
    return ItemOffer.fromJson(data as Map<String, dynamic>);
  }

  Future<List<({MatchSuggestion match, bool wanted})>>
  fetchHomeSuggestions() async {
    final data = await _request('GET', '${_path}home-suggestions/');
    return [
      for (final row in (data as List).cast<Map<String, dynamic>>())
        (match: MatchSuggestion.fromJson(row), wanted: row['kind'] == 'wanted'),
    ];
  }

  /// The user's own available items, for "Offer one of my items".
  /// Read from the Account profile's posted-items endpoint.
  Future<List<OwnItem>> fetchMyAvailableItems() async {
    final data = await _request('GET', AccountApi.postedItemsPath);
    final results = data is Map ? data['results'] : data;
    return (results as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(OwnItem.fromJson)
        .where((item) => item.isAvailable)
        .toList();
  }

  // ---- Suggestions ----

  /// Owner of the wanted post only (403 otherwise).
  Future<List<MatchSuggestion>> fetchWantedSuggestions(String wantedId) async {
    final data = await _request(
      'GET',
      '${_path}wanted/${Uri.encodeComponent(wantedId)}/matches/',
    );
    return _suggestions(data);
  }

  /// Owner of the item only (403 otherwise).
  Future<List<MatchSuggestion>> fetchItemSuggestions(int itemId) async {
    final data = await _request('GET', '${_path}item/$itemId/matches/');
    return _suggestions(data);
  }

  // ---- Status transitions (409 when no longer allowed) ----

  Future<ItemRequest> acceptRequest(int id) => _requestAction(id, 'accept');
  Future<ItemRequest> rejectRequest(int id) => _requestAction(id, 'reject');
  Future<ItemRequest> cancelRequest(int id) => _requestAction(id, 'cancel');

  Future<ItemOffer> acceptOffer(int id) => _offerAction(id, 'accept');
  Future<ItemOffer> rejectOffer(int id) => _offerAction(id, 'reject');
  Future<ItemOffer> withdrawOffer(int id) => _offerAction(id, 'withdraw');

  /// Media paths from the server may be relative (`/media/...`).
  String? absoluteUrl(String? path) {
    if (path == null || path.isEmpty) return null;
    return _baseUri.resolve(path).toString();
  }

  // An injected client may be shared with other modules: caller closes it.
  void close() {
    if (_ownsClient) _client.close();
  }

  Future<ItemRequest> _requestAction(int id, String action) async {
    final data = await _request('POST', '${_path}request/$id/$action/');
    return ItemRequest.fromJson(data as Map<String, dynamic>);
  }

  Future<ItemOffer> _offerAction(int id, String action) async {
    final data = await _request('POST', '${_path}offer/$id/$action/');
    return ItemOffer.fromJson(data as Map<String, dynamic>);
  }

  List<MatchSuggestion> _suggestions(dynamic data) {
    return (data as List)
        .cast<Map<String, dynamic>>()
        .map(MatchSuggestion.fromJson)
        .toList();
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final authorization = session.authorizationHeader;
    if (authorization == null) {
      throw const MatchingApiException(
        'Sign in to open Item Matching.',
        statusCode: 401,
      );
    }

    final uri = _baseUri.resolve(path).replace(queryParameters: query);
    final request = http.Request(method, uri)
      ..headers['Accept'] = 'application/json'
      ..headers['Authorization'] = authorization;
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    late http.Response response;
    try {
      final limit = timeout;
      final sending = _client.send(request);
      final streamed = await (limit == null ? sending : sending.timeout(limit));
      final reading = http.Response.fromStream(streamed);
      response = await (limit == null ? reading : reading.timeout(limit));
    } on TimeoutException {
      throw const MatchingApiException('Request timed out. Please try again.');
    } on http.ClientException {
      throw const MatchingApiException('Unable to connect to the server.');
    }

    dynamic data;
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw MatchingApiException(
        response.statusCode == 404 && path.endsWith('/request/')
            ? 'The server does not support offers for this listing yet. Your draft is still here.'
            : 'The server returned an unexpected response. Please try again.',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MatchingApiException(
        _errorMessage(data, response.statusCode),
        statusCode: response.statusCode,
        errors: data,
      );
    }
    return data;
  }

  String _errorMessage(dynamic data, int code) {
    if (data is Map) {
      final detail = data['detail'];
      if (detail is String) return detail;
      if (detail is List) return detail.join('\n');
      final fields = data.entries.map((entry) {
        final value = entry.value;
        final text = value is List ? value.join(', ') : '$value';
        return entry.key == 'non_field_errors' ? text : '${entry.key}: $text';
      });
      if (fields.isNotEmpty) return fields.join('\n');
    }
    return 'Request failed ($code).';
  }
}

class MatchingApiException implements Exception {
  const MatchingApiException(this.message, {this.statusCode, this.errors});

  final String message;
  final int? statusCode;

  /// Raw DRF error body, e.g. field errors keyed by field name.
  final Object? errors;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;

  /// The item/post/request changed state; reload the dashboard.
  bool get isConflict => statusCode == 409;

  @override
  String toString() => message;
}

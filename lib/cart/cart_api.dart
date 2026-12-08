import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:yelloved_mobile/core/api_config.dart';
import 'package:yelloved_mobile/items/catalogue_api.dart';

class CartApi {
  CartApi({String baseUrl = ApiConfig.baseUrl, http.Client? client})
    : _baseUrl = Uri.parse(baseUrl),
      _client = client ?? http.Client();

  static const _cartPath = '/transactions/api/cart/';
  final Uri _baseUrl;
  final http.Client _client;

  Future<List<CartEntry>> fetchCart(String authorization) async {
    final uri = _baseUrl.resolve(_cartPath);
    final response = await _request('GET', uri, authorization);
    _check(response, 200);
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body case {'results': List<Object?> entries}) {
      return [for (final entry in entries) CartEntry.fromJson(entry, uri)];
    }
    throw const FormatException('Invalid cart response.');
  }

  Future<void> remove(String authorization, int cartItemId) async {
    final response = await _request(
      'DELETE',
      _baseUrl.resolve('$_cartPath$cartItemId/'),
      authorization,
    );
    _check(response, 200);
  }

  Future<String> checkoutCod({
    required String authorization,
    List<int>? cartItemIds,
    int? itemId,
    required String meetingLocation,
    required DateTime meetingTime,
  }) async {
    final response = await _request(
      'POST',
      _baseUrl.resolve('/transactions/api/checkout/cod/'),
      authorization,
      body: {
        'cart_item_ids': ?cartItemIds,
        'item_id': ?itemId,
        'cod_meeting_location': meetingLocation,
        'cod_meeting_time': meetingTime.toUtc().toIso8601String(),
      },
    );
    _check(response, 201);
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body case {'order_id': String id} when id.isNotEmpty) return id;
    throw const FormatException('Invalid checkout response.');
  }

  Future<http.Response> _request(
    String method,
    Uri uri,
    String authorization, {
    Map<String, Object>? body,
  }) async {
    final request = http.Request(method, uri)
      ..headers['Accept'] = 'application/json'
      ..headers['Authorization'] = authorization;
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 12));
    return http.Response.fromStream(response)
        .timeout(const Duration(seconds: 12));
  }

  void _check(http.Response response, int expected) {
    if (response.statusCode != expected) {
      throw CartApiException(response.statusCode);
    }
  }

  void close() => _client.close();
}

class CartApiException implements Exception {
  const CartApiException(this.statusCode);

  final int statusCode;

  bool get needsSignIn => statusCode == 401 || statusCode == 403;
}

class CartEntry {
  const CartEntry({
    required this.id,
    required this.item,
    required this.category,
    required this.condition,
    required this.listingType,
    required this.status,
    required this.currency,
    required this.priceInMinorUnits,
  });

  factory CartEntry.fromJson(Object? value, Uri endpoint) {
    if (value case {
      'cart_item_id': int id,
      'item': final Map<String, dynamic> item,
    }) {
      return CartEntry(
        id: id,
        item: CatalogueItem.fromJson(item, endpoint),
        category: item['category'] as String,
        condition: item['condition'] as String,
        listingType: item['listing_type'] as String,
        status: item['status'] as String,
        currency: item['currency'] as String,
        priceInMinorUnits: _readPrice(item['price'] as String?),
      );
    }
    throw const FormatException('Invalid cart item.');
  }

  final int id;
  final CatalogueItem item;
  final String category;
  final String condition;
  final String listingType;
  final String status;
  final String currency;
  final int? priceInMinorUnits;

  // The COD endpoint sums raw prices and does not convert foreign currencies.
  bool get canCheckout =>
      listingType == 'sale' &&
      status == 'available' &&
      currency == 'IDR' &&
      priceInMinorUnits != null;

  static int? _readPrice(String? price) {
    if (price == null) return null;
    final parts = price.split('.');
    if (parts.length > 2 || (parts.length == 2 && parts.last.length > 2)) {
      throw const FormatException('Invalid cart price.');
    }
    return int.parse(parts.first) * 100 +
        (parts.length == 1 ? 0 : int.parse(parts.last.padRight(2, '0')));
  }
}

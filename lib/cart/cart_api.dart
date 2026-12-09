
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:yelloved_mobile/core/api_config.dart';
import 'package:yelloved_mobile/items/catalogue_api.dart';

class CartApi {
  CartApi({String baseUrl = ApiConfig.baseUrl, http.Client? client})
    : _baseUrl = Uri.parse(baseUrl),
      _client = client ?? http.Client();

  static const _cartPath = '/transactions/api/cart/';
  static const _checkoutCodPath =
      '/transactions/api/checkout/cod/';
  static const _checkoutQrisPath =
      '/transactions/api/checkout/qris/';
  static const _checkoutVaPath =
      '/transactions/api/checkout/va/';

  final Uri _baseUrl;

  String get baseUrl => _baseUrl.toString();
  final http.Client _client;

  // ==========================================================
  // FETCH CART
  // ==========================================================

  Future<List<CartEntry>> fetchCart(String authorization) async {
    final uri = _baseUrl.resolve(_cartPath);

    final response = await _request(
      'GET',
      uri,
      authorization,
    );

    _check(response, 200);

    final body = jsonDecode(
      utf8.decode(response.bodyBytes),
    );

    if (body case {'results': List<Object?> entries}) {
      return [
        for (final entry in entries)
          CartEntry.fromJson(entry, uri),
      ];
    }

    throw const FormatException('Invalid cart response.');
  }

  // ==========================================================
  // REMOVE CART ITEM
  // ==========================================================

  Future<void> remove(
    String authorization,
    int cartItemId,
  ) async {
    final response = await _request(
      'DELETE',
      _baseUrl.resolve('$_cartPath$cartItemId/'),
      authorization,
    );

    _check(response, 200);
  }

  // ==========================================================
  // CHECKOUT COD
  // ==========================================================

  Future<String> checkoutCod({
    required String authorization,
    List<int>? cartItemIds,
    int? itemId,
    required String meetingLocation,
    required DateTime meetingTime,
  }) async {
    if ((cartItemIds == null || cartItemIds.isEmpty) &&
        itemId == null) {
      throw const CartApiException(
        400,
        'Pilih minimal satu barang untuk checkout.',
      );
    }

    if (meetingLocation.trim().isEmpty) {
      throw const CartApiException(
        400,
        'Lokasi pertemuan wajib diisi.',
      );
    }

    final response = await _request(
      'POST',
      _baseUrl.resolve(_checkoutCodPath),
      authorization,
      body: {
        'cart_item_ids': ?cartItemIds,
        'item_id': ?itemId,
        'cod_meeting_location': meetingLocation.trim(),
        'cod_meeting_time': meetingTime.toUtc().toIso8601String(),
      },
    );

    final data = _checkoutResponse(response);

    final orderId = data['order_id'];

    if (orderId is String && orderId.isNotEmpty) {
      return orderId;
    }

    throw const FormatException(
      'Invalid checkout response.',
    );
  }

  // ==========================================================
  // CHECKOUT QRIS
  // ==========================================================

  Future<Map<String, dynamic>> checkoutQris({
    required String authorization,
    required List<int> cartItemIds,
    required int addressId,
  }) async {
    if (cartItemIds.isEmpty) {
      throw const CartApiException(
        400,
        'Pilih minimal satu barang untuk checkout.',
      );
    }

    final response = await _request(
      'POST',
      _baseUrl.resolve(_checkoutQrisPath),
      authorization,
      body: {
        'cart_item_ids': cartItemIds,
        'address_id': addressId,
      },
    );

    return _checkoutResponse(response);
  }

  // ==========================================================
  // CHECKOUT VIRTUAL ACCOUNT
  // ==========================================================

  Future<Map<String, dynamic>> checkoutVa({
    required String authorization,
    required List<int> cartItemIds,
    required int addressId,
    required String bankCode,
  }) async {
    const allowedBanks = {
      'bca',
      'bni',
      'bri',
      'mandiri',
      'permata',
    };

    if (cartItemIds.isEmpty) {
      throw const CartApiException(
        400,
        'Pilih minimal satu barang untuk checkout.',
      );
    }

    final normalizedBank = bankCode.toLowerCase().trim();

    if (!allowedBanks.contains(normalizedBank)) {
      throw const CartApiException(
        400,
        'Bank Virtual Account tidak didukung.',
      );
    }

    final response = await _request(
      'POST',
      _baseUrl.resolve(_checkoutVaPath),
      authorization,
      body: {
        'cart_item_ids': cartItemIds,
        'address_id': addressId,
        'bank_code': normalizedBank,
      },
    );

    return _checkoutResponse(response);
  }

  // ==========================================================
  // CHECKOUT RESPONSE
  // ==========================================================

  Map<String, dynamic> _checkoutResponse(
    http.Response response,
  ) {
    if (response.statusCode != 201) {
      final data = _decode(response);

      throw CartApiException(
        response.statusCode,
        _readMessage(
          data,
          'Checkout gagal. Silakan coba kembali.',
        ),
      );
    }

    final data = _decode(response);

    if (data['order_id'] is! String ||
        (data['order_id'] as String).isEmpty) {
      throw const FormatException(
        'Invalid checkout response.',
      );
    }

    return data;
  }

  // ==========================================================
  // DECODE RESPONSE
  // ==========================================================

  Map<String, dynamic> _decode(
    http.Response response,
  ) {
    try {
      final decoded = jsonDecode(
        utf8.decode(response.bodyBytes),
      );

      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // Response bukan JSON yang valid.
    }

    return <String, dynamic>{};
  }

  String _readMessage(
    Map<String, dynamic> data,
    String fallback,
  ) {
    final message = data['message'] ?? data['detail'];

    if (message is String && message.trim().isNotEmpty) {
      return message;
    }

    if (message is List) {
      return message.join('\n');
    }

    return fallback;
  }

  // ==========================================================
  // HTTP REQUEST
  // ==========================================================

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
        .timeout(const Duration(seconds: 30));

    return http.Response.fromStream(response)
        .timeout(const Duration(seconds: 30));
  }

  // ==========================================================
  // STATUS CHECK
  // ==========================================================

  void _check(
    http.Response response,
    int expected,
  ) {
    if (response.statusCode != expected) {
      final data = _decode(response);

      throw CartApiException(
        response.statusCode,
        _readMessage(
          data,
          'Request gagal. Silakan coba kembali.',
        ),
      );
    }
  }

  void close() => _client.close();
}

// ============================================================
// CART API EXCEPTION
// ============================================================

class CartApiException implements Exception {
  const CartApiException(
    this.statusCode, [
    this.message = 'Terjadi kesalahan.',
  ]);

  final int statusCode;
  final String message;

  bool get needsSignIn =>
      statusCode == 401 || statusCode == 403;

  @override
  String toString() => message;
}

// ============================================================
// CART ENTRY
// ============================================================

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

  factory CartEntry.fromJson(
    Object? value,
    Uri endpoint,
  ) {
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
        priceInMinorUnits: _readPrice(
          item['price'] as String?,
        ),
      );
    }

    throw const FormatException(
      'Invalid cart item.',
    );
  }

  final int id;
  final CatalogueItem item;
  final String category;
  final String condition;
  final String listingType;
  final String status;
  final String currency;
  final int? priceInMinorUnits;

  bool get canCheckout =>
      listingType == 'sale' &&
      status == 'available' &&
      currency == 'IDR' &&
      priceInMinorUnits != null;

  static int? _readPrice(String? price) {
    if (price == null) return null;

    final parts = price.split('.');

    if (parts.length > 2 ||
        (parts.length == 2 && parts.last.length > 2)) {
      throw const FormatException(
        'Invalid cart price.',
      );
    }

    return int.parse(parts.first) * 100 +
        (parts.length == 1
            ? 0
            : int.parse(parts.last.padRight(2, '0')));
  }
}

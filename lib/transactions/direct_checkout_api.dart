import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

// ============================================================
// CHECKOUT ADDRESS MODEL
// ============================================================

class CheckoutAddressOption {
  const CheckoutAddressOption({
    required this.id,
    required this.label,
    required this.recipientName,
    required this.phoneNumber,
    required this.streetAddress,
    required this.city,
    required this.province,
    required this.postalCode,
    required this.isDefault,
  });

  final int id;
  final String label;
  final String recipientName;
  final String phoneNumber;
  final String streetAddress;
  final String city;
  final String province;
  final String postalCode;
  final bool isDefault;

  String get displayText {
    final parts = [
      streetAddress,
      city,
      province,
      postalCode,
    ].where((part) => part.trim().isNotEmpty).join(', ');

    final prefix = label.trim().isEmpty
        ? recipientName
        : '$label • $recipientName';

    return parts.isEmpty ? prefix : '$prefix\n$parts';
  }

  factory CheckoutAddressOption.fromJson(Map<String, dynamic> json) {
    final idValue = json['id'];

    final int? parsedId = idValue is num
        ? idValue.toInt()
        : int.tryParse(idValue?.toString() ?? '');

    if (parsedId == null) {
      throw const FormatException('The address ID is invalid.');
    }

    final defaultValue = json['is_default'];

    final bool parsedDefault =
        defaultValue == true ||
        defaultValue == 1 ||
        defaultValue?.toString().toLowerCase() == 'true';

    return CheckoutAddressOption(
      id: parsedId,
      label: json['label']?.toString() ?? 'Address',
      recipientName: json['recipient_name']?.toString() ?? '',
      phoneNumber: json['phone_number']?.toString() ?? '',
      streetAddress: json['street_address']?.toString() ?? '',
      city: json['city']?.toString() ?? '',
      province: json['province']?.toString() ?? '',
      postalCode: json['postal_code']?.toString() ?? '',
      isDefault: parsedDefault,
    );
  }
}

// ============================================================
// CHECKOUT RESULT MODEL
// ============================================================

class DirectCheckoutResult {
  const DirectCheckoutResult({
    required this.orderId,
    required this.itemName,
    required this.totalAmount,
    required this.paymentMethod,
    this.qrCodeUrl,
    this.virtualAccountBank,
    this.virtualAccountNumber,
    this.virtualAccountBillKey,
    this.virtualAccountBillerCode,
    this.expiryTime,
  });

  final String orderId;
  final String itemName;
  final String totalAmount;
  final String paymentMethod;

  final String? qrCodeUrl;
  final String? virtualAccountBank;
  final String? virtualAccountNumber;
  final String? virtualAccountBillKey;
  final String? virtualAccountBillerCode;
  final DateTime? expiryTime;

  factory DirectCheckoutResult.fromJson(Map<String, dynamic> json) {
    DateTime? expiry;

    final expiryRaw = json['expiry_time']?.toString();

    if (expiryRaw != null && expiryRaw.isNotEmpty) {
      expiry = DateTime.tryParse(expiryRaw);
    }

    return DirectCheckoutResult(
      orderId: json['order_id']?.toString() ?? '',
      itemName: json['item_name']?.toString() ?? '',
      totalAmount: json['total_amount']?.toString() ?? '0',
      paymentMethod: json['payment_method']?.toString() ?? '',
      qrCodeUrl: json['qr_code_url']?.toString(),
      virtualAccountBank: json['virtual_account_bank']?.toString(),
      virtualAccountNumber: json['virtual_account_number']?.toString(),
      virtualAccountBillKey: json['virtual_account_bill_key']?.toString(),
      virtualAccountBillerCode: json['virtual_account_biller_code']?.toString(),
      expiryTime: expiry,
    );
  }
}

// ============================================================
// CHECKOUT EXCEPTION
// ============================================================

class DirectCheckoutException implements Exception {
  const DirectCheckoutException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

// ============================================================
// DIRECT CHECKOUT API
// ============================================================

class DirectCheckoutApi {
  DirectCheckoutApi({required String baseUrl, http.Client? client})
    : _baseUrl = baseUrl,
      _client = client ?? http.Client(),
      _ownsClient = client == null;

  final String _baseUrl;
  final http.Client _client;
  final bool _ownsClient;

  // ----------------------------------------------------------
  // API URL
  // ----------------------------------------------------------

  Uri _resolve(String path) {
    return Uri.parse(_baseUrl).resolve(path);
  }

  // ----------------------------------------------------------
  // REQUEST HEADERS
  // ----------------------------------------------------------

  Map<String, String> _headers(String authorization) {
    return {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': authorization,
    };
  }

  // ----------------------------------------------------------
  // FETCH SAVED ADDRESSES
  // ----------------------------------------------------------

  Future<List<CheckoutAddressOption>> fetchAddresses({
    required String authorization,
  }) async {
    // IMPORTANT:
    // Use the SAME endpoint as Account > Addresses.
    //
    // AccountApi.addressesPath:
    // /account/api/mobile/addresses/

    final uri = _resolve('/account/api/mobile/addresses/');

    final response = await _client
        .get(uri, headers: _headers(authorization))
        .timeout(const Duration(seconds: 15));

    final data = _decode(response);

    if (response.statusCode != 200) {
      throw DirectCheckoutException(
        _message(data, 'Could not load shipping addresses.'),
        statusCode: response.statusCode,
      );
    }

    // Support multiple response formats:
    //
    // 1. {"results": [...]}
    // 2. {"data": [...]}
    // 3. {"data": {"results": [...]}}
    // 4. Direct list: [...]

    dynamic results = data['results'] ?? data['data'];

    if (results is Map) {
      results = results['results'] ?? results['data'];
    }

    if (results is! List) {
      throw const DirectCheckoutException('The shipping address list is invalid.');
    }

    final addresses = <CheckoutAddressOption>[];

    for (final entry in results) {
      if (entry is! Map) continue;

      try {
        addresses.add(
          CheckoutAddressOption.fromJson(Map<String, dynamic>.from(entry)),
        );
      } on FormatException {
        // Skip invalid address entries.
        continue;
      }
    }

    return addresses;
  }

  // ----------------------------------------------------------
  // CHECKOUT ITEM
  // ----------------------------------------------------------

  Future<DirectCheckoutResult> checkoutItem({
    required int itemId,
    required String authorization,
    required String paymentMethod,
    int? addressId,
    String? bankCode,
    String? meetingLocation,
    DateTime? meetingTime,
  }) async {
    final body = <String, dynamic>{};

    // COD does not require a shipping address.
    if (paymentMethod == 'cod') {
      body['cod_meeting_location'] = meetingLocation ?? '';

      body['cod_meeting_time'] = meetingTime?.toUtc().toIso8601String() ?? '';
      body['cart_item_ids'] = [
        await _ensureCartItem(itemId, authorization),
      ];
    } else {
      // QRIS and Virtual Account require an address.
      if (addressId == null) {
        throw const DirectCheckoutException(
          'Please select a shipping address first.',
        );
      }

      body['address_id'] = addressId;

      if (paymentMethod == 'va') {
        if (bankCode == null || bankCode.isEmpty) {
          throw const DirectCheckoutException(
            'Please select a Virtual Account bank.',
          );
        }

        body['bank_code'] = bankCode;
      }

      body['payment_method'] = paymentMethod;
    }

    final uri = paymentMethod == 'cod'
        ? _resolve('/transactions/api/checkout/cod/')
        : _resolve('/transactions/api/buy/$itemId/');

    http.Response response;

    try {
      response = await _client
          .post(uri, headers: _headers(authorization), body: jsonEncode(body))
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const DirectCheckoutException(
        'Checkout timed out. Check your internet connection and try again.',
      );
    } on http.ClientException catch (error) {
      throw DirectCheckoutException(
        'Could not connect to the checkout server: ${error.message}',
      );
    }

    debugPrint(
      'CHECKOUT ${response.request?.method ?? 'POST'} '
      '${uri.toString()} -> ${response.statusCode}',
    );

    final data = _decode(response);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final fallback = switch (response.statusCode) {
        400 =>
          'Invalid checkout details. Check your address or payment method.',
        401 || 403 => 'Your session has expired. Please sign in again.',
        404 => 'The checkout endpoint could not be found.',
        405 => 'The server does not support this checkout method.',
        408 || 504 => 'The checkout server timed out. Please try again shortly.',
        500 ||
        502 ||
        503 => 'The checkout server is temporarily unavailable. Please try again shortly.',
        _ => 'Checkout failed (HTTP ${response.statusCode}).',
      };

      throw DirectCheckoutException(
        _message(data, fallback),
        statusCode: response.statusCode,
      );
    }

    final resultData = data.isEmpty
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(data);

    if (paymentMethod == 'cod') {
      resultData['payment_method'] =
          resultData['payment_method']?.toString() ?? 'cod';
    }

    return DirectCheckoutResult.fromJson(resultData);
  }

  Future<int> _ensureCartItem(int itemId, String authorization) async {
    final cartUri = _resolve('/transactions/api/cart/');

    Future<int?> findCartItemId() async {
      final response = await _client
          .get(cartUri, headers: _headers(authorization))
          .timeout(const Duration(seconds: 15));
      final data = _decode(response);
      if (response.statusCode != 200) {
        throw DirectCheckoutException(
          _message(data, 'Could not load your cart for checkout.'),
          statusCode: response.statusCode,
        );
      }

      final entries = data['results'];
      if (entries is List) {
        for (final entry in entries) {
          if (entry is! Map) continue;
          final item = entry['item'];
          if (item is! Map) continue;

          final entryItemId = int.tryParse(item['id']?.toString() ?? '');
          final cartItemId = int.tryParse(
            entry['cart_item_id']?.toString() ?? '',
          );
          if (entryItemId == itemId && cartItemId != null) {
            return cartItemId;
          }
        }
      }
      return null;
    }

    final existingCartItemId = await findCartItemId();
    if (existingCartItemId != null) return existingCartItemId;

    final addUri = _resolve('/transactions/api/cart/add/$itemId/');
    final addResponse = await _client
        .post(addUri, headers: _headers(authorization))
        .timeout(const Duration(seconds: 15));
    if (addResponse.statusCode < 200 || addResponse.statusCode >= 300) {
      throw DirectCheckoutException(
        _message(
          _decode(addResponse),
          'Could not prepare the item for checkout.',
        ),
        statusCode: addResponse.statusCode,
      );
    }

    final addedCartItemId = await findCartItemId();
    if (addedCartItemId != null) return addedCartItemId;

    throw const DirectCheckoutException(
      'The item was not found in your cart. Please try checkout again.',
    );
  }

  // ----------------------------------------------------------
  // JSON DECODER
  // ----------------------------------------------------------

  Map<String, dynamic> _decode(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));

      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }

      // Support API responses returning a direct JSON list.
      if (decoded is List) {
        return {'results': decoded};
      }
    } catch (_) {
      // Use fallback error message for non-JSON responses.
    }

    return <String, dynamic>{};
  }

  // ----------------------------------------------------------
  // ERROR MESSAGE
  // ----------------------------------------------------------

  String _message(Map<String, dynamic> data, String fallback) {
    final message = data['message'] ?? data['detail'] ?? data['error'];

    if (message is String && message.trim().isNotEmpty) {
      return message;
    }

    if (message is List) {
      return message.join('\n');
    }

    final errors = data['errors'] is Map
        ? Map<String, dynamic>.from(data['errors'] as Map)
        : data;
    final lines = <String>[];

    for (final entry in errors.entries) {
      final value = entry.value;
      if (value is String &&
          (entry.key == 'message' ||
              entry.key == 'detail' ||
              entry.key == 'error')) {
        continue;
      }

      final text = value is List
          ? value.join(' ')
          : value is Map
          ? value.values.join(' ')
          : value?.toString();

      if (text == null || text.trim().isEmpty) continue;
      lines.add(
        entry.key == '__all__' || entry.key == 'non_field_errors'
            ? text
            : '${_fieldLabel(entry.key)}: $text',
      );
    }

    if (lines.isNotEmpty) {
      return lines.join('\n');
    }

    return fallback;
  }

  String _fieldLabel(String key) {
    final words = key.replaceAll(RegExp(r'\d+$'), '').split('_');
    final label = words.where((word) => word.isNotEmpty).join(' ');

    if (label.isEmpty) return key;
    return '${label[0].toUpperCase()}${label.substring(1)}';
  }

  // ----------------------------------------------------------
  // CLOSE HTTP CLIENT
  // ----------------------------------------------------------

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}

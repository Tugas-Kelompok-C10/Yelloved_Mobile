import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:yelloved_mobile/core/api_config.dart';

class CatalogueApi {
  CatalogueApi({this._baseUrl = ApiConfig.baseUrl, http.Client? client})
    : _client = client ?? http.Client();

  final String _baseUrl;
  String get baseUrl => _baseUrl;
  final http.Client _client;
  final _verifiedOwners = <int, String>{};

  // Only a successful authenticated write proves ownership to this client.
  bool canManageItem(int id, String? authorization) =>
      authorization != null && _verifiedOwners[id] == authorization;

  Future<List<CatalogueItem>> fetchItems({
    required String query,
    required Map<String, String> filters,
  }) async {
    final params = {if (query.isNotEmpty) 'q': query, ...filters};
    final uri = _endpoint().replace(
      queryParameters: params.isEmpty ? null : params,
    );
    final data = _decodeResponse(await _get(uri), uri);
    if (data is! List) {
      throw const FormatException('Could not read the item list.');
    }
    return [for (final entry in data) CatalogueItem.fromJson(entry, uri)];
  }

  Future<CatalogueItemDetail> fetchItem(int id) async {
    final uri = _endpoint(id);
    final response = await _get(uri);
    if (response.statusCode == 404) {
      throw const CatalogueItemUnavailable();
    }
    return CatalogueItemDetail.fromJson(_decodeResponse(response, uri), uri);
  }

  Future<bool> itemFavorite(
    int id, {
    required String authorization,
    bool? favorite,
  }) async {
    final uri = _resolve('/api/items/$id/favorite/');
    final request = http.Request(favorite == null ? 'GET' : 'PUT', uri)
      ..headers['Accept'] = 'application/json'
      ..headers['Authorization'] = authorization;
    if (favorite != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode({'is_favorited': favorite});
    }
    final response = await _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 12));
    final data = _decodeResponse(response, uri);
    if (data case {'is_favorited': bool value}) return value;
    throw const FormatException('Invalid favorite response.');
  }

  Future<({bool created, int count, String message})> addItemToCart(
    int itemId, {
    required String authorization,
  }) async {
    final response = await _client
        .post(
          _resolve('/transactions/api/cart/add/$itemId/'),
          headers: {
            'Accept': 'application/json',
            'Authorization': authorization,
          },
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const CatalogueCartFailure(
        'Your session has expired. Sign in again to continue.',
      );
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data case {'message': String message}) {
      if (response.statusCode != 200) throw CatalogueCartFailure(message);
      if (data case {'created': bool created, 'cart_count': int count}
          when count >= 0) {
        return (created: created, count: count, message: message);
      }
    }
    throw const CatalogueCartFailure('Could not add the item to your cart.');
  }

  Future<int> createItem({
    required String authorization,
    required Map<String, String> fields,
    required List<CatalogueUpload> photos,
  }) async {
    final response = await _writeItem(
      'POST',
      _endpoint(),
      authorization,
      fields,
      photos,
    );
    if (response.statusCode != 201) {
      throw _writeError(
        response,
        fallback: 'Could not add the item. Please try again.',
      );
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data case {'id': int id}) {
      _verifiedOwners[id] = authorization;
      return id;
    }
    throw const FormatException('Could not read the new item ID.');
  }

  Future<CatalogueItemDetail> updateItem(
    int id, {
    required String authorization,
    required Map<String, String> fields,
    required List<CatalogueUpload> photos,
  }) async {
    final uri = _endpoint(id);
    final response = await _writeItem(
      'PATCH',
      uri,
      authorization,
      fields,
      photos,
    );
    if (response.statusCode != 200) {
      throw _managementError(
        id,
        authorization,
        response,
        'Could not save your changes. Please try again.',
      );
    }
    final detail = CatalogueItemDetail.fromJson(
      _decodeResponse(response, uri),
      uri,
    );
    _verifiedOwners[id] = authorization;
    return detail;
  }

  Future<void> deleteItem(int id, {required String authorization}) async {
    final response = await _client
        .delete(
          _endpoint(id),
          headers: {
            'Accept': 'application/json',
            'Authorization': authorization,
          },
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 204) {
      throw _managementError(
        id,
        authorization,
        response,
        'Could not delete the item. Please try again.',
      );
    }
    _verifiedOwners.remove(id);
  }

  Future<http.Response> _writeItem(
    String method,
    Uri uri,
    String authorization,
    Map<String, String> fields,
    List<CatalogueUpload> photos,
  ) {
    final request = http.MultipartRequest(method, uri)
      ..headers['Accept'] = 'application/json'
      ..headers['Authorization'] = authorization
      ..fields.addAll(fields)
      ..files.addAll(
        photos.map(
          (photo) => http.MultipartFile.fromBytes(
            'images',
            photo.bytes,
            filename: photo.name,
          ),
        ),
      );
    return _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 60));
  }

  CatalogueWriteException _managementError(
    int id,
    String authorization,
    http.Response response,
    String fallback,
  ) {
    if ((response.statusCode == 403 || response.statusCode == 404) &&
        canManageItem(id, authorization)) {
      _verifiedOwners.remove(id);
    }
    return _writeError(response, fallback: fallback);
  }

  CatalogueWriteException _writeError(
    http.Response response, {
    required String fallback,
  }) {
    final status = response.statusCode;
    final message = switch (status) {
      401 => 'Your session has expired. Sign in again to continue.',
      404 => 'The item could not be found.',
      405 => 'This server does not support that action yet.',
      413 => 'The photo exceeds the server upload limit.',
      400 || 403 || 409 => _writeResponseMessage(response) ?? fallback,
      _ => fallback,
    };
    return CatalogueWriteException(status, message);
  }

  String? _writeResponseMessage(http.Response response) {
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map) return null;
      final message = _validationMessages(data).join('\n');
      return message.isEmpty ? null : message;
    } on FormatException {
      return null;
    }
  }

  Iterable<String> _validationMessages(Object? errors) sync* {
    if (errors is String && errors.isNotEmpty) {
      yield errors;
    } else if (errors is List) {
      for (final error in errors) {
        yield* _validationMessages(error);
      }
    } else if (errors is Map) {
      for (final error in errors.values) {
        yield* _validationMessages(error);
      }
    }
  }

  Uri _endpoint([int? id]) =>
      _resolve(id == null ? '/api/items/' : '/api/items/$id/');

  Uri _resolve(String path) {
    final base = Uri.tryParse(_baseUrl);
    if (base == null || !_isHttpUrl(base)) {
      throw StateError('API_BASE_URL is not configured.');
    }
    return base.resolve(path);
  }

  Future<http.Response> _get(Uri uri) => _client
      .get(uri, headers: {'Accept': 'application/json'})
      .timeout(const Duration(seconds: 12));

  Object? _decodeResponse(http.Response response, Uri uri) {
    if (response.statusCode != 200) {
      throw http.ClientException('Catalogue HTTP ${response.statusCode}', uri);
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  void close() => _client.close();
}

typedef CatalogueUpload = ({String name, Uint8List bytes});

class CatalogueWriteException implements Exception {
  const CatalogueWriteException(this.statusCode, this.message);

  final int statusCode;
  final String message;
}

bool _isHttpUrl(Uri uri) =>
    (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty;

class CatalogueItem {
  const CatalogueItem({
    required this.id,
    required this.title,
    required this.price,
    required this.location,
    required this.photoUrl,
  });

  factory CatalogueItem.fromJson(Object? json, Uri endpoint) {
    if (json case {
      'id': int id,
      'title': String title,
      'price_display': String price,
      'location': String location,
      'image_url': String image,
    }) {
      final path = Uri.tryParse(image);
      final photo = path == null || image.isEmpty
          ? null
          : endpoint.resolveUri(path);
      return CatalogueItem(
        id: id,
        title: title,
        price: price,
        location: location,
        photoUrl: photo != null && _isHttpUrl(photo) ? photo : null,
      );
    }
    throw const FormatException('Could not read the item data.');
  }

  final int id;
  final String title;
  final String price;
  final String location;
  final Uri? photoUrl;
}

class CatalogueItemUnavailable implements Exception {
  const CatalogueItemUnavailable();
}

class CatalogueCartFailure implements Exception {
  const CatalogueCartFailure(this.message);

  final String message;
}

class CatalogueItemDetail {
  const CatalogueItemDetail({
    required this.item,
    required this.category,
    required this.condition,
    required this.listingType,
    required this.description,
    required this.status,
    this.sellerId,
    this.acceptsOffers = false,
  });

  factory CatalogueItemDetail.fromJson(Object? json, Uri endpoint) {
    if (json case {
      'category': String category,
      'condition': String condition,
      'listing_type': String listingType,
      'description': String description,
      'status': String status,
    }) {
      return CatalogueItemDetail(
        item: CatalogueItem.fromJson(json, endpoint),
        category: category,
        condition: condition,
        listingType: listingType,
        description: description,
        status: status,
        sellerId: json['seller_id'] is int ? json['seller_id'] as int : null,
        acceptsOffers: json['accepts_offers'] == true,
      );
    }
    throw const FormatException('Could not read the item details.');
  }

  final CatalogueItem item;
  final String category;
  final String condition;
  final String listingType;
  final String description;
  final String status;
  final int? sellerId;
  final bool acceptsOffers;
}

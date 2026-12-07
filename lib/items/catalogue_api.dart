import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:yelloved_mobile/core/api_config.dart';

class CatalogueApi {
  CatalogueApi({this._baseUrl = ApiConfig.baseUrl, http.Client? client})
    : _client = client ?? http.Client();

  final String _baseUrl;
  final http.Client _client;

  Future<List<CatalogueItem>> fetchItems({
    required String query,
    required Map<String, String> filters,
  }) async {
    final base = Uri.tryParse(_baseUrl);
    if (base == null || !_isHttpUrl(base)) {
      throw StateError('API_BASE_URL belum diatur.');
    }

    final params = {if (query.isNotEmpty) 'q': query, ...filters};
    final uri = base
        .resolve('/api/items/')
        .replace(queryParameters: params.isEmpty ? null : params);
    final response = await _client
        .get(uri, headers: {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw http.ClientException('Catalogue HTTP ${response.statusCode}', uri);
    }

    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! List) {
      throw const FormatException('Daftar barang belum dapat dibaca.');
    }
    return [for (final entry in data) CatalogueItem.fromJson(entry, uri)];
  }

  void close() => _client.close();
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
    throw const FormatException('Data barang belum dapat dibaca.');
  }

  final int id;
  final String title;
  final String price;
  final String location;
  final Uri? photoUrl;
}

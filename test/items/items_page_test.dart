import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/items/catalogue_api.dart';
import 'package:yelloved_mobile/items/items_page.dart';
import 'package:yelloved_mobile/theme/app_theme.dart';

const _baseUrl = 'http://localhost:8000';

Map<String, Object> _listing(int id, String title, {String photo = ''}) => {
  'id': id,
  'title': title,
  'price_display': 'Rp45.000',
  'location': 'Kukusan, Depok',
  'image_url': photo,
};

http.Response _response(List<Map<String, Object>> items) => http.Response.bytes(
  utf8.encode(jsonEncode(items)),
  200,
  headers: {'content-type': 'application/json'},
);

CatalogueApi _mockApi(MockClient client) {
  final api = CatalogueApi(baseUrl: _baseUrl, client: client);
  addTearDown(api.close);
  return api;
}

Widget _catalogue(CatalogueApi api) {
  final session = AppSession();
  addTearDown(session.dispose);
  return AppSessionScope(
    session: session,
    child: MaterialApp(
      theme: AppTheme.light,
      home: ItemsPage(api: api),
    ),
  );
}

void main() {
  test('reads the DRF list, encodes filters and resolves photo URLs', () async {
    final api = _mockApi(
      MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/items/');
        expect(request.url.queryParameters, {
          'q': 'Buku & catatan',
          'category': 'books',
          'condition': 'good',
          'listing_type': 'sale',
        });
        return _response([
          _listing(
            1,
            'Buku kuliah – bekas',
            photo: '/media/item_photos/buku.jpg',
          ),
          _listing(2, 'Lampu', photo: 'https://photos.example/image.webp'),
        ]);
      }),
    );

    final items = await api.fetchItems(
      query: 'Buku & catatan',
      filters: {
        'category': 'books',
        'condition': 'good',
        'listing_type': 'sale',
      },
    );
    expect(items.first.title, 'Buku kuliah – bekas');
    expect(
      items.first.photoUrl.toString(),
      '$_baseUrl/media/item_photos/buku.jpg',
    );
    expect(items.last.photoUrl.toString(), 'https://photos.example/image.webp');
  });

  testWidgets('shows an error without fake cards, and retries the request', (
    tester,
  ) async {
    var attempts = 0;
    final api = _mockApi(
      MockClient((request) async {
        expect(request.url.path, '/api/items/');
        attempts++;
        return attempts == 1
            ? http.Response('Service unavailable', 503)
            : _response([_listing(1, 'Buku dari API')]);
      }),
    );

    await tester.pumpWidget(_catalogue(api));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Account'), findsOneWidget);
    expect(find.text('Barang gagal dimuat.'), findsOneWidget);
    expect(find.byType(Card), findsNothing);

    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Buku dari API'), findsOneWidget);
    expect(find.text('Coba Lagi'), findsNothing);
  });

  testWidgets('sends debounced search, applies filters and resets them', (
    tester,
  ) async {
    final queries = <Map<String, String>>[];
    final api = _mockApi(
      MockClient((request) async {
        queries.add(request.url.queryParameters);
        return _response([]);
      }),
    );

    await tester.pumpWidget(_catalogue(api));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  buku  ');
    await tester.pump(const Duration(milliseconds: 200));
    expect(queries, [isEmpty]);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(queries.last, {'q': 'buku'});
    expect(find.text('Tidak ada barang ditemukan.'), findsOneWidget);

    await tester.tap(find.text('Kategori'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Buku & Keperluan Kuliah'));
    await tester.tap(find.text('Buku & Keperluan Kuliah'));
    await tester.pumpAndSettle();
    expect(queries.last, {'q': 'buku', 'category': 'books'});

    await tester.ensureVisible(find.byTooltip('Reset pencarian dan filter'));
    await tester.tap(find.byTooltip('Reset pencarian dan filter'));
    await tester.pumpAndSettle();
    expect(queries.last, isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
  });

  for (final (width, textScale) in [(320.0, 1.6), (390.0, 1.0)]) {
    testWidgets('keeps filters and cards readable at ${width.toInt()} px', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      const title = 'Buku dan catatan kuliah lengkap untuk mahasiswa';
      final api = _mockApi(
        MockClient((request) async {
          return _response([_listing(1, title), _listing(2, 'Lampu meja')]);
        }),
      );
      await tester.pumpWidget(_catalogue(api));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Tipe Listing'));
      expect(tester.getRect(find.text('Tipe Listing')).right, lessThan(width));

      await tester.dragUntilVisible(
        find.text(title),
        find.byType(CustomScrollView),
        const Offset(0, -230),
      );
      final card = find.ancestor(
        of: find.text(title),
        matching: find.byType(Card),
      );
      final photo = find.descendant(
        of: card,
        matching: find.byType(AspectRatio),
      );
      final price = find.descendant(of: card, matching: find.text('Rp45.000'));
      final location = find.descendant(
        of: card,
        matching: find.text('Kukusan, Depok'),
      );
      expect(tester.getRect(card).right, lessThan(width));
      expect(
        tester.getTopLeft(photo).dy,
        lessThan(tester.getTopLeft(find.text(title)).dy),
      );
      expect(
        tester.getTopLeft(find.text(title)).dy,
        lessThan(tester.getTopLeft(price).dy),
      );
      expect(
        tester.getTopLeft(price).dy,
        lessThan(tester.getTopLeft(location).dy),
      );
      expect(tester.takeException(), isNull);
    });
  }
}

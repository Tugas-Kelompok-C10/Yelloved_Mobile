import 'dart:async';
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

http.Response _response(Object data) => http.Response.bytes(
  utf8.encode(jsonEncode(data)),
  200,
  headers: {'content-type': 'application/json'},
);

Map<String, Object> _detail(int id, String title) => {
  ..._listing(id, title),
  'category': 'electronics',
  'condition': 'good',
  'listing_type': 'sale',
  'status': 'available',
  'price_display': 'Rp60.000',
  'location': 'Beji, Depok',
  'description': 'Lampu baca dengan kabel panjang.',
};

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

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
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
    expect(find.byTooltip('Cart'), findsOneWidget);
    expect(find.byTooltip('Chats'), findsOneWidget);
    expect(find.text('Unable to load items.'), findsOneWidget);
    expect(find.byType(Card), findsNothing);

    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('1 item found'), findsOneWidget);
    expect(find.text('Buku dari API'), findsOneWidget);
    expect(find.text('Try Again'), findsNothing);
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
    expect(find.text('Search items...'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  buku  ');
    await tester.pump(const Duration(milliseconds: 200));
    expect(queries, [isEmpty]);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(queries.last, {'q': 'buku'});
    expect(find.text('No items found.'), findsOneWidget);
    expect(find.byTooltip('Clear search'), findsOneWidget);

    await tester.tap(find.text('Category'));
    await tester.pumpAndSettle();
    expect(find.text('Any category'), findsOneWidget);
    await tester.ensureVisible(find.text('Books & Study'));
    await tester.tap(find.text('Books & Study'));
    await tester.pumpAndSettle();
    expect(queries.last, {'q': 'buku', 'category': 'books'});

    await tester.tap(find.text('Condition'));
    await tester.pumpAndSettle();
    expect(find.text('Any condition'), findsOneWidget);
    await tester.tap(find.text('Well used'));
    await tester.pumpAndSettle();
    expect(queries.last['condition'], 'fair');

    await tester.tap(find.text('Listing Type'));
    await tester.pumpAndSettle();
    expect(find.text('Any listing type'), findsOneWidget);
    expect(find.text('Free'), findsOneWidget);
    expect(find.text('Exchange'), findsOneWidget);
    await tester.tap(find.text('Sell'));
    await tester.pumpAndSettle();
    expect(find.text('Sell'), findsOneWidget);
    expect(queries.last, {
      'q': 'buku',
      'category': 'books',
      'condition': 'fair',
      'listing_type': 'sale',
    });

    await tester.ensureVisible(find.byTooltip('Reset search and filters'));
    await tester.tap(find.byTooltip('Reset search and filters'));
    await tester.pumpAndSettle();
    expect(queries.last, isEmpty);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
  });

  testWidgets(
    'opens the tapped item ID and keeps search and filters after back',
    (tester) async {
      _setViewport(tester, const Size(390, 844));
      final requests = <Uri>[];
      final api = _mockApi(
        MockClient((request) async {
          expect(request.method, 'GET');
          requests.add(request.url);
          if (request.url.path == '/api/items/') {
            return _response([
              _listing(5, 'Lampu meja'),
              _listing(17, 'Lampu kamar'),
            ]);
          }
          expect(request.url.toString(), '$_baseUrl/api/items/17/');
          return _response(_detail(17, 'Lampu kamar dari detail'));
        }),
      );

      await tester.pumpWidget(_catalogue(api));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'lampu');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Category'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Electronics'));
      await tester.pumpAndSettle();
      expect(requests.last.queryParameters, {
        'q': 'lampu',
        'category': 'electronics',
      });

      final selected = find.text('Lampu kamar');
      await tester.ensureVisible(selected);
      await tester.tap(selected);
      await tester.pumpAndSettle();

      expect(requests.last.path, '/api/items/17/');
      expect(find.text('Lampu kamar dari detail'), findsOneWidget);
      expect(find.text('Lampu meja'), findsNothing);
      expect(find.text('Rp60.000'), findsOneWidget);
      expect(find.text('Beji, Depok'), findsWidgets);
      expect(find.text('Electronics'), findsWidgets);
      expect(find.textContaining('SELL'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Good').hitTestable(), 180);
      expect(find.text('Good'), findsOneWidget);
      expect(find.text('Available'), findsOneWidget);
      expect(find.text('Lampu baca dengan kabel panjang.'), findsOneWidget);

      final requestCount = requests.length;
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'lampu',
      );
      expect(find.text('Electronics'), findsOneWidget);
      expect(selected, findsOneWidget);
      expect(requests, hasLength(requestCount));
    },
  );

  testWidgets('shows loading and handles a 404 after a card is opened', (
    tester,
  ) async {
    _setViewport(tester, const Size(390, 844));
    final pending = Completer<http.Response>();
    final api = _mockApi(
      MockClient((request) async {
        if (request.url.path == '/api/items/') {
          return _response([_listing(9, 'Lampu terjual')]);
        }
        expect(request.url.path, '/api/items/9/');
        return pending.future;
      }),
    );

    await tester.pumpWidget(_catalogue(api));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lampu terjual'));
    await tester.tap(find.text('Lampu terjual'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.bySemanticsLabel('Memuat detail barang'), findsOneWidget);

    pending.complete(http.Response('{"detail": "Not found."}', 404));
    await tester.pumpAndSettle();
    expect(find.text('Barang sudah tidak tersedia.'), findsOneWidget);
    expect(find.text('Coba Lagi'), findsNothing);
  });

  testWidgets('retries a failed detail request for the same item', (
    tester,
  ) async {
    _setViewport(tester, const Size(390, 844));
    var attempts = 0;
    final api = _mockApi(
      MockClient((request) async {
        if (request.url.path == '/api/items/') {
          return _response([_listing(11, 'Lampu kos')]);
        }
        expect(request.url.path, '/api/items/11/');
        attempts++;
        return attempts == 1
            ? http.Response('Service unavailable', 503)
            : _response(_detail(11, 'Lampu kos dari detail'));
      }),
    );

    await tester.pumpWidget(_catalogue(api));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lampu kos'));
    await tester.tap(find.text('Lampu kos'));
    await tester.pumpAndSettle();
    expect(find.text('Detail barang gagal dimuat.'), findsOneWidget);

    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Lampu kos dari detail'), findsOneWidget);
  });

  for (final (width, textScale) in [(320.0, 1.6), (390.0, 1.0)]) {
    testWidgets('keeps filters and cards readable at ${width.toInt()} px', (
      tester,
    ) async {
      _setViewport(tester, Size(width, 700));
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      const title = 'Buku dan catatan kuliah lengkap untuk mahasiswa';
      final api = _mockApi(
        MockClient((request) async {
          return _response([_listing(1, title), _listing(2, 'Lampu meja')]);
        }),
      );
      await tester.pumpWidget(_catalogue(api));
      await tester.pumpAndSettle();
      final category = find.text('Category');
      final listingType = find.text('Listing Type');
      final filters = find.ancestor(
        of: listingType,
        matching: find.byType(SingleChildScrollView),
      );
      await tester.ensureVisible(filters);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(category).dy, tester.getTopLeft(listingType).dy);
      await tester.dragUntilVisible(
        listingType.hitTestable(),
        filters,
        const Offset(-160, 0),
      );
      expect(tester.getRect(listingType).right, lessThan(width));
      expect(listingType.hitTestable(), findsOneWidget);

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
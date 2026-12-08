import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/items/catalogue_api.dart';
import 'package:yelloved_mobile/items/catalogue_listing_banner.dart';
import 'package:yelloved_mobile/items/item_create_page.dart';
import 'package:yelloved_mobile/items/items_page.dart';
import 'package:yelloved_mobile/theme/app_theme.dart';

CatalogueApi _api(MockClient client) {
  final api = CatalogueApi(baseUrl: 'http://localhost:8000', client: client);
  addTearDown(api.close);
  return api;
}

Future<void> _openBanner(WidgetTester tester) async {
  final button = find.descendant(
    of: find.byType(CatalogueListingBanner),
    matching: find.text('List your item'),
  );
  await tester.dragUntilVisible(
    button.hitTestable(),
    find.byType(CustomScrollView),
    const Offset(0, -180),
  );
  expect(find.text('Have items you no longer use?'), findsOneWidget);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

Future<void> _enter(WidgetTester tester, String label, String value) async {
  await tester.ensureVisible(_field(label));
  await tester.enterText(_field(label), value);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'POST sends the session authorization and repeated multipart images',
    () async {
      final api = _api(
        MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/api/items/');
          expect(request.headers['authorization'], 'Token session-key');
          expect(
            request.headers['content-type'],
            startsWith('multipart/form-data;'),
          );
          final body = utf8.decode(request.bodyBytes, allowMalformed: true);
          expect(body, contains('name="title"\r\n\r\nLampu baca'));
          expect(body, contains('name="listing_type"\r\n\r\nfree'));
          expect(body, isNot(contains('name="price"')));
          expect(body, contains('name="images"; filename="depan.png"'));
          expect(body, contains('name="images"; filename="belakang.webp"'));
          return http.Response('{"id":21}', 201);
        }),
      );

      await api.createItem(
        authorization: 'Token session-key',
        fields: {'title': 'Lampu baca', 'listing_type': 'free'},
        photos: [
          (name: 'depan.png', bytes: Uint8List.fromList([1])),
          (name: 'belakang.webp', bytes: Uint8List.fromList([2])),
        ],
      );
    },
  );

  testWidgets(
    'top button routes a guest to account and opens the form after sign-in',
    (tester) async {
      final session = AppSession();
      addTearDown(session.dispose);
      final api = _api(MockClient((_) async => http.Response('[]', 200)));
      await tester.pumpWidget(
        AppSessionScope(
          session: session,
          child: MaterialApp(
            theme: AppTheme.light,
            home: ItemsPage(api: api),
            routes: {
              '/account': (context) => Scaffold(
                body: FilledButton(
                  onPressed: () {
                    session.signIn(token: 'local-test', usesTokenAuth: true);
                    Navigator.pop(context);
                  },
                  child: const Text('Masuk akun'),
                ),
              ),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('List your item').first);
      await tester.pumpAndSettle();
      expect(find.text('Masuk akun'), findsOneWidget);
      expect(find.byType(ItemCreatePage), findsNothing);
      await tester.tap(find.text('Masuk akun'));
      await tester.pumpAndSettle();
      expect(find.byType(ItemCreatePage), findsOneWidget);
    },
  );

  testWidgets(
    'validates sale price, keeps a rejected draft, and refreshes after saving',
    (tester) async {
      final session = AppSession()
        ..signIn(token: 'local-test', usesTokenAuth: true);
      addTearDown(session.dispose);
      var posts = 0;
      var lists = 0;
      final api = _api(
        MockClient((request) async {
          expect(request.url.path, '/api/items/');
          if (request.method == 'GET') {
            lists++;
            return http.Response(
              posts < 2 ? '[]' : '[{"id":21,"title":"Lampu baca","location":"Kukusan","price_display":"Rp45.001","image_url":""}]',
              200,
            );
          }

          posts++;
          expect(request.headers['authorization'], 'Token local-test');
          final body = utf8.decode(request.bodyBytes);
          expect(body, contains('name="category"\r\n\r\nelectronics'));
          expect(body, contains('name="condition"\r\n\r\ngood'));
          expect(body, contains('name="price"\r\n\r\n45000.50'));
          return posts == 1
              ? http.Response(
                  '{"description":["Deskripsi perlu diperiksa."]}',
                  400,
                )
              : http.Response('{"id":21}', 201);
        }),
      );

      await tester.pumpWidget(
        AppSessionScope(
          session: session,
          child: MaterialApp(
            theme: AppTheme.light,
            home: ItemsPage(api: api),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _openBanner(tester);

      await _enter(tester, 'Nama barang', 'Lampu baca');
      await _enter(tester, 'Deskripsi', 'Lampu dengan kabel panjang.');
      await _tap(tester, find.text('Kategori'));
      await _tap(tester, find.text('Elektronik').last);
      await _tap(tester, find.text('Kondisi'));
      await _tap(tester, find.text('Baik').last);
      await _enter(tester, 'Lokasi', 'Kukusan');
      await _enter(tester, 'Harga (Rp)', '-5');
      await _tap(tester, find.text('Simpan barang'));
      expect(
        find.text('Masukkan harga 0 atau lebih, maksimal 2 angka desimal.'),
        findsOneWidget,
      );
      expect(posts, 0);

      await _enter(tester, 'Harga (Rp)', '45000,50');
      await _tap(tester, find.text('Simpan barang'));
      expect(find.text('Deskripsi perlu diperiksa.'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(_field('Nama barang')).controller!.text,
        'Lampu baca',
      );
      expect(
        tester.widget<TextFormField>(_field('Harga (Rp)')).controller!.text,
        '45000,50',
      );

      await _tap(tester, find.text('Simpan barang'));
      expect(find.byType(ItemCreatePage), findsNothing);
      expect(lists, 2);
      expect(posts, 2);
      expect(find.text('Lampu baca'), findsOneWidget);
    },
  );
}

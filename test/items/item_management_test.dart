import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/items/catalogue_api.dart';
import 'package:yelloved_mobile/items/item_detail_page.dart';
import 'package:yelloved_mobile/items/items_page.dart';
import 'package:yelloved_mobile/theme/app_theme.dart';

Future<void> _tapText(WidgetTester tester, String label) async {
  final widget = find.text(label);
  await tester.ensureVisible(widget);
  await tester.tap(widget);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'confirmed owner can edit and delete, another account has no controls',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = AppSession()..signIn(token: 'owner', usesTokenAuth: true);
      addTearDown(session.dispose);

      var title = 'Lampu lama';
      var deleted = false;
      var listRequests = 0;
      var updates = 0;
      var deletes = 0;
      Map<String, Object> item() => {
        'id': 37,
        'title': title,
        'description': 'Lampu meja dengan kabel asli.',
        'location': 'Depok',
        'category': 'electronics',
        'condition': 'good',
        'listing_type': 'sale',
        'price_display': 'Rp45.000',
        'image_url': '',
        'status': 'available',
      };
      final api = CatalogueApi(
        baseUrl: 'http://localhost:8000',
        client: MockClient((request) async {
          switch (request.method) {
            case 'GET':
              if (request.url.path == '/api/items/') {
                listRequests++;
                return http.Response(jsonEncode(deleted ? [] : [item()]), 200);
              }
              expect(request.url.path, '/api/items/37/');
              return http.Response(jsonEncode(item()), 200);
            case 'POST':
              expect(request.url.path, '/api/items/');
              expect(request.headers['authorization'], 'Token owner');
              return http.Response(jsonEncode(item()), 201);
            case 'PATCH':
              expect(request.url.path, '/api/items/37/');
              expect(request.headers['authorization'], 'Token owner');
              final body = utf8.decode(request.bodyBytes);
              expect(body, contains('name="title"\r\n\r\nLampu diperbarui'));
              expect(
                body,
                contains(
                  'name="description"\r\n\r\nLampu meja dengan kabel asli.',
                ),
              );
              expect(body, contains('name="status"\r\n\r\navailable'));
              expect(body, isNot(contains('name="price"')));
              expect(body, isNot(contains('name="images"')));
              updates++;
              if (updates == 1) {
                return http.Response(
                  '{"title":["Nama perlu diperiksa."]}',
                  400,
                );
              }
              title = 'Lampu diperbarui';
              return http.Response(jsonEncode(item()), 200);
            case 'DELETE':
              expect(request.url.path, '/api/items/37/');
              expect(request.headers['authorization'], 'Token owner');
              deletes++;
              if (deletes == 1) {
                return http.Response(
                  '{"detail":"Barang terkait transaksi."}',
                  409,
                );
              }
              deleted = true;
              return http.Response('', 204);
            default:
              fail('Unexpected request ${request.method}');
          }
        }),
      );
      addTearDown(api.close);
      expect(
        await api.createItem(
          authorization: 'Token owner',
          fields: {},
          photos: [],
        ),
        37,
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
      await _tapText(tester, 'Lampu lama');
      expect(find.byType(ItemDetailPage), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Hapus'), findsOneWidget);
      expect(find.byTooltip('Add to cart'), findsNothing);

      session.signIn(token: 'other', usesTokenAuth: true);
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Hapus'), findsNothing);
      session.signIn(token: 'owner', usesTokenAuth: true);
      await tester.pumpAndSettle();

      await _tapText(tester, 'Edit');
      final titleField = find.widgetWithText(TextFormField, 'Nama barang');
      final descriptionField = find.widgetWithText(TextFormField, 'Deskripsi');
      expect(
        tester.widget<TextFormField>(titleField).controller!.text,
        'Lampu lama',
      );
      expect(
        tester.widget<TextFormField>(descriptionField).controller!.text,
        'Lampu meja dengan kabel asli.',
      );
      expect(find.text('Harga saat ini Rp45.000'), findsOneWidget);
      await tester.enterText(titleField, 'Lampu diperbarui');
      await _tapText(tester, 'Simpan barang');
      expect(find.text('Nama perlu diperiksa.'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(titleField).controller!.text,
        'Lampu diperbarui',
      );

      await _tapText(tester, 'Simpan barang');
      expect(updates, 2);
      expect(listRequests, 2);
      expect(find.text('Lampu diperbarui'), findsOneWidget);

      await _tapText(tester, 'Hapus');
      expect(find.text('Hapus barang?'), findsOneWidget);
      expect(deletes, 0);
      await _tapText(tester, 'Batal');
      expect(deletes, 0);

      await _tapText(tester, 'Hapus');
      await _tapText(tester, 'Ya, hapus');
      expect(deletes, 1);
      expect(find.byType(ItemDetailPage), findsOneWidget);
      expect(find.text('Barang terkait transaksi.'), findsOneWidget);

      await _tapText(tester, 'Hapus');
      await _tapText(tester, 'Ya, hapus');
      expect(deletes, 2);
      expect(listRequests, 3);
      expect(find.byType(ItemDetailPage), findsNothing);
      expect(find.text('No items found.'), findsOneWidget);
      expect(api.canManageItem(37, 'Token owner'), isFalse);
    },
  );
}

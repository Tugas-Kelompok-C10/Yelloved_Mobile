import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/items/catalogue_api.dart';
import 'package:yelloved_mobile/items/item_detail_page.dart';
import 'package:yelloved_mobile/theme/app_theme.dart';

const _itemId = 24;

http.Response _detail({bool sale = false}) => http.Response(
  jsonEncode({
    'id': _itemId,
    'title': 'Jaket Bekas',
    'description': 'Jaket',
    'category': 'fashion',
    'condition': 'fair',
    'listing_type': sale ? 'sale' : 'swap',
    'price_display': sale ? 'Rp150.000' : 'Tukar',
    'location': 'Kutek',
    'image_url': '',
    'status': 'available',
    'seller_email': 'private@example.test',
  }),
  200,
);

Future<void> _openDetail(
  WidgetTester tester,
  AppSession session,
  MockClient client,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = CatalogueApi(baseUrl: 'http://localhost:8000', client: client);
  addTearDown(api.close);
  addTearDown(session.dispose);
  await tester.pumpWidget(
    AppSessionScope(
      session: session,
      child: MaterialApp(
        theme: AppTheme.light,
        home: ItemDetailPage(itemId: _itemId, api: api),
        routes: {
          '/account': (_) =>
              Scaffold(appBar: AppBar(title: const Text('Login route'))),
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'detail shows guest actions, seller sections, and private contacts stay hidden',
    (tester) async {
      final session = AppSession();
      await _openDetail(
        tester,
        session,
        MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/items/24/');
          return _detail();
        }),
      );

      expect(find.text('Exchange'), findsOneWidget);
      expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
      expect(find.text('Buy'), findsOneWidget);
      expect(find.byTooltip('Add to cart'), findsOneWidget);
      expect(find.text('Make an offer'), findsOneWidget);
      expect(find.text('Chat'), findsOneWidget);

      await tester.tap(find.byTooltip('Log in to save to favorites'));
      await tester.pumpAndSettle();
      expect(find.text('Login route'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Seller information and socials').hitTestable(),
        260,
      );
      await tester.pumpAndSettle();
      expect(find.text('Seller reviews'), findsOneWidget);
      expect(find.text('More from this seller'), findsOneWidget);
      await tester.tap(find.text('Seller information and socials'));
      await tester.pumpAndSettle();
      expect(find.text('Meet the seller'), findsOneWidget);
      expect(find.text('private@example.test'), findsNothing);

      session.signIn(token: 'catalogue-unit-test', usesTokenAuth: true);
      await tester.pumpAndSettle();
      expect(find.text('Buy'), findsNothing);
      expect(find.byTooltip('Add to cart'), findsNothing);
      expect(find.text('Add to cart'), findsNothing);
      expect(find.text('private@example.test'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('signed-in sale adds the selected item with the app token', (
    tester,
  ) async {
    final session = AppSession()
      ..signIn(token: 'cart-test', usesTokenAuth: true);
    var additions = 0;
    await _openDetail(
      tester,
      session,
      MockClient((request) async {
        if (request.method == 'GET') return _detail(sale: true);
        expect(request.method, 'POST');
        expect(request.url.path, '/transactions/api/cart/add/24/');
        expect(request.headers['authorization'], 'Token cart-test');
        additions++;
        return http.Response(
          '{"created": true, "message": "Item berhasil ditambahkan ke keranjang.", "cart_item_id": 7, "quantity": 1, "cart_count": 1}',
          200,
        );
      }),
    );

    expect(find.text('Rp150.000'), findsOneWidget);
    expect(find.text('Buy'), findsNothing);
    await tester.tap(find.text('Add to cart'));
    await tester.pumpAndSettle();
    expect(additions, 1);
    expect(
      find.text('Item berhasil ditambahkan ke keranjang.'),
      findsOneWidget,
    );
    expect(find.text('Add to cart'), findsNothing);
  });
}

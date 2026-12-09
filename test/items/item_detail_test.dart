import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/cart/cart_api.dart';
import 'package:yelloved_mobile/cart/cart_page.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/items/catalogue_api.dart';
import 'package:yelloved_mobile/items/item_detail_page.dart';
import 'package:yelloved_mobile/theme/app_theme.dart';

const _itemId = 24;

http.Response _detail({bool sale = false, bool offers = false}) =>
    http.Response(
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
        if (offers) ...{'seller_id': 42, 'accepts_offers': true},
        'seller_email': 'private@example.test',
      }),
      200,
    );

Future<void> _openDetail(
  WidgetTester tester,
  AppSession session,
  MockClient client, {
  CartApi? cartApi,
  double width = 390,
}) async {
  tester.view.physicalSize = Size(width, 844);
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
        home: ItemDetailPage(itemId: _itemId, api: api, cartApi: cartApi),
        routes: {
          CartPage.routeName: (_) => CartPage(api: cartApi),
          '/account': (_) =>
              Scaffold(appBar: AppBar(title: const Text('Login route'))),
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('favorite on Exchange loads and saves through the API', (
    tester,
  ) async {
    final session = AppSession()
      ..signIn(token: 'favorite-test', usesTokenAuth: true);
    final cartApi = CartApi(
      baseUrl: 'http://localhost:8000',
      client: MockClient((_) async => http.Response('{"results":[]}', 200)),
    );
    addTearDown(cartApi.close);
    final saved = <bool>[];
    await _openDetail(
      tester,
      session,
      MockClient((request) async {
        if (request.url.path == '/api/items/24/') return _detail();
        expect(request.url.path, '/api/items/24/favorite/');
        expect(request.headers['authorization'], 'Token favorite-test');
        if (request.method == 'GET') {
          return http.Response('{"is_favorited":true}', 200);
        }
        expect(request.method, 'PUT');
        final value = (jsonDecode(request.body) as Map)['is_favorited'] as bool;
        saved.add(value);
        return http.Response(jsonEncode({'is_favorited': value}), 200);
      }),
      cartApi: cartApi,
    );

    await tester.tap(find.byTooltip('Remove from favorites'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add to favorites'));
    await tester.pumpAndSettle();
    expect(saved, [false, true]);
    expect(find.byTooltip('Remove from favorites'), findsOneWidget);
    expect(find.byTooltip('Add to cart'), findsOneWidget);
  });

  testWidgets(
    'exchange detail shows seller sections without unsupported actions or contacts',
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
      expect(find.byIcon(Icons.favorite_border), findsOneWidget);
      expect(find.text('Buy'), findsOneWidget);
      expect(find.text('Make an offer'), findsOneWidget);
      expect(find.text('Chat'), findsOneWidget);
      session.signIn(token: 'catalogue-unit-test', usesTokenAuth: true);
      await tester.pumpAndSettle();
      final actions = {
        find.byTooltip('Add to cart'):
            'Only items for sale can be added to cart.',
        find.text('Chat'): 'Chat with this seller is not available yet.',
        find.text('Buy'): 'Checkout is only available for items for sale.',
      };
      for (final entry in actions.entries) {
        await tester.tap(entry.key);
        await tester.pumpAndSettle();
        expect(find.text(entry.value), findsOneWidget);
        tester
            .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
            .removeCurrentSnackBar();
        await tester.pumpAndSettle();
      }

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
      expect(find.text('Buy'), findsOneWidget);
      expect(find.byTooltip('Add to cart'), findsOneWidget);
      expect(find.text('Add to cart'), findsNothing);
      expect(find.text('private@example.test'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the guest cart action opens the account route for a sale', (
    tester,
  ) async {
    await _openDetail(
      tester,
      AppSession(),
      MockClient((request) async {
        expect(request.method, 'GET');
        return _detail(sale: true);
      }),
    );

    final login = find.byTooltip('Add to cart');
    expect(login, findsOneWidget);
    expect(
      tester.getBottomLeft(find.byType(ListView)).dy,
      lessThan(tester.getTopLeft(login).dy),
    );
    await tester.tap(login);
    await tester.pumpAndSettle();
    expect(find.text('Login route'), findsOneWidget);
  });

  testWidgets(
    'Free shows the same four actions and prompts guests to sign in',
    (tester) async {
      await _openDetail(
        tester,
        AppSession(),
        MockClient((_) async {
          final payload = jsonDecode(_detail().body) as Map<String, dynamic>;
          payload['listing_type'] = 'free';
          payload['price_display'] = 'Free';
          return http.Response(jsonEncode(payload), 200);
        }),
      );
      for (final action in [
        find.text('Buy'),
        find.byTooltip('Add to cart'),
        find.text('Make an offer'),
        find.text('Chat'),
      ]) {
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(find.text('Login route'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets('offer keeps its draft after rejection and confirms after save', (
    tester,
  ) async {
    final session = AppSession()
      ..signIn(token: 'buyer', usesTokenAuth: true)
      ..updateProfile({'id': 7});
    var posts = 0;
    await http.runWithClient(
      () async {
        await _openDetail(
          tester,
          session,
          MockClient((_) async => _detail(sale: true, offers: true)),
        );
        await tester.tap(find.text('Make an offer'));
        await tester.pumpAndSettle();
        final price = find.byType(TextFormField).first;
        final message = find.byType(TextFormField).last;
        await tester.enterText(price, '45000');
        await tester.enterText(message, 'Meet at the library?');
        await tester.tap(find.text('Send offer'));
        await tester.pumpAndSettle();
        expect(find.text('Try again later.'), findsOneWidget);
        expect(find.text('45000'), findsOneWidget);
        expect(find.text('Meet at the library?'), findsOneWidget);
        expect(find.text('Offer sent.'), findsNothing);
        await tester.tap(find.text('Send offer'));
        await tester.pumpAndSettle();
        expect(posts, 2);
        expect(find.text('Offer sent.'), findsOneWidget);

        session.updateProfile({'id': 42});
        await tester.pumpAndSettle();
        expect(find.text('Make an offer'), findsNothing);
        expect(find.byTooltip('Add to cart'), findsNothing);
        expect(find.byTooltip('Chat with seller'), findsNothing);
      },
      () => MockClient((request) async {
        if (request.url.path == '/transactions/api/cart/') {
          return http.Response('{"results":[]}', 200);
        }
        expect(request.method, 'POST');
        expect(request.url.path, '/item-matching/api/item/24/request/');
        expect(request.headers['authorization'], 'Token buyer');
        expect(jsonDecode(request.body), {
          'offer_price': '45000',
          'message': 'Meet at the library?',
        });
        if (++posts == 1) {
          return http.Response('{"detail":"Try again later."}', 400);
        }
        return http.Response('{"id":1,"item":24,"status":"pending"}', 201);
      }),
    );
  });

  for (final width in [360.0, 390.0]) {
    testWidgets('updates the cart badge and fits at ${width.toInt()} px', (
      tester,
    ) async {
      final session = AppSession()
        ..signIn(token: 'cart-test', usesTokenAuth: true);
      var additions = 0;
      final cartIds = {8};
      final cartApi = CartApi(
        baseUrl: 'http://localhost:8000',
        client: MockClient((request) async {
          expect(request.headers['authorization'], 'Token cart-test');
          if (request.method == 'DELETE') {
            expect(request.url.path, '/transactions/api/cart/7/');
            expect(cartIds.remove(7), isTrue);
            return http.Response('{}', 200);
          }
          expect(request.method, 'GET');
          expect(request.url.path, '/transactions/api/cart/');
          return http.Response(
            jsonEncode({
              'results': [
                for (final id in cartIds)
                  {
                    'cart_item_id': id,
                    'item': {
                      'id': id == 7 ? _itemId : 25,
                      'title': id == 7 ? 'Jaket Bekas' : 'Buku',
                      'category': 'fashion',
                      'condition': 'fair',
                      'listing_type': 'sale',
                      'price': '150000.00',
                      'price_display': 'Rp150.000',
                      'currency': 'IDR',
                      'location': 'Kutek',
                      'image_url': '',
                      'status': 'available',
                    },
                  },
              ],
            }),
            200,
          );
        }),
      );
      addTearDown(cartApi.close);
      await _openDetail(
        tester,
        session,
        MockClient((request) async {
          if (request.method == 'GET') return _detail(sale: true);
          expect(request.method, 'POST');
          expect(request.url.path, '/transactions/api/cart/add/24/');
          expect(request.headers['authorization'], 'Token cart-test');
          additions++;
          if (additions == 1) {
            return http.Response('{"message":"Please try again."}', 400);
          }
          final created = cartIds.add(7);
          return http.Response(
            jsonEncode({
              'created': created,
              'message': created ? 'Added to cart.' : 'Already in cart.',
              'cart_count': cartIds.length,
            }),
            200,
          );
        }),
        width: width,
        cartApi: cartApi,
      );
      final add = find.byTooltip('Add to cart');
      final openCart = find.byTooltip('My Cart');
      Badge badge() => tester.widget<Badge>(find.byType(Badge));
      String? count() => (badge().label as Text).data;

      expect(count(), '1');
      final offer = find.text('Make an offer');
      final buy = find.text('Buy');
      expect(tester.getRect(buy).right, lessThan(tester.getRect(add).left));
      expect(
        tester.getRect(add).bottom,
        lessThan(tester.getRect(offer).center.dy),
      );
      expect(tester.getRect(buy).right, lessThan(width));
      expect(tester.getRect(openCart).right, lessThan(width));
      expect(tester.getSize(find.byType(ListView)).height, greaterThan(550));
      expect(
        tester.getBottomLeft(find.byType(ListView)).dy,
        lessThanOrEqualTo(tester.getTopLeft(add).dy),
      );

      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text('Please try again.'), findsOneWidget);
      expect(count(), '1');
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text('Added to cart.'), findsOneWidget);
      expect(count(), '2');
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text('Already in cart.'), findsOneWidget);
      expect(count(), '2');

      await tester.tap(openCart);
      await tester.pumpAndSettle();
      expect(find.byType(CartPage), findsOneWidget);
      await tester.tap(find.byTooltip('Remove Jaket Bekas'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(count(), '1');
      expect(tester.takeException(), isNull);
    });
  }
}

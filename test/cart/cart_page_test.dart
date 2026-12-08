import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/cart/cart_api.dart';
import 'package:yelloved_mobile/cart/cart_page.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/theme/app_theme.dart';

const _cartPath = '/transactions/api/cart/';

Map<String, Object?> _entry(
  int id,
  String title, {
  String? price = '100000.00',
}) => {
  'cart_item_id': id,
  'quantity': 1,
  'item': {
    'id': id + 100,
    'title': title,
    'category': 'fashion',
    'condition': 'good',
    'price': price,
    'currency': 'IDR',
    'price_display': price == null
        ? 'Gratis'
        : 'Rp${price.split('.').first.replaceRange(3, 3, '.')}',
    'listing_type': price == null ? 'free' : 'sale',
    'status': 'available',
    'location': 'Kukusan, Depok',
    'image_url': '',
  },
};

http.Response _json(Object data, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(data)),
  status,
  headers: {'content-type': 'application/json'},
);

Future<void> _showCart(WidgetTester tester, CartApi api) async {
  final session = AppSession()
    ..signIn(token: 'cart-token', usesTokenAuth: true);
  addTearDown(session.dispose);
  addTearDown(api.close);
  await tester.pumpWidget(
    AppSessionScope(
      session: session,
      child: MaterialApp(
        theme: AppTheme.light,
        home: CartPage(api: api),
      ),
    ),
  );
}

void _setWidth(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

FilledButton _checkoutButton(WidgetTester tester, int count) =>
    tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Checkout ($count)'),
    );

void main() {
  test('Direct COD sends a listing ID without cart entry IDs', () async {
    final api = CartApi(
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        expect(request.url.path, '/transactions/api/checkout/cod/');
        final data = jsonDecode(request.body) as Map<String, dynamic>;
        expect(data['item_id'], 42);
        expect(data.containsKey('cart_item_ids'), isFalse);
        return http.Response('{"order_id":"COD-ORDER"}', 201);
      }),
    );
    addTearDown(api.close);
    expect(
      await api.checkoutCod(
        authorization: 'Token test',
        itemId: 42,
        meetingLocation: 'Campus',
        meetingTime: DateTime.utc(2027, 1, 1),
      ),
      'COD-ORDER',
    );
  });

  for (final width in [360.0, 390.0]) {
    testWidgets('cart selection, totals and removal fit ${width.toInt()} px', (
      tester,
    ) async {
      _setWidth(tester, width);
      final removed = <String>[];
      final api = CartApi(
        baseUrl: 'https://example.test',
        client: MockClient((request) async {
          expect(request.headers['authorization'], 'Token cart-token');
          if (request.method == 'DELETE') {
            removed.add(request.url.path);
            return _json({'message': 'Item berhasil dihapus dari keranjang.'});
          }
          expect(request.url.path, _cartPath);
          return _json({
            'cart_count': 3,
            'results': [
              _entry(7, 'Kaos Layer Kuning dengan nama yang panjang'),
              _entry(9, 'Kemeja Polos Putih', price: '165000.50'),
              _entry(11, 'Rice Cooker Mini', price: null),
            ],
          });
        }),
      );
      await _showCart(tester, api);
      await tester.pumpAndSettle();
      expect(find.text('My Cart'), findsOneWidget);
      expect(find.text('Fashion · Good'), findsWidgets);
      expect(
        tester.getRect(find.byTooltip('Remove Kemeja Polos Putih')).right,
        lessThan(width),
      );
      expect(_checkoutButton(tester, 0).onPressed, isNull);
      expect(find.text('Rp0'), findsOneWidget);

      await tester.tap(find.byType(Checkbox).at(1));
      await tester.tap(find.byType(Checkbox).at(2));
      await tester.pumpAndSettle();
      expect(find.text('Rp265.000,50'), findsOneWidget);
      expect(_checkoutButton(tester, 2).onPressed, isNotNull);

      await tester.tap(find.text('Select all (3)'));
      await tester.pumpAndSettle();
      expect(find.text('Rp265.000,50'), findsOneWidget);
      expect(find.text('Free'), findsOneWidget);
      expect(_checkoutButton(tester, 3).onPressed, isNull);
      final remove = find.byTooltip('Remove Rice Cooker Mini');
      await tester.ensureVisible(remove);
      await tester.pumpAndSettle();
      expect(find.text('Checkout (3)').hitTestable(), findsOneWidget);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(removed, ['${_cartPath}11/']);
      expect(_checkoutButton(tester, 2).onPressed, isNotNull);
      final removeSelected = find.text('Remove selected');
      await tester.ensureVisible(removeSelected);
      await tester.pumpAndSettle();
      await tester.tap(removeSelected);
      await tester.pumpAndSettle();
      expect(removed, ['${_cartPath}11/', '${_cartPath}7/', '${_cartPath}9/']);
      expect(find.text('Your cart is empty.'), findsOneWidget);
      expect(_checkoutButton(tester, 0).onPressed, isNull);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('cart shows loading and can retry a failed request', (
    tester,
  ) async {
    final first = Completer<http.Response>();
    var loadCount = 0;
    final api = CartApi(
      baseUrl: 'https://example.test',
      client: MockClient((_) async {
        if (loadCount++ == 0) return first.future;
        return _json({'cart_count': 0, 'results': []});
      }),
    );
    await _showCart(tester, api);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    first.complete(http.Response('', 503));
    await tester.pumpAndSettle();
    expect(find.text('Could not load your cart.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Your cart is empty.'), findsOneWidget);
  });

  testWidgets('COD submits only the chosen cart entries after confirmation', (
    tester,
  ) async {
    _setWidth(tester, 390);
    Map<String, dynamic>? checkout;
    final api = CartApi(
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        expect(request.headers['authorization'], 'Token cart-token');
        if (request.method == 'POST') {
          expect(request.url.path, '/transactions/api/checkout/cod/');
          checkout = jsonDecode(request.body) as Map<String, dynamic>;
          return _json({'order_id': 'COD-123'}, 201);
        }
        return _json({
          'cart_count': 2,
          'results': [_entry(7, 'Buku'), _entry(9, 'Pena')],
        });
      }),
    );
    await _showCart(tester, api);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Checkout (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm checkout'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a meeting location.'), findsOneWidget);
    expect(checkout, isNull);
    await tester.enterText(find.byType(TextFormField), 'Campus library');
    await tester.tap(find.text('Choose date and time'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Switch to input'));
    await tester.pumpAndSettle();
    final date = DateUtils.addDaysToDate(DateTime.now(), 1);
    final localizations = MaterialLocalizations.of(
      tester.element(find.byType(DatePickerDialog)),
    );
    await tester.enterText(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.byType(TextFormField),
      ),
      localizations.formatCompactDate(date),
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm checkout'));
    await tester.pumpAndSettle();
    expect(checkout?['cart_item_ids'], [7]);
    expect(checkout?['cod_meeting_location'], 'Campus library');
    expect(
      DateTime.parse(checkout!['cod_meeting_time'] as String).isUtc,
      isTrue,
    );
    expect(find.text('Order placed: COD-123'), findsOneWidget);
    expect(find.text('Buku'), findsNothing);
    expect(find.text('Pena'), findsOneWidget);
  });
}

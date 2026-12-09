import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/item_matching/matching_api.dart';
import 'package:yelloved_mobile/item_matching/offer_my_item_sheet.dart';

const wantedId = '10761a89-7d9e-4e49-8506-c1e741add417';

http.Response jsonResponse(Object data, [int code = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(data)),
    code,
    headers: {'content-type': 'application/json'},
  );
}

Map<String, dynamic> itemJson(int id, String title, String status) => {
  'id': id,
  'title': title,
  'price_display': 'Rp50.000',
  'location': 'Depok',
  'image_url': '',
  'status': status,
};

const offerJson = {
  'id': 1,
  'wanted_post': wantedId,
  'wanted_title': 'Need a desk lamp',
  'item': 5,
  'title': 'Desk Lamp',
  'image_url': '',
  'offered_price': null,
  'price_display': 'Free',
  'offerer': 2,
  'offerer_username': 'farhan',
  'message': '',
  'status': 'pending',
  'contact': null,
  'created_at': '2026-12-09T10:00:00+07:00',
  'updated_at': '2026-12-09T10:00:00+07:00',
};

Future<void> pumpSheet(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) handler, {
  ValueChanged<bool>? onResult,
}) async {
  final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
  addTearDown(session.dispose);
  final api = MatchingApi(
    session: session,
    baseUrl: 'https://example.com',
    client: MockClient(handler),
  );
  await tester.pumpWidget(
    AppSessionScope(
      session: session,
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  final sent = await showOfferMyItemSheet(
                    context,
                    wantedId: wantedId,
                    wantedTitle: 'Need a desk lamp',
                    api: api,
                  );
                  onResult?.call(sent);
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  test('fetchMyAvailableItems reads posted items and keeps available ones', () async {
    final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
    final api = MatchingApi(
      session: session,
      baseUrl: 'https://example.com',
      client: MockClient((request) async {
        expect(request.url.path, '/account/api/mobile/profile/items/');
        expect(request.headers['Authorization'], 'Token abc');
        return jsonResponse({
          'results': [
            itemJson(5, 'Desk Lamp', 'available'),
            itemJson(6, 'Old Phone', 'sold'),
          ],
        });
      }),
    );
    final items = await api.fetchMyAvailableItems();
    expect(items.map((item) => item.title), ['Desk Lamp']);
    session.dispose();
  });

  testWidgets('Lists only available items and sends the chosen one', (
    tester,
  ) async {
    final bodies = <Object?>[];
    bool? result;
    await pumpSheet(tester, (request) async {
      if (request.method == 'GET') {
        return jsonResponse({
          'results': [
            itemJson(5, 'Desk Lamp', 'available'),
            itemJson(6, 'Old Phone', 'sold'),
          ],
        });
      }
      expect(
        request.url.path,
        '/item-matching/api/wanted/$wantedId/offer-item/',
      );
      bodies.add(jsonDecode(request.body));
      return jsonResponse(offerJson, 201);
    }, onResult: (sent) => result = sent);

    expect(find.text('Offer one of my items'), findsOneWidget);
    expect(find.text('Desk Lamp'), findsOneWidget);
    expect(find.text('Old Phone'), findsNothing);

    // Nothing selected yet.
    final send = find.widgetWithText(FilledButton, 'Send offer');
    expect(tester.widget<FilledButton>(send).onPressed, isNull);

    await tester.tap(find.text('Desk Lamp'));
    await tester.enterText(find.byType(TextField), ' Still bright ');
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();

    expect(bodies, [
      {'item': 5, 'message': 'Still bright'},
    ]);
    expect(result, isTrue);
    expect(find.text('Offer one of my items'), findsNothing);
  });

  testWidgets('Empty list explains the photo offer alternative', (
    tester,
  ) async {
    await pumpSheet(
      tester,
      (_) async => jsonResponse({
        'results': [itemJson(6, 'Old Phone', 'sold')],
      }),
    );
    expect(find.textContaining('You have no available items yet.'), findsOneWidget);
    expect(find.text('Send offer'), findsNothing);
  });

  testWidgets('Server error stays in the sheet', (tester) async {
    bool? result;
    await pumpSheet(tester, (request) async {
      if (request.method == 'GET') {
        return jsonResponse({
          'results': [itemJson(5, 'Desk Lamp', 'available')],
        });
      }
      return jsonResponse({
        'non_field_errors': ['You already offered this item.'],
      }, 400);
    }, onResult: (sent) => result = sent);

    await tester.tap(find.text('Desk Lamp'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Send offer'));
    await tester.pumpAndSettle();

    expect(find.text('You already offered this item.'), findsOneWidget);
    expect(find.text('Offer one of my items'), findsOneWidget);
    expect(result, isNull);
  });
}

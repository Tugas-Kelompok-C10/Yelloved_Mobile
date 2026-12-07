import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/item_matching/item_matching.dart';
import 'package:yelloved_mobile/item_matching/matching_api.dart';

http.Response jsonResponse(Object data, [int code = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(data)),
    code,
    headers: {'content-type': 'application/json'},
  );
}

Map<String, dynamic> requestJson() => {
  'id': 7,
  'item': 3,
  'item_title': 'Casio calculator',
  'owner_username': 'adyra',
  'requester': 2,
  'requester_username': 'farhan',
  'offered_item': null,
  'offer_price': '45000.00',
  'message': '',
  'status': 'pending',
  'contact': null,
  'created_at': '2026-12-01T10:00:00+07:00',
  'updated_at': '2026-12-01T10:00:00+07:00',
};

Map<String, dynamic> offerJson() => {
  'id': 9,
  'wanted_post': '10761a89-7d9e-4e49-8506-c1e741add417',
  'wanted_title': 'Calculus book',
  'item': 5,
  'title': 'Purcell Calculus',
  'image_url': '',
  'offered_price': null,
  'price_display': 'Rp60.000',
  'offerer': 4,
  'offerer_username': 'cindy',
  'message': '',
  'status': 'accepted',
  'contact': null,
  'created_at': '2026-12-02T10:00:00+07:00',
  'updated_at': '2026-12-02T10:00:00+07:00',
};

Future<void> pumpPage(
  WidgetTester tester, {
  required AppSession session,
  required MatchingApi api,
}) async {
  await tester.pumpWidget(
    AppSessionScope(
      session: session,
      child: MaterialApp(
        routes: {'/account': (_) => const Scaffold(body: Text('Account'))},
        home: MatchingPage(api: api),
      ),
    ),
  );
}

void main() {
  test('formatRupiah adds thousand separators', () {
    expect(formatRupiah('45000.00'), 'Rp45.000');
    expect(formatRupiah('1234567'), 'Rp1.234.567');
    expect(formatRupiah('500'), 'Rp500');
    expect(formatRupiah(null), isNull);
  });

  testWidgets('Logged out: shows login prompt and sends no request', (
    tester,
  ) async {
    var calls = 0;
    final session = AppSession();
    final api = MatchingApi(
      session: session,
      baseUrl: 'https://example.com',
      client: MockClient((_) async {
        calls++;
        return jsonResponse({});
      }),
    );
    addTearDown(session.dispose);

    await pumpPage(tester, session: session, api: api);
    await tester.pumpAndSettle();

    expect(find.text('Login to see your requests and offers.'), findsOneWidget);
    expect(calls, 0);

    await tester.tap(find.widgetWithText(FilledButton, 'Login'));
    await tester.pumpAndSettle();
    expect(find.text('Account'), findsOneWidget);
  });

  testWidgets('Logged in: loads each tab and shows cards', (tester) async {
    final tabs = <String>[];
    final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
    final api = MatchingApi(
      session: session,
      baseUrl: 'https://example.com',
      client: MockClient((request) async {
        final tab = request.url.queryParameters['tab']!;
        tabs.add(tab);
        return switch (tab) {
          'incoming' => jsonResponse({
            'tab': tab,
            'results': [requestJson()],
          }),
          'offers_received' => jsonResponse({
            'tab': tab,
            'results': [offerJson()],
          }),
          _ => jsonResponse({'tab': tab, 'results': []}),
        };
      }),
    );
    addTearDown(session.dispose);

    await pumpPage(tester, session: session, api: api);
    await tester.pumpAndSettle();

    expect(find.text('Casio calculator'), findsOneWidget);
    expect(find.text('From @farhan'), findsOneWidget);
    expect(find.text('Offer: Rp45.000'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);

    await tester.tap(find.text('Sent Requests'));
    await tester.pumpAndSettle();
    expect(
      find.text('Requests you send to item owners will appear here.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Incoming Offers'));
    await tester.pumpAndSettle();
    expect(find.text('Purcell Calculus'), findsOneWidget);
    expect(find.text('For: Calculus book'), findsOneWidget);
    expect(find.text('Accepted'), findsOneWidget);

    expect(tabs, containsAll(['incoming', 'sent', 'offers_received']));
  });

  testWidgets('Server error shows retry', (tester) async {
    var fail = true;
    final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
    final api = MatchingApi(
      session: session,
      baseUrl: 'https://example.com',
      client: MockClient((request) async {
        if (fail) return jsonResponse({'detail': 'Server is down.'}, 500);
        return jsonResponse({
          'tab': request.url.queryParameters['tab'],
          'results': [requestJson()],
        });
      }),
    );
    addTearDown(session.dispose);

    await pumpPage(tester, session: session, api: api);
    await tester.pumpAndSettle();
    expect(find.text('Server is down.'), findsOneWidget);

    fail = false;
    await tester.tap(find.widgetWithText(OutlinedButton, 'Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Casio calculator'), findsOneWidget);
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/item_matching/activity_nav_button.dart';
import 'package:yelloved_mobile/item_matching/matching_api.dart';

http.Response jsonResponse(Object data) => http.Response.bytes(
  utf8.encode(jsonEncode(data)),
  200,
  headers: {'content-type': 'application/json'},
);

Map<String, dynamic> requestRow(int id, String status) => {
  'id': id,
  'item': 3,
  'item_title': 'Calculator',
  'owner_username': 'farhan',
  'requester': 2,
  'requester_username': 'cindy',
  'offered_item': null,
  'offer_price': null,
  'message': '',
  'status': status,
  'contact': null,
  'created_at': null,
  'updated_at': null,
};

Map<String, dynamic> offerRow(int id, String status) => {
  'id': id,
  'wanted_post': '10761a89-7d9e-4e49-8506-c1e741add417',
  'wanted_title': 'Mouse',
  'item': 5,
  'title': 'Logitech Mouse',
  'image_url': '',
  'offered_price': null,
  'price_display': 'Rp75.000',
  'offerer': 4,
  'offerer_username': 'adyra',
  'message': '',
  'status': status,
  'contact': null,
  'created_at': null,
  'updated_at': null,
};

Future<void> pumpNav(
  WidgetTester tester, {
  required AppSession session,
  Map<String, List<Map<String, dynamic>>> rows = const {},
}) async {
  final api = MatchingApi(
    session: session,
    baseUrl: 'https://example.com',
    timeout: null,
    client: MockClient((request) async {
      final tab = request.url.queryParameters['tab']!;
      return jsonResponse({'tab': tab, 'results': rows[tab] ?? []});
    }),
  );
  await tester.pumpWidget(
    AppSessionScope(
      session: session,
      child: MaterialApp(
        routes: {'/account': (_) => const Scaffold(body: Text('Account'))},
        home: Scaffold(
          appBar: AppBar(actions: [ActivityNavButton(api: api)]),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Badge counts pending incoming requests and offers', (
    tester,
  ) async {
    final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
    addTearDown(session.dispose);
    await pumpNav(
      tester,
      session: session,
      rows: {
        'incoming': [requestRow(1, 'pending'), requestRow(2, 'accepted')],
        'sent': [requestRow(3, 'pending')],
        'offers_received': [offerRow(4, 'pending')],
        'offers_sent': [],
      },
    );

    expect(find.text('2'), findsOneWidget);
    expect(
      find.byTooltip('Item Matching & Exchange, 2 need your action'),
      findsOneWidget,
    );

    await tester.tap(find.byType(ActivityNavButton));
    await tester.pumpAndSettle();

    expect(find.text('Activity'), findsOneWidget);
    expect(
      find.text(
        '2 need your action · 1 awaiting a response',
        findRichText: true,
      ),
      findsOneWidget,
    );
    expect(find.text('Incoming Requests'), findsOneWidget);
    expect(find.text('People asking for your items'), findsOneWidget);
    expect(find.text('1 action needed'), findsNWidgets(2));
    expect(find.text('1 pending'), findsOneWidget);
    expect(find.text('2 total'), findsOneWidget);
    expect(find.text('0 total'), findsOneWidget);
    expect(find.text('Open Item Matching & Exchange'), findsOneWidget);
  });

  testWidgets('No rows shows the empty state and no badge', (tester) async {
    final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
    addTearDown(session.dispose);
    await pumpNav(tester, session: session);

    expect(find.byTooltip('Item Matching & Exchange'), findsOneWidget);
    await tester.tap(find.byType(ActivityNavButton));
    await tester.pumpAndSettle();

    expect(find.text('No activity yet'), findsOneWidget);
  });

  testWidgets('Logged out opens the login page', (tester) async {
    final session = AppSession();
    addTearDown(session.dispose);
    await pumpNav(tester, session: session);

    await tester.tap(find.byType(ActivityNavButton));
    await tester.pumpAndSettle();
    expect(find.text('Account'), findsOneWidget);
  });
}

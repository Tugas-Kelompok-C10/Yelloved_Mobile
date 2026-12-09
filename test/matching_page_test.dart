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
  // A tall phone-like screen so every card and button is on screen.
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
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
    expect(find.text('Activity'), findsOneWidget);
    expect(find.text('Requested by farhan', findRichText: true), findsOneWidget);
    expect(find.text('RQ-0007'), findsOneWidget);
    expect(find.text('Rp45.000'), findsOneWidget);
    expect(find.text('Status: Pending'), findsOneWidget);
    expect(find.text('1 total · 1 pending'), findsOneWidget);

    await tester.tap(find.text('Sent Requests'));
    await tester.pumpAndSettle();
    expect(
      find.text('Requests you send to item owners will appear here.'),
      findsOneWidget,
    );
    expect(find.text('Nothing here yet.'), findsOneWidget);
    expect(find.text('0 total'), findsOneWidget);

    await tester.tap(find.text('Incoming Offers'));
    await tester.pumpAndSettle();
    expect(find.text('Purcell Calculus'), findsOneWidget);
    expect(find.text('For wanted post: Calculus book'), findsOneWidget);
    expect(find.text('Offered by cindy', findRichText: true), findsOneWidget);
    expect(find.text('Status: Accepted'), findsOneWidget);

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

  group('Actions', () {
    late List<String> posts;
    late Map<String, dynamic> row;
    late int actionStatus;

    MatchingApi buildApi(AppSession session) {
      return MatchingApi(
        session: session,
        baseUrl: 'https://example.com',
        client: MockClient((request) async {
          if (request.method == 'POST') {
            posts.add(request.url.path);
            if (actionStatus != 200) {
              row = {...row, 'status': 'rejected'};
              return jsonResponse({
                'detail': 'This request has already been processed.',
              }, actionStatus);
            }
            row = {
              ...row,
              'status': 'accepted',
              'contact': {'phone': '081299990000', 'wa_url': 'https://wa.me/x'},
            };
            return jsonResponse(row);
          }
          final tab = request.url.queryParameters['tab'];
          return jsonResponse({
            'tab': tab,
            'results': tab == 'incoming' ? [row] : [],
          });
        }),
      );
    }

    setUp(() {
      posts = [];
      row = requestJson();
      actionStatus = 200;
    });

    Finder dialogButton(String label) => find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(label),
    );

    testWidgets('Pending incoming request shows Accept and Reject', (
      tester,
    ) async {
      final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
      addTearDown(session.dispose);
      await pumpPage(tester, session: session, api: buildApi(session));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'Accept'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Reject'), findsOneWidget);
      expect(find.text('Waiting for your decision.'), findsOneWidget);
    });

    testWidgets('Back in the dialog sends nothing', (tester) async {
      final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
      addTearDown(session.dispose);
      await pumpPage(tester, session: session, api: buildApi(session));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Accept'));
      await tester.pumpAndSettle();
      expect(find.text('Accept this request?'), findsOneWidget);
      await tester.tap(dialogButton('Back'));
      await tester.pumpAndSettle();

      expect(posts, isEmpty);
      expect(find.text('Status: Pending'), findsOneWidget);
    });

    testWidgets('Accept reloads the card and shows the phone, no WhatsApp', (
      tester,
    ) async {
      final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
      addTearDown(session.dispose);
      await pumpPage(tester, session: session, api: buildApi(session));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Accept'));
      await tester.pumpAndSettle();
      await tester.tap(dialogButton('Accept'));
      await tester.pumpAndSettle();

      expect(posts, ['/item-matching/api/request/7/accept/']);
      expect(find.text('Request accepted.'), findsOneWidget);
      expect(find.text('Status: Accepted'), findsOneWidget);
      expect(find.text('Requester\u2019s contact'), findsOneWidget);
      expect(find.text('081299990000'), findsOneWidget);
      expect(find.textContaining('WhatsApp'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Accept'), findsNothing);
    });

    testWidgets('409 shows the server message and reloads', (tester) async {
      actionStatus = 409;
      final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
      addTearDown(session.dispose);
      await pumpPage(tester, session: session, api: buildApi(session));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(OutlinedButton, 'Reject'));
      await tester.pumpAndSettle();
      await tester.tap(dialogButton('Reject'));
      await tester.pumpAndSettle();

      expect(posts, ['/item-matching/api/request/7/reject/']);
      expect(
        find.text('This request has already been processed.'),
        findsOneWidget,
      );
      expect(find.text('Status: Rejected'), findsOneWidget);
      expect(find.text('This request was rejected.'), findsOneWidget);
    });
  });
}

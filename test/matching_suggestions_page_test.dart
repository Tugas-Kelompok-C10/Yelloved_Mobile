import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/item_matching/matching_api.dart';
import 'package:yelloved_mobile/item_matching/matching_suggestions_page.dart';

const wantedId = '10761a89-7d9e-4e49-8506-c1e741add417';

http.Response jsonResponse(Object data, [int code = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(data)),
    code,
    headers: {'content-type': 'application/json'},
  );
}

Map<String, dynamic> matchJson({
  int score = 5,
  String? budget = '100000.00',
}) => {
  'score': score,
  'reasons': ['Same category', 'Within budget'],
  'item_id': 3,
  'item_title': 'Logitech Wireless Mouse',
  'item_price_display': 'Rp75.000',
  'wanted_id': wantedId,
  'wanted_title': 'Looking for a wireless mouse',
  'wanted_budget': budget,
};

Future<AppSession> pump(WidgetTester tester, Widget page) async {
  final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
  addTearDown(session.dispose);
  await tester.pumpWidget(
    AppSessionScope(
      session: session,
      child: MaterialApp(home: page),
    ),
  );
  await tester.pumpAndSettle();
  return session;
}

MatchingApi apiWith(
  AppSession session,
  Future<http.Response> Function(http.Request) handler,
) {
  return MatchingApi(
    session: session,
    baseUrl: 'https://example.com',
    client: MockClient(handler),
  );
}

void main() {
  testWidgets('Wanted post: lists matching items with score and reasons', (
    tester,
  ) async {
    final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
    addTearDown(session.dispose);
    final api = apiWith(session, (request) async {
      expect(request.url.path, '/item-matching/api/wanted/$wantedId/matches/');
      return jsonResponse([matchJson()]);
    });

    await pump(
      tester,
      MatchSuggestionsPage.forWanted(
        wantedId: wantedId,
        title: 'Looking for a wireless mouse',
        api: api,
      ),
    );

    expect(find.text('Matching items'), findsOneWidget);
    expect(find.text('Logitech Wireless Mouse'), findsOneWidget);
    expect(find.text('Rp75.000'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('Same category'), findsOneWidget);
    expect(find.text('Within budget'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Offer'), findsNothing);
  });

  testWidgets('Empty and forbidden states', (tester) async {
    var forbidden = false;
    final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
    addTearDown(session.dispose);
    final api = apiWith(session, (_) async {
      return forbidden
          ? jsonResponse({'detail': 'Forbidden.'}, 403)
          : jsonResponse([]);
    });

    await pump(
      tester,
      MatchSuggestionsPage.forItem(itemId: 3, title: 'Mouse', api: api),
    );
    expect(
      find.text('No matching wanted posts yet. Check again later.'),
      findsOneWidget,
    );

    forbidden = true;
    await tester.drag(find.byType(ListView), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(
      find.text('Only the owner can see these suggestions.'),
      findsOneWidget,
    );
  });

  testWidgets('Item: offer to a wanted post with a message', (tester) async {
    final bodies = <Object?>[];
    final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
    addTearDown(session.dispose);
    final api = apiWith(session, (request) async {
      if (request.method == 'GET') {
        expect(request.url.path, '/item-matching/api/item/3/matches/');
        return jsonResponse([matchJson(budget: null)]);
      }
      expect(
        request.url.path,
        '/item-matching/api/wanted/$wantedId/offer-item/',
      );
      bodies.add(jsonDecode(request.body));
      return jsonResponse({
        'id': 1,
        'wanted_post': wantedId,
        'wanted_title': 'Looking for a wireless mouse',
        'item': 3,
        'title': 'Logitech Wireless Mouse',
        'image_url': '',
        'offered_price': null,
        'price_display': 'Rp75.000',
        'offerer': 2,
        'offerer_username': 'farhan',
        'message': 'Still works',
        'status': 'pending',
        'contact': null,
        'created_at': '2026-12-09T10:00:00+07:00',
        'updated_at': '2026-12-09T10:00:00+07:00',
      }, 201);
    });

    await pump(
      tester,
      MatchSuggestionsPage.forItem(
        itemId: 3,
        title: 'Logitech Wireless Mouse',
        api: api,
      ),
    );
    expect(find.text('Matching wanted posts'), findsOneWidget);
    expect(find.text('Looking for a wireless mouse'), findsOneWidget);
    expect(find.text('No budget set'), findsOneWidget);

    // Back sends nothing.
    await tester.tap(find.widgetWithText(FilledButton, 'Offer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(bodies, isEmpty);

    await tester.tap(find.widgetWithText(FilledButton, 'Offer'));
    await tester.pumpAndSettle();
    expect(find.text('Offer this item?'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  Still works  ');
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Offer'),
      ),
    );
    await tester.pumpAndSettle();

    expect(bodies, [
      {'item': 3, 'message': 'Still works'},
    ]);
    expect(find.text('Offer sent.'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Offered'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Offer'), findsNothing);
  });

  testWidgets('Item: server error keeps the Offer button', (tester) async {
    final session = AppSession()..signIn(token: 'abc', usesTokenAuth: true);
    addTearDown(session.dispose);
    final api = apiWith(session, (request) async {
      if (request.method == 'GET') return jsonResponse([matchJson()]);
      return jsonResponse({
        'non_field_errors': ['You already offered this item to this post.'],
      }, 400);
    });

    await pump(
      tester,
      MatchSuggestionsPage.forItem(itemId: 3, title: 'Mouse', api: api),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Offer'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Offer'),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('You already offered this item to this post.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Offer'), findsOneWidget);
  });
}

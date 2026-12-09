import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/items/catalogue_api.dart';
import 'package:yelloved_mobile/search/global_search_page.dart';
import 'package:yelloved_mobile/wanted_board/wanted_api.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post_detail_page.dart';
import 'package:yelloved_mobile/widgets/top_nav.dart';

http.Response _json(Object data) => http.Response(
  jsonEncode(data),
  200,
  headers: {'content-type': 'application/json'},
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Top navigation search opens an animated search field', (
    tester,
  ) async {
    final session = AppSession();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      AppSessionScope(
        session: session,
        child: const MaterialApp(home: Scaffold(appBar: CustomTopNav())),
      ),
    );
    await tester.tap(find.byTooltip('Search items and wanted posts'));
    await tester.pumpAndSettle();
    expect(find.byType(GlobalSearchPage), findsOneWidget);
    expect(
      tester.widget<AnimatedContainer>(find.byType(AnimatedContainer)).duration,
      const Duration(milliseconds: 280),
    );
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Search waits 300 ms and previews items and wanted posts', (
    tester,
  ) async {
    final session = AppSession();
    addTearDown(session.dispose);
    final requested = <Uri>[];
    final catalogue = CatalogueApi(
      client: MockClient((request) async {
        requested.add(request.url);
        return _json([
          {
            'id': 2,
            'title': 'Desk lamp',
            'price_display': 'Rp 40.000',
            'location': 'Beji',
            'image_url': '',
          },
        ]);
      }),
    );
    final wanted = WantedApi(
      session: session,
      client: MockClient((request) async {
        requested.add(request.url);
        return _json({
          'count': 1,
          'next': null,
          'previous': null,
          'results': [
            {
              'id': 'wanted-1',
              'title': 'Wanted desk lamp',
              'description': 'Warm light',
              'category': 'electronics',
              'budget': '50000',
              'location': 'Kukusan',
              'requester': 2,
              'requester_username': 'Adel',
              'status': 'open',
              'created_at': '2026-12-01T10:00:00+07:00',
              'updated_at': '2026-12-01T10:00:00+07:00',
            },
          ],
        });
      }),
    );
    addTearDown(catalogue.close);
    addTearDown(wanted.close);
    await tester.pumpWidget(
      AppSessionScope(
        session: session,
        child: MaterialApp(
          home: GlobalSearchPage(catalogueApi: catalogue, wantedApi: wanted),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'desk');
    await tester.pump(const Duration(milliseconds: 299));
    expect(requested, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(requested, hasLength(2));
    expect(find.text('Desk lamp'), findsOneWidget);
    expect(find.text('Wanted desk lamp'), findsOneWidget);
    await tester.tap(find.text('Wanted desk lamp'));
    await tester.pumpAndSettle();
    expect(find.byType(WantedPostDetailPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Search shows an empty result and a Wanted Board action', (
    tester,
  ) async {
    final session = AppSession();
    final catalogue = CatalogueApi(client: MockClient((_) async => _json([])));
    final wanted = WantedApi(
      session: session,
      client: MockClient((_) async => _json({'count': 0, 'results': []})),
    );
    addTearDown(session.dispose);
    addTearDown(catalogue.close);
    addTearDown(wanted.close);
    await tester.pumpWidget(
      AppSessionScope(
        session: session,
        child: MaterialApp(
          home: GlobalSearchPage(catalogueApi: catalogue, wantedApi: wanted),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'botol');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Results for “botol”'), findsOneWidget);
    expect(find.text('No matches for “botol”.'), findsOneWidget);
    expect(find.text('Items  0'), findsOneWidget);
    expect(find.text('Wanted Posts  0'), findsOneWidget);
    await tester.tap(find.text('Pin What You Wanted'));
    await tester.pumpAndSettle();
    expect(find.text('Wanted Board'), findsWidgets);
  });
}

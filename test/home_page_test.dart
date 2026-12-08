import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/home/home_page.dart';
import 'package:yelloved_mobile/items/catalogue_api.dart';
import 'package:yelloved_mobile/items/catalogue_widgets.dart';
import 'package:yelloved_mobile/items/item_create_page.dart';
import 'package:yelloved_mobile/items/item_detail_page.dart';
import 'package:yelloved_mobile/theme/app_theme.dart';
import 'package:yelloved_mobile/wanted_board/wanted_api.dart';
import 'package:yelloved_mobile/wanted_board/wanted_offer_form.dart';

http.Response _json(Object data) => http.Response(
  jsonEncode(data),
  200,
  headers: {'content-type': 'application/json'},
);

void main() {
  testWidgets('Home shows public listings and asks for login before writes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final session = AppSession();
    addTearDown(session.dispose);

    const lamp = {
      'id': 23,
      'title': 'Desk lamp',
      'price_display': 'Gratis',
      'image_url': '/media/lamp.jpg',
      'location': 'Kukusan, Depok',
      'condition': 'good',
      'category': 'home',
      'listing_type': 'free',
      'status': 'available',
      'description': 'Small reading lamp',
    };
    final requests = <Uri>[];
    final catalogue = CatalogueApi(
      baseUrl: 'https://catalogue.example.test',
      client: MockClient((request) async {
        requests.add(request.url);
        if (request.url.path == '/api/items/23/') return _json(lamp);
        if (request.url.queryParameters['listing_type'] == 'free') {
          return _json([lamp]);
        }
        return _json([
          lamp,
          {...lamp, 'id': 24, 'title': 'Shoe rack', 'location': 'Beji, Depok'},
        ]);
      }),
    );
    addTearDown(catalogue.close);

    final wantedClient = MockClient((request) async {
      expect(request.url.path, '/wanted-post/api/');
      expect(request.url.queryParameters, {'status': 'open', 'page': '1'});
      return _json({
        'count': 1,
        'next': null,
        'previous': null,
        'results': [
          {
            'id': '10761a89-7d9e-4e49-8506-c1e741add417',
            'title': 'Scientific calculator',
            'description': 'Needed for classes',
            'category': 'electronics',
            'budget': '150000.00',
            'location': 'UI Campus',
            'requester': 2,
            'requester_username': 'another_student',
            'status': 'open',
            'created_at': '2026-11-21T10:00:00+07:00',
            'updated_at': '2026-11-21T10:00:00+07:00',
          },
        ],
      });
    });
    addTearDown(wantedClient.close);
    final wanted = WantedApi(
      baseUrl: 'https://wanted.example.test',
      client: wantedClient,
      session: session,
    );
    addTearDown(wanted.close);

    var openedCatalogue = false;
    var openedWantedBoard = false;
    await tester.pumpWidget(
      AppSessionScope(
        session: session,
        child: MaterialApp(
          theme: AppTheme.light,
          routes: {
            '/account': (context) => Scaffold(
              appBar: AppBar(title: const Text('Account')),
              body: TextButton(
                onPressed: () {
                  session.signIn(token: 'test-token', usesTokenAuth: true);
                  session.updateProfile({'name': 'Dyra', 'username': 'dyra'});
                  Navigator.of(context).pop();
                },
                child: const Text('Sign in'),
              ),
            ),
          },
          home: Scaffold(
            body: HomePage(
              catalogueApi: catalogue,
              wantedApi: wanted,
              onCatalogue: () => openedCatalogue = true,
              onWantedBoard: () => openedWantedBoard = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hi there!'), findsOneWidget);
    expect(find.text('Personalized matches are unavailable.'), findsOneWidget);
    expect(requests.map((request) => request.queryParameters), [
      {'listing_type': 'free'},
      isEmpty,
    ]);

    await tester.tap(find.text('Pin a wanted'));
    expect(openedWantedBoard, isTrue);
    await tester.tap(find.text('List an item'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.byType(ItemCreatePage), findsNothing);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.byType(ItemCreatePage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Hi, Dyra'), findsOneWidget);

    final freeListing = find.text('Desk lamp').first;
    await tester.ensureVisible(freeListing);
    expect(
      tester
          .widgetList<CataloguePhoto>(find.byType(CataloguePhoto))
          .map((photo) => photo.photoUrl.toString()),
      contains('https://catalogue.example.test/media/lamp.jpg'),
    );
    await tester.tap(freeListing);
    await tester.pumpAndSettle();
    expect(find.byType(ItemDetailPage), findsOneWidget);
    expect(requests.last.path, '/api/items/23/');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Change'));
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kukusan'));
    await tester.pumpAndSettle();
    expect(find.text('Near Kukusan'), findsOneWidget);
    expect(find.text('Shoe rack'), findsNothing);

    await tester.ensureVisible(find.text('See all in Catalogue'));
    await tester.tap(find.text('See all in Catalogue'));
    expect(openedCatalogue, isTrue);
    session.signOut();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('I have it!'));
    await tester.tap(find.text('I have it!'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.byType(WantedOfferForm), findsNothing);
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<WantedOfferForm>(find.byType(WantedOfferForm)).post.title,
      'Scientific calculator',
    );
    expect(tester.takeException(), isNull);
  });
}

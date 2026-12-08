import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/main.dart';
import 'package:yelloved_mobile/cart/cart_page.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/home/home_page.dart';
import 'package:yelloved_mobile/items/items_page.dart';
import 'package:yelloved_mobile/wanted_board/wanted_api.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post_detail_page.dart';
import 'package:yelloved_mobile/widgets/top_nav.dart';

void main() {
  testWidgets('Bottom tabs open pages and preserve the profile form', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session = AppSession();
    final api = WantedApi(
      baseUrl: 'https://example.com',
      client: MockClient((request) async {
        const posts = [
          {
            'id': '10761a89-7d9e-4e49-8506-c1e741add417',
            'title': 'Scientific calculator',
            'description': 'For class',
            'category': 'electronics',
            'budget': '150000.00',
            'location': 'UI Campus',
            'requester': 1,
            'requester_username': 'Cindy',
            'status': 'open',
            'created_at': '2026-11-21T10:00:00+07:00',
            'updated_at': '2026-11-21T10:00:00+07:00',
          },
        ];
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(
              request.url.queryParameters.containsKey('page')
                  ? {
                      'count': posts.length,
                      'next': null,
                      'previous': null,
                      'results': posts,
                    }
                  : posts,
            ),
          ),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(api.close);
    addTearDown(session.dispose);
    await tester.pumpWidget(
      AppSessionScope(
        session: session,
        child: MyApp(wantedApi: api),
      ),
    );
    expect(find.text('Hi there!'), findsOneWidget);
    final homeHeaderHeight = tester.getSize(find.byType(CustomTopNav)).height;

    Future<void> openTab(String label) async {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is NavigationDestination && widget.label == label,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await openTab('Catalogue');
    expect(find.byType(ItemsPage), findsOneWidget);
    expect(tester.getSize(find.byType(CustomTopNav)).height, homeHeaderHeight);
    final semantics = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel('Go to Home'));
    semantics.dispose();
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).indicatorColor,
      isNot(Colors.transparent),
    );
    expect(find.text('Hi there!'), findsOneWidget);
    expect(
      Navigator.of(tester.element(find.byType(NavigationBar))).canPop(),
      isFalse,
    );

    await openTab('Catalogue');
    await tester.tap(find.byTooltip('Cart'));
    await tester.pumpAndSettle();
    expect(find.byType(CartPage), findsOneWidget);
    expect(find.text('My Cart'), findsOneWidget);
    expect(find.text('Sign in to see your cart.'), findsOneWidget);
    await tester.tap(find.text('Continue shopping'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );

    await openTab('Wanted Board');
    expect(tester.getSize(find.byType(CustomTopNav)).height, homeHeaderHeight);
    expect(find.text('Wanted Board').first, findsOneWidget);
    expect(find.text('Scientific calculator'), findsOneWidget);
    await tester.tap(find.text('Scientific calculator'));
    await tester.pumpAndSettle();
    expect(find.byType(WantedPostDetailPage), findsOneWidget);

    await tester.tap(find.byTooltip('Cart'));
    await tester.pumpAndSettle();
    expect(find.byType(CartPage), findsOneWidget);
    expect(
      ModalRoute.of(tester.element(find.byType(CartPage)))?.settings.name,
      CartPage.routeName,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(WantedPostDetailPage), findsOneWidget);

    await tester.tap(find.byTooltip('Cart'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue shopping'));
    await tester.pumpAndSettle();
    expect(find.byType(ItemsPage), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(
      Navigator.of(tester.element(find.byType(NavigationBar))).canPop(),
      isFalse,
    );

    await openTab('Profile');
    expect(find.text('Welcome back'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).first,
      'cindy@example.com',
    );

    await openTab('Home');
    expect(find.text('Hi there!'), findsOneWidget);
    await openTab('Profile');
    expect(find.text('cindy@example.com'), findsOneWidget);

    session.signIn(token: 'test-token', usesTokenAuth: true);
    session.updateProfile({'username': 'cindy', 'name': 'Cindy'});
    await tester.pumpAndSettle();
    final myItems = find.text('My items');
    await tester.scrollUntilVisible(myItems, 150);
    await tester.tap(myItems);
    await tester.pumpAndSettle();
    expect(find.byType(ItemsPage), findsOneWidget);
    expect(tester.getSize(find.byType(CustomTopNav)).height, homeHeaderHeight);
    expect(find.byTooltip('Cart'), findsOneWidget);

    final profileCatalogueSemantics = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel('Go to Home'));
    profileCatalogueSemantics.dispose();
    await tester.pumpAndSettle();
    expect(find.text('Hi, Cindy'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('Home keeps the same layout across sign in and sign out', (
    tester,
  ) async {
    final session = AppSession();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      AppSessionScope(session: session, child: const MyApp()),
    );
    final home = find.byType(HomePage);
    final state = tester.state(home);
    expect(find.text('Hi there!'), findsOneWidget);
    expect(find.text('Matches for you'), findsOneWidget);
    session.updateProfile({'first_name': 'Cindy', 'last_name': 'Olivia'});
    session.signIn(token: 'test-token', usesTokenAuth: false);
    await tester.pumpAndSettle();
    expect(find.text('Hi, Cindy Olivia'), findsOneWidget);
    expect(find.text('Matches for you'), findsOneWidget);
    expect(tester.state(home), same(state));
    expect(find.byType(NavigationBar), findsOneWidget);
    session.signOut();
    await tester.pumpAndSettle();
    expect(find.text('Hi there!'), findsOneWidget);
    expect(find.text('Matches for you'), findsOneWidget);
    expect(tester.state(home), same(state));
    expect(tester.takeException(), isNull);
  });
}

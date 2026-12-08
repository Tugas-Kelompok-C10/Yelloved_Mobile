import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/wanted_board/wanted_api.dart';
import 'package:yelloved_mobile/wanted_board/wanted_board_page.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post_detail_page.dart';

http.Response _json(Object data, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(data)),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, dynamic> _post({String id = 'wanted-1', int requester = 2}) => {
  'id': id,
  'title': 'Study desk lamp',
  'description': 'Warm light, in good condition.',
  'category': 'electronics',
  'budget': '150000',
  'location': 'Depok',
  'requester': requester,
  'requester_username': requester == 1 ? 'Cindy' : 'Adel',
  'status': 'open',
  'created_at': '2026-12-01T10:00:00+07:00',
  'updated_at': '2026-12-01T10:00:00+07:00',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppSession session;
  late WantedApi api;
  late int totalCount;
  late List<int> requestedPages;
  late bool networkAvailable;
  late Set<String> deletedPostIds;
  late Completer<http.Response>? pendingDeleteResponse;

  Future<void> pumpBoard(WidgetTester tester, {required Size size}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      AppSessionScope(
        session: session,
        child: MaterialApp(
          routes: {'/account': (_) => const Scaffold(body: Text('Account'))},
          home: WantedBoardPage(api: api),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    session = AppSession()
      ..signIn(token: 'test-token', usesTokenAuth: true)
      ..updateProfile({'id': 1, 'username': 'Cindy'});
    totalCount = 2;
    requestedPages = [];
    networkAvailable = true;
    deletedPostIds = {};
    pendingDeleteResponse = null;
    api = WantedApi(
      session: session,
      baseUrl: 'https://example.com',
      client: MockClient((request) async {
        if (!networkAvailable) {
          throw http.ClientException('No network connection.');
        }
        if (request.url.path.endsWith('/create-options/')) {
          return _json({
            'creation_token': 'create-token',
            'csrf_token': 'csrf-token',
            'categories': [
              {'value': 'electronics', 'label': 'Electronics'},
              {'value': 'other', 'label': 'Other'},
            ],
          });
        }
        if (request.method == 'DELETE') {
          final postId = request.url.pathSegments.last;
          final response =
              await (pendingDeleteResponse?.future ??
                  Future.value(http.Response('', 204)));
          if (response.statusCode >= 200 && response.statusCode < 300) {
            deletedPostIds.add(postId);
          }
          return response;
        }
        final page = int.parse(request.url.queryParameters['page'] ?? '1');
        requestedPages.add(page);
        final start = (page - 1) * 12;
        final remainingPosts = List.generate(totalCount, (index) {
          final postId = 'wanted-${index + 1}';
          return {
            ..._post(id: postId, requester: index == 0 ? 1 : 2),
            'title': 'Post ${index + 1}',
          };
        }).where((post) => !deletedPostIds.contains(post['id'])).toList();
        final results = remainingPosts.skip(start).take(12).toList();
        final totalPages = (remainingPosts.length / 12).ceil();
        return _json({
          'count': remainingPosts.length,
          'next': page < totalPages
              ? 'https://example.com/wanted-post/api/?page=${page + 1}'
              : null,
          'previous': page > 1
              ? 'https://example.com/wanted-post/api/?page=${page - 1}'
              : null,
          'results': results,
        });
      }),
    );
  });

  tearDown(() {
    api.close();
    session.dispose();
  });

  testWidgets('Wanted Board keeps two columns on phone and tablet', (
    tester,
  ) async {
    await pumpBoard(tester, size: const Size(390, 844));
    var grid = tester.widget<GridView>(find.byType(GridView));
    expect(
      (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount,
      2,
    );

    await pumpBoard(tester, size: const Size(768, 1024));
    grid = tester.widget<GridView>(find.byType(GridView));
    expect(
      (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount,
      2,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Shows at most 12 posts and loads the selected page', (
    tester,
  ) async {
    totalCount = 25;
    await pumpBoard(tester, size: const Size(390, 844));
    expect(find.text('Post 1'), findsOneWidget);
    expect(find.text('Post 12'), findsOneWidget);
    expect(find.text('Post 13'), findsNothing);
    await tester.drag(find.byType(ListView).first, const Offset(0, -5000));
    await tester.pumpAndSettle();
    final pageTwo = find.widgetWithText(OutlinedButton, '2');
    await tester.ensureVisible(pageTwo);
    await tester.pumpAndSettle();
    await tester.tap(pageTwo);
    await tester.pump(const Duration(milliseconds: 80));
    final pageTransition = tester.widget<AnimatedSwitcher>(
      find.byType(AnimatedSwitcher),
    );
    expect(pageTransition.duration, const Duration(milliseconds: 260));
    await tester.pumpAndSettle();

    expect(requestedPages.last, 2);
    expect(find.text('Post 13'), findsOneWidget);
    expect(find.text('Post 24'), findsOneWidget);
    expect(find.text('Post 12'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Shows cached posts when the API is offline', (tester) async {
    await pumpBoard(tester, size: const Size(390, 844));
    expect(find.text('Post 1'), findsOneWidget);

    networkAvailable = false;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await pumpBoard(tester, size: const Size(390, 844));

    expect(find.text('Post 1'), findsOneWidget);
    expect(find.text('Offline mode — showing saved posts.'), findsOneWidget);
    expect(find.text('Unable to load wanted posts.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Delete hides a post immediately and rolls back on API failure', (
    tester,
  ) async {
    await pumpBoard(tester, size: const Size(390, 844));
    final manageButton = find.widgetWithText(FilledButton, 'Manage post');
    await tester.ensureVisible(manageButton);
    await tester.pumpAndSettle();
    tester.widget<FilledButton>(manageButton).onPressed!();
    await tester.pumpAndSettle();
    expect(find.byType(WantedPostDetailPage), findsOneWidget);

    pendingDeleteResponse = Completer<http.Response>();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.byType(WantedPostDetailPage), findsNothing);
    expect(find.text('Post 1'), findsNothing);

    pendingDeleteResponse!.complete(_json({'detail': 'Delete failed.'}, 500));
    await tester.pumpAndSettle();
    expect(find.text('Post 1'), findsOneWidget);
    expect(find.textContaining('Could not delete wanted post'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pin yours fills the board width at the end', (tester) async {
    await pumpBoard(tester, size: const Size(390, 844));
    await tester.drag(find.byType(ListView).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    final pinCard = find.widgetWithText(OutlinedButton, 'Pin yours here');
    await tester.ensureVisible(pinCard);
    await tester.pumpAndSettle();
    expect(tester.getSize(pinCard).width, greaterThan(300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Create form scrolls when keyboard reduces phone height', (
    tester,
  ) async {
    await pumpBoard(tester, size: const Size(390, 720));
    await tester.tap(
      find.widgetWithIcon(FilledButton, Icons.push_pin_outlined),
    );
    await tester.pumpAndSettle();
    expect(find.text('Create a wanted post'), findsOneWidget);

    await tester.tap(find.byType(TextFormField).first);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Edit form scrolls with keyboard on a phone-sized screen', (
    tester,
  ) async {
    await pumpBoard(tester, size: const Size(390, 720));
    expect(find.text('Manage post'), findsOneWidget);
    final manageButton = find.widgetWithText(FilledButton, 'Manage post');
    await tester.ensureVisible(manageButton);
    await tester.pumpAndSettle();
    tester.widget<FilledButton>(manageButton).onPressed!();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(WantedPostDetailPage), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Edit'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Edit wanted post'), findsOneWidget);
    await tester.tap(find.byType(TextFormField).first);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Save changes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

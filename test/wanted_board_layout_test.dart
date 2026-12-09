import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';
import 'package:yelloved_mobile/theme/app_theme.dart';
import 'package:yelloved_mobile/wanted_board/wanted_api.dart';
import 'package:yelloved_mobile/wanted_board/wanted_board_page.dart';
import 'package:yelloved_mobile/wanted_board/wanted_offer_form.dart';
import 'package:yelloved_mobile/wanted_board/wanted_page_cache.dart';
import 'package:yelloved_mobile/wanted_board/wanted_post.dart';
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
  String? firstPostTitle;
  String firstPostBudget = '150000.00';
  Map<String, dynamic>? lastEditPayload;
  late List<int> requestedPages;
  late List<String> requestedSearches;
  late bool networkAvailable;
  late Set<String> deletedPostIds;
  late Completer<http.Response>? pendingDeleteResponse;

  Future<void> pumpBoard(
    WidgetTester tester, {
    required Size size,
    ThemeData? theme,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      AppSessionScope(
        session: session,
        child: MaterialApp(
          theme: theme,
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
    firstPostTitle = null;
    firstPostBudget = '150000.00';
    lastEditPayload = null;
    requestedPages = [];
    requestedSearches = [];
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
          final postId = request.url.pathSegments
              .where((segment) => segment.isNotEmpty)
              .last;
          final response =
              await (pendingDeleteResponse?.future ??
                  Future.value(http.Response('', 204)));
          if (response.statusCode >= 200 && response.statusCode < 300) {
            deletedPostIds.add(postId);
          }
          return response;
        }
        if (request.method == 'PATCH') {
          lastEditPayload = jsonDecode(request.body) as Map<String, dynamic>;
          firstPostTitle =
              lastEditPayload!['title'] as String? ?? firstPostTitle;
          firstPostBudget =
              lastEditPayload!['budget'] as String? ?? firstPostBudget;
          return _json({
            ..._post(id: 'wanted-1', requester: 1),
            'title': firstPostTitle ?? 'Post 1',
            'budget': firstPostBudget,
          });
        }
        final page = int.parse(request.url.queryParameters['page'] ?? '1');
        requestedPages.add(page);
        requestedSearches.add(request.url.queryParameters['search'] ?? '');
        final start = (page - 1) * 12;
        final remainingPosts = List.generate(totalCount, (index) {
          final postId = 'wanted-${index + 1}';
          return {
            ..._post(id: postId, requester: index == 0 ? 1 : 2),
            'title': index == 0 && firstPostTitle != null
                ? firstPostTitle
                : 'Post ${index + 1}',
            if (index == 0) 'budget': firstPostBudget,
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
    expect(find.text('Manage post'), findsOneWidget);
    expect(find.text('YOURS!'), findsNothing);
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

  for (final size in [
    const Size(320, 720),
    const Size(390, 844),
    const Size(768, 1024),
  ]) {
    testWidgets('Long card title stays above budget at $size', (tester) async {
      firstPostTitle = 'Chanel Coco Noir Eau De Parfum Intense 100 ml';
      await pumpBoard(tester, size: size);
      final title = find.text(firstPostTitle!);
      final titleWidget = tester.widget<Text>(title);
      expect(titleWidget.maxLines, 2);
      expect(titleWidget.overflow, TextOverflow.ellipsis);
      expect(
        tester.getBottomLeft(title).dy,
        lessThan(tester.getTopLeft(find.text('MAX BUDGET').first).dy),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Two-line card title is visible with a compact budget gap', (
    tester,
  ) async {
    await (FontLoader(
      'Sora',
    )..addFont(rootBundle.load('assets/fonts/sora/Sora-Bold.ttf'))).load();
    firstPostTitle = 'Green Chili Pepper';
    await pumpBoard(tester, size: const Size(390, 844), theme: AppTheme.light);
    final title = find.text('Green Chili Pepper');
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: title, matching: find.byType(RichText)),
    );
    expect(tester.getSize(title).height, greaterThan(40));
    expect(paragraph.didExceedMaxLines, isFalse);
    final gap =
        tester.getTopLeft(find.text('MAX BUDGET').first).dy -
        tester.getBottomLeft(title).dy;
    expect(gap, inInclusiveRange(0, 18));
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(320, 720), const Size(390, 844)]) {
    testWidgets('Card keeps location near its action at $size', (tester) async {
      await pumpBoard(tester, size: size);
      final gap =
          tester.getTopLeft(find.text('Manage post').first).dy -
          tester.getBottomLeft(find.text('Depok').first).dy;
      expect(gap, inInclusiveRange(0, 30));
      expect(tester.takeException(), isNull);
    });
  }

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

  testWidgets('Search waits 300 ms after typing before requesting', (
    tester,
  ) async {
    await pumpBoard(tester, size: const Size(390, 844));
    requestedSearches.clear();
    await tester.enterText(find.byType(TextField).first, 'lamp');
    await tester.pump(const Duration(milliseconds: 299));
    expect(requestedSearches, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(requestedSearches, contains('lamp'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Failed search keeps previous results and shows retry', (
    tester,
  ) async {
    await pumpBoard(tester, size: const Size(390, 844));
    networkAvailable = false;
    await tester.enterText(find.byType(TextField).first, 'lamp');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Post 1'), findsOneWidget);
    expect(
      find.text('Search failed. Your previous results are still shown.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Offer form saves and restores a draft with feedback', (
    tester,
  ) async {
    await pumpBoard(tester, size: const Size(390, 844));
    final offerButton = find.widgetWithText(FilledButton, 'I have it!').first;
    await tester.ensureVisible(offerButton);
    await tester.pumpAndSettle();
    tester.widget<FilledButton>(offerButton).onPressed!();
    await tester.pumpAndSettle();
    expect(find.byType(WantedOfferForm), findsOneWidget);
    expect(
      tester.widget<BottomSheet>(find.byType(BottomSheet)).backgroundColor,
      AppColors.paper,
    );

    await tester.enterText(find.byType(TextFormField).first, '150000');
    await tester.enterText(
      find.byType(TextFormField).last,
      'My item is ready.',
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Save your offer draft?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save draft'));
    await tester.pumpAndSettle();
    expect(find.text('Offer draft saved on this device.'), findsOneWidget);

    final reopenButton = find.widgetWithText(FilledButton, 'I have it!').first;
    tester.widget<FilledButton>(reopenButton).onPressed!();
    await tester.pumpAndSettle();
    expect(find.byType(WantedOfferForm), findsOneWidget);
    expect(find.text('Offer draft restored on this device.'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller
          ?.text,
      '150000',
    );
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).last)
          .controller
          ?.text,
      'My item is ready.',
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Offer draft discarded.'), findsOneWidget);

    tester
        .widget<FilledButton>(
          find.widgetWithText(FilledButton, 'I have it!').first,
        )
        .onPressed!();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller
          ?.text,
      isEmpty,
    );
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

  testWidgets('Fresh API posts replace saved posts when PWS is reachable', (
    tester,
  ) async {
    await pumpBoard(tester, size: const Size(390, 844));
    expect(find.text('Post 1'), findsOneWidget);
    firstPostTitle = 'Fresh PWS post';
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();

    await pumpBoard(tester, size: const Size(390, 844));
    expect(find.text('Fresh PWS post'), findsOneWidget);
    expect(find.text('Post 1'), findsNothing);
    expect(find.text('Offline mode — showing saved posts.'), findsNothing);
    expect(requestedPages, [1, 1]);
  });

  test(
    'Saved pages belong only to the API origin that supplied them',
    () async {
      final local = WantedPageCache(source: 'http://localhost:8000');
      final pws = WantedPageCache(
        source: 'https://cindy-olivia-yelloved.pws.cs.ui.ac.id',
      );
      final page = WantedPostPage.fromJson({
        'count': 1,
        'next': null,
        'previous': null,
        'results': [_post()],
      });
      await local.write(
        page: 1,
        search: '',
        category: '',
        sort: '',
        value: page,
      );
      expect(
        await pws.read(page: 1, search: '', category: '', sort: ''),
        isNull,
      );
    },
  );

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

  testWidgets('Edit preloads decimal budget as digits and updates the detail', (
    tester,
  ) async {
    await pumpBoard(tester, size: const Size(390, 844));
    final manageButton = find.widgetWithText(FilledButton, 'Manage post');
    await tester.ensureVisible(manageButton);
    tester.widget<FilledButton>(manageButton).onPressed!();
    await tester.pumpAndSettle();
    expect(find.text('Back'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Update wanted post'), findsOneWidget);
    expect(
      tester.widget<BottomSheet>(find.byType(BottomSheet)).backgroundColor,
      AppColors.paper,
    );
    expect(find.text('Category *', findRichText: true), findsOneWidget);
    final fields = find.byType(TextFormField);
    expect(
      tester.widget<TextFormField>(fields.at(0)).controller?.text,
      'Post 1',
    );
    expect(
      tester.widget<TextFormField>(fields.at(2)).controller?.text,
      '150000',
    );
    await tester.enterText(fields.at(0), 'Updated desk lamp');
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(lastEditPayload?['title'], 'Updated desk lamp');
    expect(lastEditPayload, isNot(contains('budget')));
    expect(find.text('Updated desk lamp'), findsOneWidget);
    expect(find.text('Update wanted post'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Delete needs confirmation and removes the owned post', (
    tester,
  ) async {
    await pumpBoard(tester, size: const Size(390, 844));
    final manageButton = find.widgetWithText(FilledButton, 'Manage post');
    await tester.ensureVisible(manageButton);
    tester.widget<FilledButton>(manageButton).onPressed!();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete wanted post?'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(deletedPostIds, isEmpty);
    expect(find.byType(WantedPostDetailPage), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(deletedPostIds, contains('wanted-1'));
    expect(find.byType(WantedPostDetailPage), findsNothing);
    expect(find.text('Post 1'), findsNothing);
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

  for (final size in [
    const Size(390, 844),
    const Size(768, 1024),
    const Size(1280, 900),
  ]) {
    testWidgets('Empty board message spans and centers across $size', (
      tester,
    ) async {
      totalCount = 0;
      await pumpBoard(tester, size: size);
      final message = find.text(
        'No wanted posts yet.\nBe the first to pin one!',
      );
      final pinCard = find.widgetWithText(OutlinedButton, 'Pin yours here');
      expect(message, findsOneWidget);
      expect(
        tester.getCenter(message).dx,
        closeTo(tester.getCenter(pinCard).dx, 1),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Create form scrolls when keyboard reduces phone height', (
    tester,
  ) async {
    await pumpBoard(tester, size: const Size(390, 720));
    await tester.tap(
      find.widgetWithIcon(FilledButton, Icons.push_pin_outlined),
    );
    await tester.pumpAndSettle();
    expect(find.text('Create a wanted post'), findsOneWidget);
    expect(
      tester.widget<BottomSheet>(find.byType(BottomSheet)).backgroundColor,
      AppColors.paper,
    );
    expect(
      find.text('Item you are looking for *', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Your location', findRichText: true), findsOneWidget);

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
    expect(find.text('Update wanted post'), findsOneWidget);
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

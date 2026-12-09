import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/account_profile/account_api.dart';
import 'package:yelloved_mobile/account_profile/account_profile_page.dart';
import 'package:yelloved_mobile/account_profile/account_ui.dart';
import 'package:yelloved_mobile/account_profile/edit_profile_page.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/menu.dart';
import 'package:yelloved_mobile/theme/app_theme.dart';

void main() {
  testWidgets('Bottom navigation uses a profile icon', (tester) async {
    final session = AppSession();
    addTearDown(session.dispose);
    await tester.pumpWidget(
      AppSessionScope(
        session: session,
        child: const MaterialApp(home: MyHomePage(title: 'Yelloved')),
      ),
    );

    final destination = find.byWidgetPredicate(
      (widget) => widget is NavigationDestination && widget.label == 'Profile',
    );
    final icon = tester.widget<NavigationDestination>(destination).icon;
    expect(icon, isA<Icon>());
    expect((icon as Icon).icon, CupertinoIcons.person);
    expect(find.text('U'), findsNothing);
  });

  testWidgets('Profile photo fills the avatar circle', (tester) async {
    final session = AppSession()
      ..signIn(token: 'test-token', usesTokenAuth: true)
      ..updateProfile({
        'username': 'Cindy',
        'photo': 'https://example.com/profile.jpg',
      });
    addTearDown(session.dispose);
    await tester.pumpWidget(
      AppSessionScope(
        session: session,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const AccountProfilePage(),
        ),
      ),
    );

    final photo = find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          widget.image is NetworkImage &&
          widget.fit == BoxFit.cover,
    );
    expect(photo, findsOneWidget);
    expect(
      find.ancestor(of: photo, matching: find.byType(ClipOval)),
      findsOneWidget,
    );
    expect(tester.getSize(photo).width, greaterThan(70));
    expect(tester.getSize(photo).height, greaterThan(70));
  });

  testWidgets('Profile form matches web fields and saves email', (
    tester,
  ) async {
    final session = AppSession()
      ..signIn(token: 'test-token', usesTokenAuth: true)
      ..updateProfile({
        'first_name': 'Cindy',
        'username': 'cindy',
        'email': 'before@example.com',
        'gender': 'female',
      });
    addTearDown(session.dispose);
    late http.Request savedRequest;
    final api = AccountApi(
      session: session,
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        savedRequest = request;
        return http.Response(
          '{"first_name":"Cindy","email":"after@example.com","gender":"female"}',
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: EditProfilePage(api: api),
      ),
    );

    expect(find.text('Personal information'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -350));
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (w) => w is AccountFieldLabel && w.label == 'Date of birth',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is AccountFieldLabel && w.label == 'Gender',
      ),
      findsOneWidget,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pump();
    expect(find.text('Contact details'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is AccountFieldLabel && w.label == 'Email',
      ),
      findsOneWidget,
    );
    expect(find.text('Username'), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'before@example.com'),
      'after@example.com',
    );
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pump();

    expect(savedRequest.url.path, AccountApi.profilePath);
    expect(savedRequest.body, contains('"email":"after@example.com"'));
  });
}

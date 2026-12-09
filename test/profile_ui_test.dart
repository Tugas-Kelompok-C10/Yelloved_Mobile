import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yelloved_mobile/account_profile/account_profile_page.dart';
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
}

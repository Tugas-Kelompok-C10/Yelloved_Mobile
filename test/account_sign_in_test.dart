import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yelloved_mobile/account_profile/account_api.dart';
import 'package:yelloved_mobile/account_profile/account_profile_page.dart';
import 'package:yelloved_mobile/core/app_session.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Sign in sends a nonempty legacy password unchanged', (
    tester,
  ) async {
    final session = AppSession();
    addTearDown(session.dispose);
    const legacyPassword = ' old ';
    final paths = <String>[];

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          AppSessionScope(
            session: session,
            child: const MaterialApp(home: AccountProfilePage()),
          ),
        );

        await tester.enterText(
          find.byType(TextFormField).first,
          ' legacy-user ',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
        await tester.pumpAndSettle();
        expect(find.text('Enter your password'), findsOneWidget);
        expect(paths, isEmpty);

        await tester.enterText(find.byType(TextFormField).last, legacyPassword);
        await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
        await tester.pumpAndSettle();

        expect(paths, [
          'POST ${AccountApi.loginPath}',
          'GET ${AccountApi.profilePath}',
        ]);
        expect(find.text('@legacy-user'), findsOneWidget);
        expect(session.isAuthenticated, isTrue);
      },
      () => MockClient((request) async {
        paths.add('${request.method} ${request.url.path}');
        final Object body;
        if (request.url.path == AccountApi.loginPath) {
          expect(jsonDecode(request.body), {
            'username': 'legacy-user',
            'password': legacyPassword,
          });
          body = {
            'success': true,
            'token': 'test-token',
            'user': {'username': 'legacy-user'},
          };
        } else {
          expect(request.url.path, AccountApi.profilePath);
          expect(request.headers['Authorization'], 'Token test-token');
          body = {'name': 'Legacy user', 'username': 'legacy-user'};
        }
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });

  testWidgets('Login stays successful when mobile profile route is absent', (
    tester,
  ) async {
    final session = AppSession();
    addTearDown(session.dispose);
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          AppSessionScope(
            session: session,
            child: const MaterialApp(home: AccountProfilePage()),
          ),
        );
        await tester.enterText(find.byType(TextFormField).first, 'Cindy');
        await tester.enterText(find.byType(TextFormField).last, 'password');
        await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
        await tester.pumpAndSettle();
        expect(session.isAuthenticated, isTrue);
        expect(find.text('@Cindy'), findsOneWidget);
        expect(
          find.textContaining('Endpoint API tidak tersedia'),
          findsNothing,
        );
      },
      () => MockClient((request) async {
        if (request.url.path == AccountApi.loginPath) {
          return http.Response(
            jsonEncode({
              'success': true,
              'token': 'test-token',
              'user': {'id': 1, 'username': 'Cindy'},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(request.url.path, AccountApi.profilePath);
        return http.Response('<html>Not Found</html>', 404);
      }),
    );
  });

  testWidgets('Register keeps the eight-character minimum', (tester) async {
    final session = AppSession();
    addTearDown(session.dispose);

    await tester.pumpWidget(
      AppSessionScope(
        session: session,
        child: const MaterialApp(home: AccountProfilePage()),
      ),
    );
    await tester.tap(find.text('New to Yelloved? Create an account'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'new-user');
    await tester.enterText(fields.at(1), 'short');
    await tester.enterText(fields.at(2), 'short');
    final register = find.widgetWithText(FilledButton, 'Create account');
    await tester.ensureVisible(register);
    await tester.tap(register);
    await tester.pumpAndSettle();

    expect(find.text('Use at least 8 characters'), findsOneWidget);
    expect(session.isAuthenticated, isFalse);
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/chat/chat_api.dart';
import 'package:yelloved_mobile/chat/chat_page.dart';
import 'package:yelloved_mobile/core/app_session.dart';

final _conversation = ChatConversation(
  id: 'conversation-1',
  peerId: 7,
  name: 'Adel',
  preview: 'Hello',
  unread: 0,
  updatedAt: DateTime.utc(2026, 12, 9),
);

Map<String, Object?> _message(String body) => {
  'id': 'message-1',
  'body': body,
  'mine': true,
  'deleted': false,
  'unread': false,
  'created_at': '2026-12-09T10:00:00Z',
  'revision': '2026-12-09T10:00:00Z',
  'version': 1,
  'created_version': 1,
};

void main() {
  late AppSession session;
  setUp(() {
    session = AppSession()..signIn(token: 'test-token', usesTokenAuth: true);
  });
  tearDown(() => session.dispose());

  testWidgets('inbox shows loading, conversations, and no User ID action', (
    tester,
  ) async {
    final response = Completer<http.Response>();
    final api = ChatApi(
      session: session,
      baseUrl: 'http://localhost:8000',
      client: MockClient((_) => response.future),
    );
    await tester.pumpWidget(MaterialApp(home: ChatPage(api: api)));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    response.complete(
      http.Response(
        jsonEncode({
          'conversations': [
            {
              'id': 'conversation-1',
              'peer_id': 7,
              'name': 'Adel',
              'preview': 'Hello',
              'unread': 0,
              'updated_at': '2026-12-09T10:00:00Z',
            },
          ],
        }),
        200,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Your conversations'), findsOneWidget);
    expect(find.text('Adel'), findsOneWidget);
    expect(find.byTooltip('Start a conversation'), findsNothing);
  });

  testWidgets('inbox error offers retry', (tester) async {
    var calls = 0;
    final api = ChatApi(
      session: session,
      baseUrl: 'http://localhost:8000',
      client: MockClient((_) async {
        calls++;
        return http.Response(jsonEncode({'detail': 'Server unavailable'}), 503);
      }),
    );
    await tester.pumpWidget(MaterialApp(home: ChatPage(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Could not load chats'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(calls, 2);
  });

  testWidgets('thread sends a message and composer stays above keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = ChatApi(
      session: session,
      baseUrl: 'http://localhost:8000',
      client: MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'messages': [],
              'has_older': false,
              'sync_cursor': null,
            }),
            200,
          );
        }
        expect(request.body, contains('Hi Adel'));
        return http.Response(jsonEncode({'entry': _message('Hi Adel')}), 201);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ChatThreadPage(api: api, conversation: _conversation),
      ),
    );
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    final send = find.text('Send');
    expect(tester.getCenter(send).dy, closeTo(tester.getCenter(field).dy, 6));
    expect(tester.getRect(send).bottom, lessThan(544));
    await tester.enterText(field, 'Hi Adel');
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.text('Hi Adel'), findsOneWidget);
    addTearDown(tester.view.resetViewInsets);
  });
}

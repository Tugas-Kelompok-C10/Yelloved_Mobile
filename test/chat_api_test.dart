import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yelloved_mobile/chat/chat_api.dart';
import 'package:yelloved_mobile/core/app_session.dart';

Map<String, Object?> message(String body, {bool deleted = false}) => {
  'id': 'message-1',
  'body': body,
  'mine': true,
  'deleted': deleted,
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

  test('chat API fetches conversations and messages with token auth', () async {
    final paths = <String>[];
    final api = ChatApi(
      session: session,
      baseUrl: 'http://localhost:8000',
      client: MockClient((request) async {
        expect(request.headers['Authorization'], 'Token test-token');
        paths.add(request.url.path);
        if (request.url.path.endsWith('/conversations/')) {
          return http.Response(
            jsonEncode({
              'conversations': [
                {
                  'id': 'conversation-1',
                  'peer_id': 7,
                  'name': 'Adel',
                  'preview': 'Hello',
                  'unread': 1,
                  'updated_at': '2026-12-09T10:00:00Z',
                },
              ],
              'next_cursor': null,
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'messages': [message('Hello')],
            'has_older': false,
            'sync_cursor': 3,
          }),
          200,
        );
      }),
    );

    final conversations = await api.fetchConversations();
    final messages = await api.fetchMessages('conversation-1');
    expect(conversations.conversations.single.name, 'Adel');
    expect(messages.messages.single.body, 'Hello');
    expect(paths, [
      '/chat/api/conversations/',
      '/chat/api/conversations/conversation-1/messages/',
    ]);
  });

  test('chat API sends, edits, and deletes using expected endpoints', () async {
    final requests = <http.Request>[];
    final api = ChatApi(
      session: session,
      baseUrl: 'http://localhost:8000',
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/messages/')) {
          expect(request.method, 'POST');
          expect(
            request.headers['content-type'],
            contains('multipart/form-data'),
          );
          expect(request.body, contains('Hi Adel'));
          return http.Response(jsonEncode({'entry': message('Hi Adel')}), 201);
        }
        if (request.url.path.endsWith('/edit/')) {
          expect(jsonDecode(request.body)['body'], 'Edited');
          return http.Response(jsonEncode({'entry': message('Edited')}), 200);
        }
        expect(request.url.path, '/chat/api/messages/message-1/delete/');
        expect(jsonDecode(request.body), contains('revision'));
        return http.Response(
          jsonEncode({'entry': message('', deleted: true)}),
          200,
        );
      }),
    );

    final sent = await api.sendMessage(
      conversationId: 'conversation-1',
      clientId: ChatApi.newClientId(),
      body: 'Hi Adel',
    );
    final edited = await api.editMessage(
      messageId: sent.id,
      body: 'Edited',
      revision: sent.revision,
    );
    final deleted = await api.deleteMessage(
      messageId: edited.id,
      revision: edited.revision,
    );
    expect(
      [sent.body, edited.body, deleted.deleted],
      ['Hi Adel', 'Edited', true],
    );
    expect(requests.map((request) => request.url.path), [
      '/chat/api/conversations/conversation-1/messages/',
      '/chat/api/messages/message-1/edit/',
      '/chat/api/messages/message-1/delete/',
    ]);
  });

  test('chat API preserves server errors with status', () async {
    final api = ChatApi(
      session: session,
      baseUrl: 'http://localhost:8000',
      client: MockClient(
        (_) async =>
            http.Response(jsonEncode({'detail': 'Too many messages'}), 429),
      ),
    );
    await expectLater(
      api.fetchConversations(),
      throwsA(
        isA<ChatApiException>()
            .having((error) => error.statusCode, 'status', 429)
            .having((error) => error.message, 'message', 'Too many messages'),
      ),
    );
  });
}

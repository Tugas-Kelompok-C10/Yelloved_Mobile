import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:yelloved_mobile/core/api_config.dart';
import 'package:yelloved_mobile/core/app_session.dart';

/// Authenticated client for every endpoint in Django's `chat/api/` routes.
class ChatApi {
  ChatApi({
    required this.session,
    http.Client? client,
    String baseUrl = ApiConfig.baseUrl,
    this.timeout = const Duration(seconds: 20),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _baseUri = Uri.parse(baseUrl);

  static const _apiPath = '/chat/api/';

  final AppSession session;
  final http.Client _client;
  final bool _ownsClient;
  final Uri _baseUri;
  final Duration timeout;

  Uri _uri(String path, [Map<String, String>? query]) =>
      _baseUri.resolve('$_apiPath$path').replace(queryParameters: query);

  /// GET `/chat/api/conversations/` (supports the signed pagination cursor).
  Future<ChatConversationPage> fetchConversations({String? cursor}) async {
    final data = await _jsonRequest(
      'GET',
      _uri('conversations/', {
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
      }),
    );
    return ChatConversationPage.fromJson(data);
  }

  /// POST `/chat/api/conversations/start/`.
  Future<ChatConversation> startConversation({required int peerId}) async {
    final data = await _jsonRequest(
      'POST',
      _uri('conversations/start/'),
      body: {'peer_id': peerId},
    );
    return ChatConversation.fromJson(data);
  }

  /// GET `/chat/api/conversations/<id>/messages/`.
  ///
  /// Use [before] for older history, [after] for incremental sync, or
  /// [resolveIds] to reconcile messages whose send response was interrupted.
  Future<ChatMessagePage> fetchMessages(
    String conversationId, {
    String? before,
    int? after,
    List<String>? resolveIds,
  }) async {
    if (before != null && after != null ||
        (resolveIds != null && (before != null || after != null))) {
      throw ArgumentError('Use only one message cursor mode at a time.');
    }
    final query = <String, String>{};
    if (before != null) query['before'] = before;
    if (after != null) query['after'] = '$after';
    if (resolveIds != null) query['resolve'] = resolveIds.join(',');
    final data = await _jsonRequest(
      'GET',
      _uri(
        'conversations/${Uri.encodeComponent(conversationId)}/messages/',
        query,
      ),
    );
    return ChatMessagePage.fromJson(data);
  }

  /// POST `/chat/api/conversations/<id>/messages/`, optionally with a file.
  /// Keep [clientId] unchanged if retrying an uncertain send.
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String clientId,
    String body = '',
    Uint8List? attachmentBytes,
    String? attachmentName,
  }) async {
    final request =
        http.MultipartRequest(
            'POST',
            _uri(
              'conversations/${Uri.encodeComponent(conversationId)}/messages/',
            ),
          )
          ..fields['client_id'] = clientId
          ..fields['body'] = body;
    if (attachmentBytes != null) {
      if (attachmentName == null || attachmentName.trim().isEmpty) {
        throw ArgumentError('An attachment filename is required.');
      }
      request.files.add(
        http.MultipartFile.fromBytes(
          'attachment',
          attachmentBytes,
          filename: attachmentName,
        ),
      );
    }
    final data = await _jsonRequest('POST', request.url, request: request);
    return ChatMessage.fromJson(data['entry'] as Map<String, dynamic>);
  }

  /// POST `/chat/api/conversations/<id>/read/`.
  /// Passing no IDs marks all currently unread incoming messages as read.
  Future<int> markRead(
    String conversationId, {
    List<String> ids = const [],
  }) async {
    final data = await _jsonRequest(
      'POST',
      _uri('conversations/${Uri.encodeComponent(conversationId)}/read/'),
      body: {'ids': ids},
    );
    return (data['read'] as num).toInt();
  }

  /// GET `/chat/api/notifications/`.
  Future<ChatNotificationSummary> fetchNotifications() async {
    final data = await _jsonRequest('GET', _uri('notifications/'));
    return ChatNotificationSummary.fromJson(data);
  }

  /// POST `/chat/api/messages/<id>/edit/` using the message's current revision.
  Future<ChatMessage> editMessage({
    required String messageId,
    required String body,
    required DateTime revision,
  }) async {
    final data = await _jsonRequest(
      'POST',
      _uri('messages/${Uri.encodeComponent(messageId)}/edit/'),
      body: {'body': body, 'revision': revision.toIso8601String()},
    );
    return ChatMessage.fromJson(data['entry'] as Map<String, dynamic>);
  }

  /// POST `/chat/api/messages/<id>/delete/` using the message's current revision.
  Future<ChatMessage> deleteMessage({
    required String messageId,
    required DateTime revision,
  }) async {
    final data = await _jsonRequest(
      'POST',
      _uri('messages/${Uri.encodeComponent(messageId)}/delete/'),
      body: {'revision': revision.toIso8601String()},
    );
    return ChatMessage.fromJson(data['entry'] as Map<String, dynamic>);
  }

  /// GET `/chat/api/attachments/<id>/` and return the protected file bytes.
  Future<ChatAttachmentDownload> downloadAttachment(String messageId) async {
    final response = await _send(
      http.Request(
        'GET',
        _uri('attachments/${Uri.encodeComponent(messageId)}/'),
      ),
    );
    _throwIfUnsuccessful(response);
    return ChatAttachmentDownload(
      bytes: response.bodyBytes,
      filename:
          _filenameFrom(response.headers['content-disposition']) ??
          'attachment',
      contentType: response.headers['content-type'],
    );
  }

  /// Generate the UUID idempotency key expected by Django's send endpoint.
  static String newClientId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final value = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${value.substring(0, 8)}-${value.substring(8, 12)}-'
        '${value.substring(12, 16)}-${value.substring(16, 20)}-'
        '${value.substring(20)}';
  }

  Future<Map<String, dynamic>> _jsonRequest(
    String method,
    Uri uri, {
    Map<String, Object?>? body,
    http.BaseRequest? request,
  }) async {
    final outgoing = request ?? http.Request(method, uri);
    outgoing.headers['Accept'] = 'application/json';
    if (body != null) {
      outgoing.headers['Content-Type'] = 'application/json';
      (outgoing as http.Request).body = jsonEncode(body);
    }
    final response = await _send(outgoing);
    _throwIfUnsuccessful(response);
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const ChatApiException('Unexpected response from chat API.');
    }
    return decoded;
  }

  Future<http.Response> _send(http.BaseRequest request) async {
    final authorization = session.authorizationHeader;
    if (authorization == null) {
      throw const ChatApiException(
        'Login is required to use chat.',
        statusCode: 401,
      );
    }
    request.headers['Authorization'] = authorization;
    try {
      final streamed = await _client.send(request).timeout(timeout);
      return await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw const ChatApiException('Chat request timed out.');
    } on http.ClientException {
      throw const ChatApiException('Unable to connect to chat service.');
    }
  }

  void _throwIfUnsuccessful(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      decoded = null;
    }
    throw ChatApiException(
      _messageFrom(decoded, response.statusCode),
      statusCode: response.statusCode,
      retryAfter:
          int.tryParse(response.headers['retry-after'] ?? '') ??
          (decoded is Map ? int.tryParse('${decoded['retry_after']}') : null),
      errors: decoded,
    );
  }

  String _messageFrom(Object? data, int statusCode) {
    if (data is Map) {
      final message = data['detail'] ?? data['message'];
      if (message is String && message.isNotEmpty) return message;
      if (message is List) return message.join('\n');
      return data.entries
          .map((entry) {
            final value = entry.value;
            if (value is List) return '${entry.key}: ${value.join(', ')}';
            if (value is Map) {
              return '${entry.key}: ${value.values.expand((item) => item is List ? item : [item]).join(', ')}';
            }
            return '${entry.key}: $value';
          })
          .join('\n');
    }
    return 'Chat request failed ($statusCode).';
  }

  String? _filenameFrom(String? header) {
    if (header == null) return null;
    final encoded = RegExp(
      r"filename\*=UTF-8''([^;]+)",
      caseSensitive: false,
    ).firstMatch(header)?.group(1);
    if (encoded != null) return Uri.decodeComponent(encoded);
    return RegExp(
      r'filename="?([^";]+)',
      caseSensitive: false,
    ).firstMatch(header)?.group(1);
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}

class ChatConversationPage {
  const ChatConversationPage({required this.conversations, this.nextCursor});

  final List<ChatConversation> conversations;
  final String? nextCursor;

  factory ChatConversationPage.fromJson(Map<String, dynamic> json) =>
      ChatConversationPage(
        conversations: (json['conversations'] as List)
            .map(
              (item) => ChatConversation.fromJson(item as Map<String, dynamic>),
            )
            .toList(),
        nextCursor: json['next_cursor'] as String?,
      );
}

class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.peerId,
    required this.name,
    required this.preview,
    required this.unread,
    required this.updatedAt,
  });

  final String id;
  final int peerId;
  final String name;
  final String preview;
  final int unread;
  final DateTime updatedAt;

  factory ChatConversation.fromJson(Map<String, dynamic> json) =>
      ChatConversation(
        id: json['id'] as String,
        peerId: (json['peer_id'] as num).toInt(),
        name: json['name'] as String? ?? '',
        preview: json['preview'] as String? ?? '',
        unread: (json['unread'] as num?)?.toInt() ?? 0,
        updatedAt: DateTime.parse(json['updated_at'] as String),
      );
}

class ChatMessagePage {
  const ChatMessagePage({
    required this.messages,
    this.hasOlder = false,
    this.syncCursor,
    this.hasMoreChanges = false,
  });

  final List<ChatMessage> messages;
  final bool hasOlder;
  final int? syncCursor;
  final bool hasMoreChanges;

  factory ChatMessagePage.fromJson(Map<String, dynamic> json) =>
      ChatMessagePage(
        messages: (json['messages'] as List)
            .map((item) => ChatMessage.fromJson(item as Map<String, dynamic>))
            .toList(),
        hasOlder: json['has_older'] as bool? ?? false,
        syncCursor: (json['sync_cursor'] as num?)?.toInt(),
        hasMoreChanges: json['has_more_changes'] as bool? ?? false,
      );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.body,
    required this.mine,
    required this.deleted,
    required this.unread,
    required this.createdAt,
    required this.revision,
    required this.version,
    required this.createdVersion,
    this.attachment,
    this.editUrl,
    this.deleteUrl,
  });

  final String id;
  final String body;
  final bool mine;
  final bool deleted;
  final bool unread;
  final DateTime createdAt;
  final DateTime revision;
  final int version;
  final int createdVersion;
  final ChatAttachmentMetadata? attachment;
  final String? editUrl;
  final String? deleteUrl;

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: json['id'] as String,
    body: json['body'] as String? ?? '',
    mine: json['mine'] as bool? ?? false,
    deleted: json['deleted'] as bool? ?? false,
    unread: json['unread'] as bool? ?? false,
    createdAt: DateTime.parse(json['created_at'] as String),
    revision: DateTime.parse(json['revision'] as String),
    version: (json['version'] as num?)?.toInt() ?? 0,
    createdVersion: (json['created_version'] as num?)?.toInt() ?? 0,
    attachment: json['attachment'] is Map<String, dynamic>
        ? ChatAttachmentMetadata.fromJson(
            json['attachment'] as Map<String, dynamic>,
          )
        : null,
    editUrl: json['edit_url'] as String?,
    deleteUrl: json['delete_url'] as String?,
  );
}

class ChatAttachmentMetadata {
  const ChatAttachmentMetadata({required this.name, required this.url});

  final String name;
  final String url;

  factory ChatAttachmentMetadata.fromJson(Map<String, dynamic> json) =>
      ChatAttachmentMetadata(
        name: json['name'] as String,
        url: json['url'] as String,
      );
}

class ChatNotificationSummary {
  const ChatNotificationSummary({
    required this.unread,
    required this.conversations,
  });

  final int unread;
  final List<ChatNotificationConversation> conversations;

  factory ChatNotificationSummary.fromJson(Map<String, dynamic> json) =>
      ChatNotificationSummary(
        unread: (json['unread'] as num).toInt(),
        conversations: (json['conversations'] as List)
            .map(
              (item) => ChatNotificationConversation.fromJson(
                item as Map<String, dynamic>,
              ),
            )
            .toList(),
      );
}

class ChatNotificationConversation {
  const ChatNotificationConversation({
    required this.peerId,
    required this.name,
    required this.preview,
    required this.unread,
  });

  final int peerId;
  final String name;
  final String preview;
  final int unread;

  factory ChatNotificationConversation.fromJson(Map<String, dynamic> json) =>
      ChatNotificationConversation(
        peerId: (json['peer_id'] as num).toInt(),
        name: json['name'] as String? ?? '',
        preview: json['preview'] as String? ?? '',
        unread: (json['unread'] as num?)?.toInt() ?? 0,
      );
}

class ChatAttachmentDownload {
  const ChatAttachmentDownload({
    required this.bytes,
    required this.filename,
    this.contentType,
  });

  final Uint8List bytes;
  final String filename;
  final String? contentType;
}

class ChatApiException implements Exception {
  const ChatApiException(
    this.message, {
    this.statusCode,
    this.retryAfter,
    this.errors,
  });

  final String message;
  final int? statusCode;
  final int? retryAfter;
  final Object? errors;

  @override
  String toString() => message;
}

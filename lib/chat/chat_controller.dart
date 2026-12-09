import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yelloved_mobile/chat/chat_api.dart';

class ChatInboxController extends ChangeNotifier {
  ChatInboxController(this.api);

  final ChatApi api;
  List<ChatConversation> conversations = [];
  bool loading = true;
  String? error;
  bool loginRequired = false;
  bool _disposed = false;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final page = await api.fetchConversations();
      if (_disposed) return;
      conversations = page.conversations;
      loginRequired = false;
    } catch (exception) {
      if (_disposed) return;
      error = exception.toString();
      loginRequired =
          exception is ChatApiException && exception.statusCode == 401;
    } finally {
      if (!_disposed) {
        loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class ChatThreadController extends ChangeNotifier {
  ChatThreadController({required this.api, required this.conversationId});

  final ChatApi api;
  final String conversationId;
  final List<ChatMessage> _messages = [];
  List<ChatMessage> get messages => List.unmodifiable(_messages);
  bool loading = true;
  bool loadingOlder = false;
  bool sending = false;
  bool hasOlder = false;
  String? error;
  String? eventError;
  int? _syncCursor;
  bool _syncing = false;
  bool _disposed = false;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final page = await api.fetchMessages(conversationId);
      if (_disposed) return;
      _messages
        ..clear()
        ..addAll(page.messages);
      _syncCursor = page.syncCursor;
      hasOlder = page.hasOlder;
      await _markRead(page.messages);
    } catch (exception) {
      if (_disposed) return;
      error = exception.toString();
    } finally {
      if (!_disposed) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<bool> poll() async {
    final cursor = _syncCursor;
    if (cursor == null || _syncing || _disposed) return false;
    _syncing = true;
    try {
      final page = await api.fetchMessages(conversationId, after: cursor);
      if (_disposed) return false;
      _upsert(page.messages);
      _syncCursor = page.syncCursor ?? _syncCursor;
      notifyListeners();
      await _markRead(page.messages);
      return page.messages.isNotEmpty;
    } catch (exception) {
      if (!_disposed &&
          exception is ChatApiException &&
          exception.statusCode == 401) {
        eventError =
            'Your session expired. Sign in again to continue chatting.';
        notifyListeners();
      }
      return false;
    } finally {
      _syncing = false;
    }
  }

  Future<void> loadOlder() async {
    if (_messages.isEmpty || loadingOlder || _disposed) return;
    loadingOlder = true;
    notifyListeners();
    try {
      final page = await api.fetchMessages(
        conversationId,
        before: _messages.first.id,
      );
      if (_disposed) return;
      _upsert(page.messages);
      hasOlder = page.hasOlder;
    } catch (exception) {
      if (!_disposed) eventError = exception.toString();
    } finally {
      if (!_disposed) {
        loadingOlder = false;
        notifyListeners();
      }
    }
  }

  Future<bool> send({
    required String body,
    Uint8List? attachmentBytes,
    String? attachmentName,
  }) async {
    if ((body.trim().isEmpty && attachmentBytes == null) ||
        sending ||
        _disposed) {
      return false;
    }
    sending = true;
    notifyListeners();
    try {
      final sent = await api.sendMessage(
        conversationId: conversationId,
        clientId: ChatApi.newClientId(),
        body: body.trim(),
        attachmentBytes: attachmentBytes,
        attachmentName: attachmentName,
      );
      if (_disposed) return false;
      _upsert([sent]);
      return true;
    } catch (exception) {
      if (!_disposed) eventError = exception.toString();
      return false;
    } finally {
      if (!_disposed) {
        sending = false;
        notifyListeners();
      }
    }
  }

  Future<void> edit(ChatMessage message, String body) async {
    if (body.trim().isEmpty || _disposed) return;
    try {
      final updated = await api.editMessage(
        messageId: message.id,
        body: body.trim(),
        revision: message.revision,
      );
      if (_disposed) return;
      _upsert([updated]);
      notifyListeners();
    } catch (exception) {
      if (!_disposed) {
        eventError = exception.toString();
        notifyListeners();
      }
    }
  }

  Future<void> delete(ChatMessage message) async {
    if (_disposed) return;
    try {
      final deleted = await api.deleteMessage(
        messageId: message.id,
        revision: message.revision,
      );
      if (_disposed) return;
      _upsert([deleted]);
      notifyListeners();
    } catch (exception) {
      if (!_disposed) {
        eventError = exception.toString();
        notifyListeners();
      }
    }
  }

  String? takeEventError() {
    final value = eventError;
    eventError = null;
    return value;
  }

  void _upsert(List<ChatMessage> incoming) {
    for (final message in incoming) {
      final index = _messages.indexWhere((item) => item.id == message.id);
      if (index < 0) {
        _messages.add(message);
      } else {
        _messages[index] = message;
      }
    }
    _messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  Future<void> _markRead(List<ChatMessage> messages) async {
    final ids = messages
        .where((message) => message.unread && !message.mine && !message.deleted)
        .map((message) => message.id)
        .take(50)
        .toList();
    if (ids.isEmpty) return;
    try {
      await api.markRead(conversationId, ids: ids);
    } catch (_) {
      // A later sync can acknowledge these messages.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

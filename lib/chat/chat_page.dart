import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:yelloved_mobile/chat/chat_api.dart';
import 'package:yelloved_mobile/core/app_session.dart';
import 'package:yelloved_mobile/theme/app_colors.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  ChatApi? _api;
  late Future<ChatConversationPage> _conversations;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_api != null) return;
    _api = ChatApi(session: AppSessionScope.of(context));
    _conversations = _api!.fetchConversations();
  }

  @override
  void dispose() {
    _api?.close();
    super.dispose();
  }

  Future<void> _refresh() async {
    final future = _api!.fetchConversations();
    setState(() => _conversations = future);
    await future;
  }

  Future<void> _open(ChatConversation conversation) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ChatThreadPage(api: _api!, conversation: conversation),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _startConversation() async {
    final controller = TextEditingController();
    final peerId = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Start a conversation'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'User ID',
            hintText: 'Enter the user ID',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              int.tryParse(controller.text.trim()),
            ),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (peerId == null || !mounted) return;
    try {
      final conversation = await _api!.startConversation(peerId: peerId);
      if (mounted) await _open(conversation);
    } catch (error) {
      if (mounted) _showError(error.toString());
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(
        backgroundColor: AppColors.violet,
        foregroundColor: AppColors.text,
        title: const Text('Chats'),
        actions: [
          IconButton(
            tooltip: 'Start a conversation',
            onPressed: _startConversation,
            icon: const Icon(Icons.edit_square),
          ),
        ],
      ),
      body: FutureBuilder<ChatConversationPage>(
        future: _conversations,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final isLoginError =
                snapshot.error is ChatApiException &&
                (snapshot.error! as ChatApiException).statusCode == 401;
            return _ChatStateMessage(
              icon: isLoginError
                  ? Icons.lock_outline
                  : Icons.chat_bubble_outline,
              title: isLoginError ? 'Login required' : 'Could not load chats',
              message: isLoginError
                  ? 'Log in to view your conversations.'
                  : snapshot.error.toString(),
              actionLabel: isLoginError ? 'Login' : 'Retry',
              onAction: isLoginError
                  ? () => Navigator.pushNamed(context, '/account')
                  : _refresh,
            );
          }
          final conversations = snapshot.data!.conversations;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.lightPaper,
                    border: Border.all(color: AppColors.border),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                        child: Text(
                          'Your conversations',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: AppColors.violet,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      if (conversations.isEmpty)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(4, 8, 4, 16),
                          child: Text(
                            'No conversations yet. Start one to say hello.',
                          ),
                        )
                      else
                        ...conversations.map(
                          (conversation) => _ConversationTile(
                            conversation: conversation,
                            onTap: () => _open(conversation),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.conversation, required this.onTap});

  final ChatConversation conversation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final selected = conversation.unread > 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: selected ? AppColors.violetLightHover : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.violet,
                  foregroundColor: AppColors.text,
                  child: Text(_initial(conversation.name)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        conversation.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.violet,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        conversation.preview.isEmpty
                            ? 'Start a conversation'
                            : conversation.preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: AppColors.gray),
                      ),
                    ],
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 8),
                  Container(
                    constraints: const BoxConstraints(minWidth: 22),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    decoration: const BoxDecoration(
                      color: AppColors.violet,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${conversation.unread}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ChatThreadPage extends StatefulWidget {
  const ChatThreadPage({
    super.key,
    required this.api,
    required this.conversation,
  });

  final ChatApi api;
  final ChatConversation conversation;

  @override
  State<ChatThreadPage> createState() => _ChatThreadPageState();
}

class _ChatThreadPageState extends State<ChatThreadPage> {
  static const _attachmentExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'pdf',
    'txt',
  ];
  static const _maxAttachmentBytes = 5 * 1024 * 1024;

  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];
  Timer? _pollTimer;
  int? _syncCursor;
  bool _loading = true;
  bool _loadingOlder = false;
  bool _sending = false;
  bool _syncing = false;
  String? _error;
  PlatformFile? _attachment;
  Uint8List? _attachmentBytes;

  @override
  void initState() {
    super.initState();
    _loadInitial();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) => _poll());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.api.fetchMessages(widget.conversation.id);
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(page.messages);
        _syncCursor = page.syncCursor;
        _hasOlder = page.hasOlder;
        _loading = false;
      });
      await _markVisibleMessagesRead(page.messages);
      _scrollToBottom();
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _poll() async {
    final cursor = _syncCursor;
    if (cursor == null || _syncing || !mounted) return;
    _syncing = true;
    try {
      final page = await widget.api.fetchMessages(
        widget.conversation.id,
        after: cursor,
      );
      if (!mounted) return;
      final shouldFollow = _isAtBottom;
      setState(() {
        _upsertMessages(page.messages);
        _syncCursor = page.syncCursor ?? _syncCursor;
      });
      await _markVisibleMessagesRead(page.messages);
      if (shouldFollow && page.messages.isNotEmpty) _scrollToBottom();
    } catch (error) {
      if (error is ChatApiException && error.statusCode == 401 && mounted) {
        _showError('Your session expired. Sign in again to continue chatting.');
      }
    } finally {
      _syncing = false;
    }
  }

  Future<void> _loadOlder() async {
    if (_messages.isEmpty || _loadingOlder) return;
    setState(() => _loadingOlder = true);
    final oldExtent = _scrollController.hasClients
        ? _scrollController.position.maxScrollExtent
        : 0.0;
    try {
      final page = await widget.api.fetchMessages(
        widget.conversation.id,
        before: _messages.first.id,
      );
      if (!mounted) return;
      setState(() {
        _upsertMessages(page.messages);
        _hasOlder = page.hasOlder;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(
            _scrollController.position.maxScrollExtent - oldExtent,
          );
        }
      });
    } catch (error) {
      if (mounted) _showError(error.toString());
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  bool _hasOlder = false;

  void _upsertMessages(List<ChatMessage> incoming) {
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

  Future<void> _markVisibleMessagesRead(List<ChatMessage> messages) async {
    final ids = messages
        .where((message) => message.unread && !message.mine && !message.deleted)
        .map((message) => message.id)
        .toList();
    if (ids.isEmpty) return;
    try {
      await widget.api.markRead(
        widget.conversation.id,
        ids: ids.take(50).toList(),
      );
    } catch (_) {
      // A later sync can safely retry acknowledging these incoming messages.
    }
  }

  bool get _isAtBottom =>
      !_scrollController.hasClients ||
      _scrollController.position.extentAfter < 100;

  Future<void> _pickAttachment() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: _attachmentExtensions,
      );
      if (files.isEmpty || !mounted) return;
      final file = files.first;
      final extension = file.extension?.toLowerCase();
      if (extension == null || !_attachmentExtensions.contains(extension)) {
        _showError('Choose JPG, PNG, WEBP, PDF, or TXT.');
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length > _maxAttachmentBytes) {
        _showError('Attachments must be 5 MB or smaller.');
        return;
      }
      setState(() {
        _attachment = file;
        _attachmentBytes = bytes;
      });
    } catch (error) {
      if (mounted) _showError(error.toString());
    }
  }

  Future<void> _send() async {
    final body = _messageController.text.trim();
    final bytes = _attachmentBytes;
    if ((body.isEmpty && bytes == null) || _sending) return;
    setState(() => _sending = true);
    try {
      final sent = await widget.api.sendMessage(
        conversationId: widget.conversation.id,
        clientId: ChatApi.newClientId(),
        body: body,
        attachmentBytes: bytes,
        attachmentName: _attachment?.name,
      );
      if (!mounted) return;
      setState(() {
        _upsertMessages([sent]);
        _messageController.clear();
        _attachment = null;
        _attachmentBytes = null;
      });
      _scrollToBottom();
    } catch (error) {
      if (mounted) _showError(error.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _edit(ChatMessage message) async {
    final controller = TextEditingController(text: message.body);
    final body = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit message'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 1000,
          maxLines: 4,
          decoration: const InputDecoration(hintText: 'Write your message'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (body == null || body.trim().isEmpty || !mounted) return;
    try {
      final updated = await widget.api.editMessage(
        messageId: message.id,
        body: body.trim(),
        revision: message.revision,
      );
      if (mounted) setState(() => _upsertMessages([updated]));
    } catch (error) {
      if (mounted) _showError(error.toString());
    }
  }

  Future<void> _delete(ChatMessage message) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete message?'),
        content: const Text('This message will be removed from the chat.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (shouldDelete != true || !mounted) return;
    try {
      final deleted = await widget.api.deleteMessage(
        messageId: message.id,
        revision: message.revision,
      );
      if (mounted) setState(() => _upsertMessages([deleted]));
    } catch (error) {
      if (mounted) _showError(error.toString());
    }
  }

  Future<void> _openAttachment(ChatMessage message) async {
    if (message.attachment == null) return;
    try {
      final file = await widget.api.downloadAttachment(message.id);
      if (!mounted) return;
      final isImage = file.contentType?.startsWith('image/') ?? false;
      final isText = file.contentType?.startsWith('text/') ?? false;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            file.filename,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          content: isImage
              ? Image.memory(file.bytes, fit: BoxFit.contain)
              : isText
              ? SingleChildScrollView(
                  child: SelectableText(
                    utf8.decode(file.bytes, allowMalformed: true),
                  ),
                )
              : Text(
                  'Attachment downloaded (${_formatBytes(file.bytes.length)}).',
                ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) _showError(error.toString());
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final peer = widget.conversation.name;
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(
        backgroundColor: AppColors.violet,
        foregroundColor: AppColors.text,
        leadingWidth: 48,
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 19,
              backgroundColor: AppColors.text,
              foregroundColor: AppColors.violet,
              child: Text(_initial(peer)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(peer, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(
                    'Chat conversation',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.text.withValues(alpha: .78),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(child: _buildMessageList()),
          _composer(),
        ],
      ),
    );
  }

  Widget _buildMessageList() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _messages.isEmpty) {
      return _ChatStateMessage(
        icon: Icons.chat_bubble_outline,
        title: 'Could not load messages',
        message: _error!,
        actionLabel: 'Retry',
        onAction: _loadInitial,
      );
    }
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
      itemCount: _messages.length + 1 + (_hasOlder ? 1 : 0),
      itemBuilder: (context, index) {
        if (_hasOlder && index == 0) {
          return Center(
            child: TextButton(
              onPressed: _loadingOlder ? null : _loadOlder,
              child: Text(_loadingOlder ? 'Loading…' : 'Load earlier messages'),
            ),
          );
        }
        final messageIndex = index - (_hasOlder ? 1 : 0);
        if (messageIndex == _messages.length) {
          return _messages.isEmpty
              ? const Padding(
                  padding: EdgeInsets.only(top: 32),
                  child: Text(
                    'Say hello to start the conversation.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.gray),
                  ),
                )
              : const SizedBox(height: 4);
        }
        final message = _messages[messageIndex];
        return _MessageBubble(
          message: message,
          onEdit: () => _edit(message),
          onDelete: () => _delete(message),
          onAttachmentTap: () => _openAttachment(message),
        );
      },
    );
  }

  Widget _composer() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        decoration: BoxDecoration(
          color: AppColors.lightPaper,
          border: Border(
            top: BorderSide(color: AppColors.border.withValues(alpha: .7)),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_attachment != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  children: [
                    const Icon(
                      Icons.attach_file,
                      size: 17,
                      color: AppColors.violet,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        _attachment!.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove attachment',
                      onPressed: _sending
                          ? null
                          : () => setState(() {
                              _attachment = null;
                              _attachmentBytes = null;
                            }),
                      icon: const Icon(Icons.close, size: 18),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Attach a file',
                  onPressed: _sending ? null : _pickAttachment,
                  icon: const Icon(Icons.attach_file),
                  color: AppColors.violet,
                ),
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 1000,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: 'Message…',
                      counterText: '',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(color: AppColors.violet),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _sending ? null : _send,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(54, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: const StadiumBorder(),
                  ),
                  child: _sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Send'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.onEdit,
    required this.onDelete,
    required this.onAttachmentTap,
  });

  final ChatMessage message;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onAttachmentTap;

  @override
  Widget build(BuildContext context) {
    final align = message.mine ? Alignment.centerRight : Alignment.centerLeft;
    return Align(
      alignment: align,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .82,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.fromLTRB(13, 10, 13, 8),
          decoration: BoxDecoration(
            color: AppColors.lightBlue,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(message.mine ? 18 : 5),
              bottomRight: Radius.circular(message.mine ? 5 : 18),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message.deleted)
                Text(
                  'This message was deleted.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.gray,
                    fontStyle: FontStyle.italic,
                  ),
                )
              else ...[
                if (message.body.isNotEmpty)
                  Text(
                    message.body,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: AppColors.violet),
                  ),
                if (message.attachment != null)
                  TextButton.icon(
                    onPressed: onAttachmentTap,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft,
                    ),
                    icon: const Icon(Icons.attach_file, size: 17),
                    label: Text(
                      message.attachment!.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              const SizedBox(height: 4),
              Text(
                _formatMessageDate(message.createdAt),
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: AppColors.gray),
              ),
              if (message.mine && !message.deleted)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 5,
                    children: [
                      _MessageAction(label: 'Edit', onPressed: onEdit),
                      _MessageAction(label: 'Delete', onPressed: onDelete),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageAction extends StatelessWidget {
  const _MessageAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      visualDensity: VisualDensity.compact,
      minimumSize: const Size(0, 30),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      side: const BorderSide(color: AppColors.border),
      foregroundColor: AppColors.violet,
      textStyle: Theme.of(context).textTheme.labelSmall,
    ),
    child: Text(label),
  );
}

class _ChatStateMessage extends StatelessWidget {
  const _ChatStateMessage({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36, color: AppColors.gray),
          const SizedBox(height: 10),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    ),
  );
}

String _initial(String name) => name.trim().isEmpty
    ? '?'
    : String.fromCharCode(name.trim().runes.first).toUpperCase();

String _formatMessageDate(DateTime date) {
  final local = date.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  final year = local.year.toString().substring(2);
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour < 12 ? 'AM' : 'PM';
  return '$month/$day/$year, $hour:$minute $period';
}

String _formatBytes(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).toStringAsFixed(1)} KB'
    : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
